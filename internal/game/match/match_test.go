package match

import (
	"testing"

	"github.com/moncef-an/Tafaron/internal/game/bot"
	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/deck"
	"github.com/moncef-an/Tafaron/internal/game/game"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

func makeTestPlayers() [4]player.Player {
	return [4]player.Player{
		{ID: "p1", Position: player.North, Name: "North"},
		{ID: "p2", Position: player.East, Name: "East"},
		{ID: "p3", Position: player.South, Name: "South"},
		{ID: "p4", Position: player.West, Name: "West"},
	}
}

func TestMatch_InitializationAndModes(t *testing.T) {
	players := makeTestPlayers()

	// Invalid mode
	_, err := NewMatch(MatchConfig{
		ID:      "m-err",
		Mode:    MatchMode(99),
		Players: players,
	})
	if err != ErrInvalidMode {
		t.Fatalf("expected ErrInvalidMode, got %v", err)
	}

	// Standard 24 mode
	m24, err := NewMatch(MatchConfig{
		ID:      "m-24",
		Mode:    ModeStandard24,
		Players: players,
	})
	if err != nil {
		t.Fatalf("unexpected error creating m24: %v", err)
	}
	if m24.TotalDeals() != 24 || m24.TotalSeries() != 4 {
		t.Errorf("expected 24 deals and 4 series, got %d and %d", m24.TotalDeals(), m24.TotalSeries())
	}
	if m24.Status() != MatchPending {
		t.Errorf("expected status Pending, got %v", m24.Status())
	}

	// Quick 6 mode
	m6, err := NewMatch(MatchConfig{
		ID:           "m-6",
		Mode:         ModeQuick6,
		Players:      players,
		AnnouncerPos: player.East,
	})
	if err != nil {
		t.Fatalf("unexpected error creating m6: %v", err)
	}
	if m6.TotalDeals() != 6 || m6.TotalSeries() != 1 {
		t.Errorf("expected 6 deals and 1 series, got %d and %d", m6.TotalDeals(), m6.TotalSeries())
	}
	if m6.CurrentAnnouncer() != player.East {
		t.Errorf("expected East as announcer in Quick mode, got %v", m6.CurrentAnnouncer())
	}
}

func TestMatch_Start_Standard24_KingOfHeartsDetermination(t *testing.T) {
	players := makeTestPlayers()

	// Construct a deterministic deck where player East (index 1) gets King of Hearts
	d := deck.NewDeck()
	// Find King of Hearts
	koh := card.Card{Suit: card.Coeur, Rank: card.Roi}
	kohIdx := -1
	for i, c := range d {
		if c == koh {
			kohIdx = i
			break
		}
	}
	// Swap King of Hearts into index 8 (East's first card)
	d[kohIdx], d[8] = d[8], d[kohIdx]

	m, err := NewMatch(MatchConfig{
		ID:          "m-det",
		Mode:        ModeStandard24,
		Players:     players,
		InitialDeck: d,
	})
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}

	err = m.Start()
	if err != nil {
		t.Fatalf("unexpected error on start: %v", err)
	}

	// East got King of Hearts -> East is the Shuffler (last announcer)
	// First announcer is NextPosition(East) == South
	if m.shuffler != player.East {
		t.Errorf("expected East to be shuffler, got %v", m.shuffler)
	}
	if m.announcersOrder[0] != player.South {
		t.Errorf("expected South to be 1st announcer, got %v", m.announcersOrder[0])
	}
	if m.announcersOrder[1] != player.West {
		t.Errorf("expected West to be 2nd announcer, got %v", m.announcersOrder[1])
	}
	if m.announcersOrder[2] != player.North {
		t.Errorf("expected North to be 3rd announcer, got %v", m.announcersOrder[2])
	}
	if m.announcersOrder[3] != player.East {
		t.Errorf("expected East to be 4th announcer, got %v", m.announcersOrder[3])
	}
	if m.CurrentAnnouncer() != player.South {
		t.Errorf("expected current announcer to be South, got %v", m.CurrentAnnouncer())
	}
	if m.CurrentDealNumber() != 1 {
		t.Errorf("expected deal number 1, got %d", m.CurrentDealNumber())
	}
	if m.CurrentSeriesNumber() != 1 {
		t.Errorf("expected series number 1, got %d", m.CurrentSeriesNumber())
	}
}

func TestMatch_FullAutonomousMatch_Standard24(t *testing.T) {
	players := makeTestPlayers()
	bots := [4]bot.Bot{}
	bots[player.North], _ = bot.NewBot(bot.DifficultyExpert, bot.WithSeed(101), bot.WithSimulations(3), bot.WithMaxDepth(2))
	bots[player.East], _ = bot.NewBot(bot.DifficultyPlayer, bot.WithSeed(102))
	bots[player.South], _ = bot.NewBot(bot.DifficultyBaby, bot.WithSeed(103))
	bots[player.West], _ = bot.NewBot(bot.DifficultyBaby, bot.WithSeed(104))

	m, err := NewMatch(MatchConfig{
		ID:      "m-full-24",
		Mode:    ModeStandard24,
		Players: players,
		Bots:    bots,
	})
	if err != nil {
		t.Fatalf("failed to create match: %v", err)
	}

	if err := m.Start(); err != nil {
		t.Fatalf("failed to start match: %v", err)
	}

	// Play through all 24 deals
	for !m.IsFinished() {
		// 1. Announcer selects contract
		c, err := m.AutoSelectContract()
		if err != nil {
			t.Fatalf("failed auto-selecting contract for deal %d: %v", m.CurrentDealNumber(), err)
		}
		if !c.IsValid() {
			t.Fatalf("invalid contract selected: %v", c)
		}

		// 2. Play all bot turns until deal finishes
		_, err = m.StepBotTurns()
		if err != nil {
			t.Fatalf("bot turn execution error on deal %d (%v): %v", m.CurrentDealNumber(), c, err)
		}

		// 3. Finalize deal and advance match
		if err := m.FinishDeal(); err != nil {
			t.Fatalf("failed to finish deal %d: %v", m.CurrentDealNumber(), err)
		}
	}

	if !m.IsFinished() {
		t.Fatal("expected match to be finished")
	}
	if len(m.History()) != 24 {
		t.Fatalf("expected 24 deal history records, got %d", len(m.History()))
	}

	// Invariant Verification:
	// 1. Every series of 6 contracts must sum to 0
	seriesTotals := [4]int{}
	for _, rec := range m.History() {
		seriesIdx := rec.SeriesNumber - 1
		for p := 0; p < 4; p++ {
			seriesTotals[seriesIdx] += rec.DealScores[p]
		}
	}
	for s := 0; s < 4; s++ {
		if seriesTotals[s] != 0 {
			t.Errorf("series %d zero-sum invariant failed: sum = %d", s+1, seriesTotals[s])
		}
	}

	// 2. Overall match sum must be strictly 0
	matchSum := 0
	for _, p := range m.players {
		matchSum += p.Score
	}
	if matchSum != 0 {
		t.Errorf("match total zero-sum invariant failed: sum = %d", matchSum)
	}

	// 3. Rankings verification
	rankings := m.Rankings()
	if len(rankings) != 4 {
		t.Fatalf("expected 4 player rankings, got %d", len(rankings))
	}
	for i := 1; i < 4; i++ {
		if rankings[i].Score > rankings[i-1].Score {
			t.Errorf("rankings not sorted descending: %v > %v", rankings[i].Score, rankings[i-1].Score)
		}
	}
	winner := m.Winner()
	if winner.Rank != 1 {
		t.Errorf("winner rank must be 1, got %d", winner.Rank)
	}
}

func TestMatch_Quick6_Lifecycle(t *testing.T) {
	players := makeTestPlayers()
	bots := [4]bot.Bot{}
	for i := 0; i < 4; i++ {
		bots[i], _ = bot.NewBot(bot.DifficultyBaby, bot.WithSeed(int64(i+1)))
	}

	m, err := NewMatch(MatchConfig{
		ID:           "m-quick-6",
		Mode:         ModeQuick6,
		Players:      players,
		Bots:         bots,
		AnnouncerPos: player.North,
	})
	if err != nil {
		t.Fatalf("failed to create quick match: %v", err)
	}

	if err := m.Start(); err != nil {
		t.Fatalf("failed to start quick match: %v", err)
	}

	for !m.IsFinished() {
		_, err := m.AutoSelectContract()
		if err != nil {
			t.Fatalf("error selecting contract: %v", err)
		}
		_, err = m.StepBotTurns()
		if err != nil {
			t.Fatalf("error playing bot turns: %v", err)
		}
		if err := m.FinishDeal(); err != nil {
			t.Fatalf("error finishing deal: %v", err)
		}
	}

	if len(m.History()) != 6 {
		t.Fatalf("expected 6 deals in quick match, got %d", len(m.History()))
	}
	if m.Status() != MatchFinished {
		t.Fatalf("expected MatchFinished status, got %v", m.Status())
	}
}

func TestMatch_Rankings_WithTies(t *testing.T) {
	players := makeTestPlayers()
	m, _ := NewMatch(MatchConfig{
		ID:      "m-ties",
		Mode:    ModeQuick6,
		Players: players,
	})

	// Assign tied scores: North and East tie for 1st with 100, South has 50, West has -250
	m.players[player.North].Score = 100
	m.players[player.East].Score = 100
	m.players[player.South].Score = 50
	m.players[player.West].Score = -250

	ranks := m.Rankings()
	// Both North and East should have Rank 1
	if ranks[0].Rank != 1 || ranks[1].Rank != 1 {
		t.Errorf("expected tie for 1st rank, got %d and %d", ranks[0].Rank, ranks[1].Rank)
	}
	// Next player should be Rank 3
	if ranks[2].Rank != 3 {
		t.Errorf("expected Rank 3 for 3rd player after tie, got %d", ranks[2].Rank)
	}
	// 4th player should be Rank 4
	if ranks[3].Rank != 4 {
		t.Errorf("expected Rank 4 for 4th player, got %d", ranks[3].Rank)
	}
}

func TestMatch_RoiDeCoeur_EarlyFinishAdvancesCleanly(t *testing.T) {
	players := makeTestPlayers()
	m, err := NewMatch(MatchConfig{
		ID:           "m-roi-early",
		Mode:         ModeQuick6,
		Players:      players,
		AnnouncerPos: player.North,
	})
	if err != nil {
		t.Fatal(err)
	}
	if err := m.Start(); err != nil {
		t.Fatal(err)
	}
	if err := m.SelectContract(player.North, contract.RoiDeCoeur); err != nil {
		t.Fatal(err)
	}

	g := m.CurrentGame()
	g.Players[player.North].Hand = deck.Hand{{Suit: card.Trefle, Rank: card.Sept}, {Suit: card.Pique, Rank: card.Sept}}
	g.Players[player.East].Hand = deck.Hand{{Suit: card.Trefle, Rank: card.As}, {Suit: card.Pique, Rank: card.Huit}}
	g.Players[player.South].Hand = deck.Hand{{Suit: card.Coeur, Rank: card.Roi}, {Suit: card.Pique, Rank: card.Neuf}}
	g.Players[player.West].Hand = deck.Hand{{Suit: card.Trefle, Rank: card.Huit}, {Suit: card.Pique, Rank: card.Dix}}

	for _, play := range []struct {
		pos player.Position
		c   card.Card
	}{
		{player.North, card.Card{Suit: card.Trefle, Rank: card.Sept}},
		{player.East, card.Card{Suit: card.Trefle, Rank: card.As}},
		{player.South, card.Card{Suit: card.Coeur, Rank: card.Roi}},
		{player.West, card.Card{Suit: card.Trefle, Rank: card.Huit}},
	} {
		if err := m.PlayTurn(play.pos, bot.BotAction{Type: bot.ActionPlayCard, Card: play.c}); err != nil {
			t.Fatalf("PlayTurn %v failed: %v", play.pos, err)
		}
	}

	if g.Status != game.DealFinished {
		t.Fatalf("expected DealFinished immediately after R♥ taken, got %v", g.Status)
	}
	if g.TricksCompleted != 1 {
		t.Fatalf("expected TricksCompleted == 1, got %d", g.TricksCompleted)
	}
	if err := m.FinishDeal(); err != nil {
		t.Fatalf("FinishDeal failed: %v", err)
	}
	if m.CurrentDealNumber() != 2 {
		t.Fatalf("expected CurrentDealNumber == 2 after FinishDeal, got %d", m.CurrentDealNumber())
	}
	if len(m.History()) != 1 || m.History()[0].DealScores[player.East] != -40 {
		t.Fatalf("expected recorded deal score -40 for East, got %+v", m.History())
	}
}

func TestMatch_Standard24_ForcedHeartLeads_ZeroSumInvariants(t *testing.T) {
	const matchCount = 5
	expectedDealTotals := map[contract.Contract]int{
		contract.RoiDeCoeur: -40,
		contract.LesPlis:    -40,
		contract.LesDames:   -40,
		contract.LesCoeurs:  -40,
		contract.Salade:     -160,
		contract.Reussite:   320,
	}

	heartLeadsExecuted := 0

	for mIdx := 0; mIdx < matchCount; mIdx++ {
		players := makeTestPlayers()
		bots := [4]bot.Bot{}
		for i := 0; i < 4; i++ {
			bots[i], _ = bot.NewBot(bot.DifficultyPlayer, bot.WithSeed(int64(mIdx*10+i+1)))
		}

		m, err := NewMatch(MatchConfig{
			ID:      "m-heart-inv",
			Mode:    ModeStandard24,
			Players: players,
			Bots:    bots,
		})
		if err != nil {
			t.Fatalf("NewMatch failed: %v", err)
		}
		if err := m.Start(); err != nil {
			t.Fatalf("Start failed: %v", err)
		}

		for !m.IsFinished() {
			if _, err := m.AutoSelectContract(); err != nil {
				t.Fatalf("AutoSelectContract failed: %v", err)
			}

			g := m.CurrentGame()
			for g.Status == game.Playing {
				curr := g.CurrentTurn
				if g.CurrentContract != contract.Reussite && g.CurrentTrick.CardsCount == 0 {
					// Whenever leading a trick and holding at least one Heart, force leading a Heart.
					legal := g.GetLegalPlays(curr)
					var heartCard *card.Card
					for i := range legal {
						if legal[i].Suit == card.Coeur {
							c := legal[i]
							heartCard = &c
							break
						}
					}
					if heartCard != nil {
						if err := m.PlayTurn(curr, bot.BotAction{Type: bot.ActionPlayCard, Card: *heartCard}); err != nil {
							t.Fatalf("forced Heart lead failed in %v (deal %d): %v", g.CurrentContract, m.CurrentDealNumber(), err)
						}
						heartLeadsExecuted++
						continue
					}
				}
				if err := bot.PlayTurn(m.BotAt(curr), g, curr); err != nil {
					t.Fatalf("PlayTurn failed in %v (deal %d): %v", g.CurrentContract, m.CurrentDealNumber(), err)
				}
			}

			if err := m.FinishDeal(); err != nil {
				t.Fatalf("FinishDeal failed: %v", err)
			}
		}

		if len(m.History()) != 24 {
			t.Fatalf("expected 24 deals, got %d", len(m.History()))
		}

		seriesTotals := [4]int{}
		for _, rec := range m.History() {
			dealSum := 0
			for p := 0; p < 4; p++ {
				dealSum += rec.DealScores[p]
			}
			if dealSum != expectedDealTotals[rec.Contract] {
				t.Fatalf("deal %d (%v) score sum %d != %d", rec.DealNumber, rec.Contract, dealSum, expectedDealTotals[rec.Contract])
			}
			seriesTotals[rec.SeriesNumber-1] += dealSum
		}

		for s := 0; s < 4; s++ {
			if seriesTotals[s] != 0 {
				t.Fatalf("match %d series %d zero-sum violated: %d", mIdx, s+1, seriesTotals[s])
			}
		}

		matchSum := 0
		for _, p := range m.players {
			matchSum += p.Score
		}
		if matchSum != 0 {
			t.Fatalf("match %d total zero-sum violated: %d", mIdx, matchSum)
		}
	}

	if heartLeadsExecuted == 0 {
		t.Fatal("expected forced Heart leads to be executed during simulation")
	}
}
