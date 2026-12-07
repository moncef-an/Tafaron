package game_test

import (
	"errors"
	"testing"

	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/deck"
	"github.com/moncef-an/Tafaron/internal/game/game"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

func setupTestGame(c contract.Contract, announcer player.Position) *game.Game {
	players := [4]player.Player{
		{Position: player.North, Name: "North"},
		{Position: player.East, Name: "East"},
		{Position: player.South, Name: "South"},
		{Position: player.West, Name: "West"},
	}
	g := game.NewGame(players)
	g.Announcer = announcer
	_ = g.SelectContract(c)
	return g
}

func TestPlayCard_GuardChecks(t *testing.T) {
	var nilGame *game.Game
	if err := nilGame.PlayCard(player.North, card.Card{}); !errors.Is(err, game.ErrNilGame) {
		t.Errorf("expected ErrNilGame, got %v", err)
	}

	g := setupTestGame(contract.RoiDeCoeur, player.North)
	g.Status = game.Waiting
	if err := g.PlayCard(player.North, card.Card{}); !errors.Is(err, game.ErrInvalidStatus) {
		t.Errorf("expected ErrInvalidStatus when Waiting, got %v", err)
	}

	g.Status = game.Finished
	if err := g.PlayCard(player.North, card.Card{}); !errors.Is(err, game.ErrInvalidStatus) {
		t.Errorf("expected ErrInvalidStatus when Finished, got %v", err)
	}

	g.Status = game.Playing
	g.CurrentContract = contract.Reussite
	if err := g.PlayCard(player.North, card.Card{}); !errors.Is(err, game.ErrInvalidContractForTrick) {
		t.Errorf("expected ErrInvalidContractForTrick on Reussite, got %v", err)
	}

	g.CurrentContract = contract.RoiDeCoeur
	g.CurrentTurn = player.North
	if err := g.PlayCard(player.East, card.Card{}); !errors.Is(err, game.ErrNotPlayerTurn) {
		t.Errorf("expected ErrNotPlayerTurn for East, got %v", err)
	}

	// Card not in hand
	c := card.Card{Suit: card.Pique, Rank: card.As}
	g.Players[player.North].Hand = deck.Hand{card.Card{Suit: card.Pique, Rank: card.Roi}}
	if err := g.PlayCard(player.North, c); !errors.Is(err, game.ErrCardNotInHand) {
		t.Errorf("expected ErrCardNotInHand, got %v", err)
	}
}

func TestPlayCard_Lead_RoiDeCoeur_LesCoeurs_Salade_AllowsHeartLead(t *testing.T) {
	contracts := []contract.Contract{
		contract.RoiDeCoeur,
		contract.LesCoeurs,
		contract.Salade,
	}

	heartCard := card.Card{Suit: card.Coeur, Rank: card.Dix}
	spadeCard := card.Card{Suit: card.Pique, Rank: card.Dix}

	for _, c := range contracts {
		t.Run(c.String()+"_MixedHand", func(t *testing.T) {
			g := setupTestGame(c, player.North)
			// Hand contains Hearts AND other suits
			g.Players[player.North].Hand = deck.Hand{heartCard, spadeCard}

			// Leading Heart on Trick 1 with mixed hand must succeed
			if err := g.PlayCard(player.North, heartCard); err != nil {
				t.Fatalf("expected leading Heart with mixed hand in %s to succeed, got %v", c, err)
			}
			if len(g.Players[player.North].Hand) != 1 {
				t.Fatalf("expected 1 card remaining in hand, got %d", len(g.Players[player.North].Hand))
			}
			if g.CurrentTrick.LeadSuit != card.Coeur || g.CurrentTrick.Leader != player.North {
				t.Fatalf("expected trick leader North and lead suit Coeur, got leader=%v suit=%v", g.CurrentTrick.Leader, g.CurrentTrick.LeadSuit)
			}
		})
	}

	// Leading Heart when holding ONLY Hearts must also succeed
	for _, c := range contracts {
		t.Run(c.String()+"_OnlyHearts", func(t *testing.T) {
			g := setupTestGame(c, player.North)
			g.Players[player.North].Hand = deck.Hand{
				card.Card{Suit: card.Coeur, Rank: card.Sept},
				card.Card{Suit: card.Coeur, Rank: card.Huit},
			}

			if err := g.PlayCard(player.North, card.Card{Suit: card.Coeur, Rank: card.Sept}); err != nil {
				t.Fatalf("expected leading Heart when holding only Hearts to succeed, got %v", err)
			}
		})
	}
}

func TestPlayCard_Lead_LesPlis_And_LesDames_AllowsHeartLead(t *testing.T) {
	unrestrictedContracts := []contract.Contract{
		contract.LesPlis,
		contract.LesDames,
	}

	heartCard := card.Card{Suit: card.Coeur, Rank: card.Dame}
	spadeCard := card.Card{Suit: card.Pique, Rank: card.Sept}

	for _, c := range unrestrictedContracts {
		t.Run(c.String(), func(t *testing.T) {
			g := setupTestGame(c, player.North)
			g.Players[player.North].Hand = deck.Hand{heartCard, spadeCard}

			if err := g.PlayCard(player.North, heartCard); err != nil {
				t.Fatalf("expected leading Heart in %s to be allowed, got %v", c, err)
			}
		})
	}
}

func TestPlayCard_FollowSuitAndSloughing(t *testing.T) {
	g := setupTestGame(tContract(contract.RoiDeCoeur), player.North)

	leadCard := card.Card{Suit: card.Pique, Rank: card.Valet}
	eastMatching := card.Card{Suit: card.Pique, Rank: card.Dame}
	eastOffSuit := card.Card{Suit: card.Trefle, Rank: card.As}

	g.Players[player.North].Hand = deck.Hand{leadCard}
	g.Players[player.East].Hand = deck.Hand{eastMatching, eastOffSuit}

	// North leads Pique
	if err := g.PlayCard(player.North, leadCard); err != nil {
		t.Fatalf("north lead failed: %v", err)
	}

	// East attempts to play Trefle while holding Pique -> Must fail
	if err := g.PlayCard(player.East, eastOffSuit); !errors.Is(err, game.ErrMustFollowSuit) {
		t.Fatalf("expected ErrMustFollowSuit, got %v", err)
	}

	// East plays matching Pique -> Must succeed
	if err := g.PlayCard(player.East, eastMatching); err != nil {
		t.Fatalf("east follow suit failed: %v", err)
	}

	// South has NO Pique (void), holding only Carreau and Heart King -> sloughing allowed
	kingOfHearts := card.Card{Suit: card.Coeur, Rank: card.Roi}
	g.Players[player.South].Hand = deck.Hand{kingOfHearts}
	if err := g.PlayCard(player.South, kingOfHearts); err != nil {
		t.Fatalf("south sloughing King of Hearts when void failed: %v", err)
	}
}

func TestPlayCard_TrickWinnerResolution_And_NextLeader(t *testing.T) {
	g := setupTestGame(contract.RoiDeCoeur, player.North)

	// North leads Pique 8
	// East plays Pique Dame
	// South plays Pique Valet
	// West plays Carreau As (sloughed off-suit, higher rank than Pique Dame, but cannot win)
	pique8 := card.Card{Suit: card.Pique, Rank: card.Huit}
	piqueDame := card.Card{Suit: card.Pique, Rank: card.Dame}
	piqueValet := card.Card{Suit: card.Pique, Rank: card.Valet}
	carreauAs := card.Card{Suit: card.Carreau, Rank: card.As}

	g.Players[player.North].Hand = deck.Hand{pique8}
	g.Players[player.East].Hand = deck.Hand{piqueDame}
	g.Players[player.South].Hand = deck.Hand{piqueValet}
	g.Players[player.West].Hand = deck.Hand{carreauAs}

	if err := g.PlayCard(player.North, pique8); err != nil {
		t.Fatal(err)
	}
	if err := g.PlayCard(player.East, piqueDame); err != nil {
		t.Fatal(err)
	}
	if err := g.PlayCard(player.South, piqueValet); err != nil {
		t.Fatal(err)
	}
	if err := g.PlayCard(player.West, carreauAs); err != nil {
		t.Fatal(err)
	}

	// East played Pique Dame, which is the highest card of the led suit Pique
	// East must win the trick and lead the next trick
	if g.CurrentTurn != player.East {
		t.Fatalf("expected East to lead next trick, got %v", g.CurrentTurn)
	}
	if g.TricksCompleted != 1 {
		t.Fatalf("expected 1 trick completed, got %d", g.TricksCompleted)
	}
	if g.DealStats.TricksWon[player.East] != 1 {
		t.Fatalf("expected East TricksWon == 1, got %d", g.DealStats.TricksWon[player.East])
	}
}

func TestPlayCard_Full8TrickDeal_RoiDeCoeur(t *testing.T) {
	g := setupTestGame(contract.RoiDeCoeur, player.North)

	// Build a deterministic 32-card distribution where:
	// South takes the King of Hearts.
	// All 8 tricks are played.
	var d deck.Deck
	for s := card.Trefle; s <= card.Pique; s++ {
		for r := card.Sept; r <= card.As; r++ {
			d = append(d, card.Card{Suit: s, Rank: r})
		}
	}

	if err := g.DealCards(d); err != nil {
		t.Fatalf("deal cards failed: %v", err)
	}

	// Play tricks until deal completes (ends as soon as R♥ is taken)
	playAllTricksDeterministically(t, g)

	if g.Status != game.DealFinished {
		t.Fatalf("expected status DealFinished, got %v", g.Status)
	}
	if g.TricksCompleted < 1 || g.TricksCompleted > 8 {
		t.Fatalf("expected 1..8 tricks completed, got %d", g.TricksCompleted)
	}

	// Score invariant: Total sum of player scores must equal -40
	totalScore := 0
	for _, p := range g.Players {
		totalScore += p.Score
	}

	if totalScore != -40 {
		t.Fatalf("expected deal score sum to be -40, got %d", totalScore)
	}

	// Exactly one player received -40, others received 0
	takerFound := false
	for _, p := range g.Players {
		if p.Score == -40 {
			takerFound = true
		} else if p.Score != 0 {
			t.Errorf("unexpected score for player %v: %d", p.Position, p.Score)
		}
	}
	if !takerFound {
		t.Errorf("no player received -40 for King of Hearts")
	}
}

func TestPlayCard_Full8TrickDeal_LesPlis(t *testing.T) {
	g := setupTestGame(contract.LesPlis, player.North)
	d := deck.NewDeck()
	if err := g.DealCards(d); err != nil {
		t.Fatal(err)
	}

	playAllTricksDeterministically(t, g)

	if g.Status != game.DealFinished {
		t.Fatalf("expected DealFinished, got %v", g.Status)
	}

	totalScore := 0
	for _, p := range g.Players {
		totalScore += p.Score
	}
	if totalScore != -40 {
		t.Fatalf("expected total score -40 for Les Plis, got %d", totalScore)
	}
}

func TestPlayCard_Full8TrickDeal_LesDames(t *testing.T) {
	g := setupTestGame(contract.LesDames, player.North)
	d := deck.NewDeck()
	if err := g.DealCards(d); err != nil {
		t.Fatal(err)
	}

	playAllTricksDeterministically(t, g)

	if g.Status != game.DealFinished {
		t.Fatalf("expected DealFinished, got %v", g.Status)
	}

	totalScore := 0
	for _, p := range g.Players {
		totalScore += p.Score
	}
	if totalScore != -40 {
		t.Fatalf("expected total score -40 for Les Dames, got %d", totalScore)
	}
}

func TestPlayCard_Full8TrickDeal_LesCoeurs(t *testing.T) {
	g := setupTestGame(contract.LesCoeurs, player.North)
	d := deck.NewDeck()
	if err := g.DealCards(d); err != nil {
		t.Fatal(err)
	}

	playAllTricksDeterministically(t, g)

	if g.Status != game.DealFinished {
		t.Fatalf("expected DealFinished, got %v", g.Status)
	}

	totalScore := 0
	for _, p := range g.Players {
		totalScore += p.Score
	}
	if totalScore != -40 {
		t.Fatalf("expected total score -40 for Les Coeurs, got %d", totalScore)
	}
}

func TestPlayCard_Full8TrickDeal_Salade(t *testing.T) {
	g := setupTestGame(contract.Salade, player.North)
	d := deck.NewDeck()
	if err := g.DealCards(d); err != nil {
		t.Fatal(err)
	}

	playAllTricksDeterministically(t, g)

	if g.Status != game.DealFinished {
		t.Fatalf("expected DealFinished, got %v", g.Status)
	}

	totalScore := 0
	for _, p := range g.Players {
		totalScore += p.Score
	}
	if totalScore != -160 {
		t.Fatalf("expected total score -160 for Salade, got %d", totalScore)
	}
}

// playAllTricksDeterministically plays valid legal cards until the deal finishes.
func playAllTricksDeterministically(t *testing.T, g *game.Game) {
	t.Helper()
	for trick := 0; trick < 8 && g.Status == game.Playing; trick++ {
		for cIdx := 0; cIdx < 4; cIdx++ {
			currPos := g.CurrentTurn
			hand := g.Players[currPos].Hand
			if len(hand) == 0 {
				t.Fatalf("player %v has empty hand at trick %d card %d", currPos, trick, cIdx)
			}

			// Find a legal card to play
			var cardToPlay card.Card
			found := false

			if g.CurrentTrick.CardsCount == 0 {
				// Lead card: any card in hand is legal to lead
				cardToPlay = hand[0]
				found = true
			} else {
				// Follow suit
				leadSuit := g.CurrentTrick.LeadSuit
				if hand.HasSuit(leadSuit) {
					for _, c := range hand {
						if c.Suit == leadSuit {
							cardToPlay = c
							found = true
							break
						}
					}
				} else {
					// Slough any card
					cardToPlay = hand[0]
					found = true
				}
			}

			if !found {
				t.Fatalf("no legal card found for player %v in hand %v", currPos, hand)
			}

			if err := g.PlayCard(currPos, cardToPlay); err != nil {
				t.Fatalf("trick %d card %d: PlayCard failed for %v: %v", trick, cIdx, currPos, err)
			}
		}
	}
}

func tContract(c contract.Contract) contract.Contract {
	return c
}

func TestPlayCard_AllowsHeartLead_FirstAndSubsequentTricks(t *testing.T) {
	for _, c := range []contract.Contract{contract.LesCoeurs, contract.RoiDeCoeur, contract.Salade} {
		t.Run(c.String(), func(t *testing.T) {
			g := setupTestGame(c, player.North)

			trefle7 := card.Card{Suit: card.Trefle, Rank: card.Sept}
			trefle8 := card.Card{Suit: card.Trefle, Rank: card.Huit}
			trefle9 := card.Card{Suit: card.Trefle, Rank: card.Neuf}
			trefle10 := card.Card{Suit: card.Trefle, Rank: card.Dix}

			pique7 := card.Card{Suit: card.Pique, Rank: card.Sept}
			pique8 := card.Card{Suit: card.Pique, Rank: card.Huit}
			piqueAs := card.Card{Suit: card.Pique, Rank: card.As}

			coeur7 := card.Card{Suit: card.Coeur, Rank: card.Sept}
			coeur8 := card.Card{Suit: card.Coeur, Rank: card.Huit}
			coeur9 := card.Card{Suit: card.Coeur, Rank: card.Neuf}
			coeurValet := card.Card{Suit: card.Coeur, Rank: card.Valet}
			carreau7 := card.Card{Suit: card.Carreau, Rank: card.Sept}
			carreau8 := card.Card{Suit: card.Carreau, Rank: card.Huit}

			g.Players[player.North].Hand = deck.Hand{trefle7, pique7, coeur8}
			g.Players[player.East].Hand = deck.Hand{trefle8, pique8, carreau7}
			g.Players[player.South].Hand = deck.Hand{trefle9, coeur7, coeur9} // Has Hearts, void in Pique
			g.Players[player.West].Hand = deck.Hand{trefle10, piqueAs, carreau8, coeurValet}

			// Trick 1: North leads Coeur8 despite holding Trefle and Pique -> Must succeed
			legalNorth := g.GetLegalPlays(player.North)
			if len(legalNorth) != 3 {
				t.Fatalf("expected all 3 cards legal on Trick 1 lead, got %v", legalNorth)
			}
			if err := g.PlayCard(player.North, coeur8); err != nil {
				t.Fatalf("expected Trick 1 Heart lead with mixed hand to succeed, got %v", err)
			}

			// East is void in Coeur -> sloughs Trefle8
			if err := g.PlayCard(player.East, trefle8); err != nil {
				t.Fatalf("east slough failed: %v", err)
			}

			// South holds Coeur -> must follow suit (attempting Trefle9 must fail with ErrMustFollowSuit)
			if err := g.PlayCard(player.South, trefle9); !errors.Is(err, game.ErrMustFollowSuit) {
				t.Fatalf("expected ErrMustFollowSuit when South holds Coeur, got %v", err)
			}
			if err := g.PlayCard(player.South, coeur9); err != nil {
				t.Fatalf("south follow Coeur failed: %v", err)
			}

			// West holds CoeurValet -> must follow suit with CoeurValet
			if err := g.PlayCard(player.West, trefle10); !errors.Is(err, game.ErrMustFollowSuit) {
				t.Fatalf("expected ErrMustFollowSuit when West holds Coeur, got %v", err)
			}
			if err := g.PlayCard(player.West, coeurValet); err != nil {
				t.Fatalf("west follow Coeur failed: %v", err)
			}

			// West won Trick 1 with CoeurValet and leads Trick 2.
			if g.CurrentTurn != player.West {
				t.Fatalf("expected West to win Trick 1, got %v", g.CurrentTurn)
			}

			// Trick 2: West leads PiqueAs, South is void in Pique so sloughs Coeur7.
			for _, play := range []struct {
				pos player.Position
				c   card.Card
			}{
				{player.West, piqueAs},
				{player.North, pique7},
				{player.East, pique8},
				{player.South, coeur7},
			} {
				if err := g.PlayCard(play.pos, play.c); err != nil {
					t.Fatalf("trick 2 play %v failed: %v", play.pos, err)
				}
			}

			// West won Trick 2 (Pique As) and holds Trefle10 + Carreau8; give West another Heart to verify subsequent Heart lead also succeeds.
			coeurDame := card.Card{Suit: card.Coeur, Rank: card.Dame}
			g.Players[player.West].Hand = append(g.Players[player.West].Hand, coeurDame)
			legal := g.GetLegalPlays(player.West)
			heartAllowed := false
			for _, lc := range legal {
				if lc == coeurDame {
					heartAllowed = true
					break
				}
			}
			if !heartAllowed {
				t.Fatalf("expected Heart lead to be in GetLegalPlays on subsequent trick")
			}
			if err := g.PlayCard(player.West, coeurDame); err != nil {
				t.Fatalf("expected Heart lead on subsequent trick to succeed, got %v", err)
			}
		})
	}
}

func TestPlayCard_RoiDeCoeur_EndsImmediatelyWhenKingTaken(t *testing.T) {
	g := setupTestGame(contract.RoiDeCoeur, player.North)

	g.Players[player.North].Hand = deck.Hand{
		{Suit: card.Trefle, Rank: card.Sept},
		{Suit: card.Pique, Rank: card.Sept},
	}
	g.Players[player.East].Hand = deck.Hand{
		{Suit: card.Trefle, Rank: card.As},
		{Suit: card.Pique, Rank: card.Huit},
	}
	g.Players[player.South].Hand = deck.Hand{
		{Suit: card.Coeur, Rank: card.Roi}, // Void in Trefle -> discards R♥
		{Suit: card.Pique, Rank: card.Neuf},
	}
	g.Players[player.West].Hand = deck.Hand{
		{Suit: card.Trefle, Rank: card.Huit},
		{Suit: card.Pique, Rank: card.Dix},
	}

	plays := []struct {
		pos player.Position
		c   card.Card
	}{
		{player.North, card.Card{Suit: card.Trefle, Rank: card.Sept}},
		{player.East, card.Card{Suit: card.Trefle, Rank: card.As}},
		{player.South, card.Card{Suit: card.Coeur, Rank: card.Roi}},
		{player.West, card.Card{Suit: card.Trefle, Rank: card.Huit}},
	}
	for _, p := range plays {
		if err := g.PlayCard(p.pos, p.c); err != nil {
			t.Fatalf("play %v failed: %v", p.pos, err)
		}
	}

	if g.Status != game.DealFinished {
		t.Fatalf("expected DealFinished immediately after R♥ taken, got %v", g.Status)
	}
	if g.TricksCompleted != 1 {
		t.Fatalf("expected TricksCompleted == 1, got %d", g.TricksCompleted)
	}
	if g.Players[player.East].Score != -40 {
		t.Fatalf("expected East score -40, got %d", g.Players[player.East].Score)
	}
	if err := g.PlayCard(player.East, card.Card{Suit: card.Pique, Rank: card.Huit}); !errors.Is(err, game.ErrInvalidStatus) {
		t.Fatalf("expected ErrInvalidStatus after deal ended, got %v", err)
	}
}

func TestPlayCard_LeadKingOfHeartsOnTrick1_MixedHand_RoiDeCoeurAndSalade(t *testing.T) {
	kingOfHearts := card.Card{Suit: card.Coeur, Rank: card.Roi}
	asCoeur := card.Card{Suit: card.Coeur, Rank: card.As}

	t.Run("RoiDeCoeur_ImmediateFinishMinus40", func(t *testing.T) {
		g := setupTestGame(contract.RoiDeCoeur, player.North)
		// Mixed hands for every seat; North leads R♥ on Trick 1 despite holding Pique.
		g.Players[player.North].Hand = deck.Hand{
			kingOfHearts,
			{Suit: card.Pique, Rank: card.Sept},
		}
		g.Players[player.East].Hand = deck.Hand{
			asCoeur,
			{Suit: card.Trefle, Rank: card.Sept},
		}
		g.Players[player.South].Hand = deck.Hand{
			{Suit: card.Carreau, Rank: card.As},
			{Suit: card.Pique, Rank: card.Huit},
		}
		g.Players[player.West].Hand = deck.Hand{
			{Suit: card.Coeur, Rank: card.Sept},
			{Suit: card.Trefle, Rank: card.Huit},
		}

		if err := g.PlayCard(player.North, kingOfHearts); err != nil {
			t.Fatalf("expected Trick 1 R♥ lead in RoiDeCoeur with mixed hand to succeed, got %v", err)
		}
		if err := g.PlayCard(player.East, asCoeur); err != nil {
			t.Fatalf("East follow Heart failed: %v", err)
		}
		if err := g.PlayCard(player.South, card.Card{Suit: card.Carreau, Rank: card.As}); err != nil {
			t.Fatalf("South void slough failed: %v", err)
		}
		if err := g.PlayCard(player.West, card.Card{Suit: card.Coeur, Rank: card.Sept}); err != nil {
			t.Fatalf("West follow Heart failed: %v", err)
		}

		if g.Status != game.DealFinished {
			t.Fatalf("expected DealFinished immediately after Trick 1 R♥ capture, got %v", g.Status)
		}
		if g.TricksCompleted != 1 {
			t.Fatalf("expected TricksCompleted == 1, got %d", g.TricksCompleted)
		}
		if g.Players[player.East].Score != -40 {
			t.Fatalf("expected East to score -40, got %d", g.Players[player.East].Score)
		}
		for _, pos := range []player.Position{player.North, player.South, player.West} {
			if g.Players[pos].Score != 0 {
				t.Fatalf("expected %v score 0, got %d", pos, g.Players[pos].Score)
			}
		}
	})

	t.Run("Salade_KingOfHeartsScoresMinus45PlusTrickAndHearts_DealContinues", func(t *testing.T) {
		g := setupTestGame(contract.Salade, player.North)
		// Deal round-robin across suits so every seat has 2 cards of each suit (mixed hands).
		baseDeck := deck.NewDeck()
		mixedDeck := make(deck.Deck, 0, 32)
		for pos := 0; pos < 4; pos++ {
			for idx := pos; idx < len(baseDeck); idx += 4 {
				mixedDeck = append(mixedDeck, baseDeck[idx])
			}
		}
		if err := g.DealCards(mixedDeck); err != nil {
			t.Fatalf("DealCards failed: %v", err)
		}

		// Find who holds R♥ and make them the announcer so they lead Trick 1 with R♥.
		kohHolder := player.North
		for pos := player.North; pos <= player.West; pos++ {
			if g.Players[pos].Hand.Contains(kingOfHearts) {
				kohHolder = pos
				break
			}
		}
		g.Announcer = kohHolder
		g.CurrentTurn = kohHolder

		if g.Players[kohHolder].Hand.HasOnlySuit(card.Coeur) {
			t.Fatalf("expected mixed hand for %v, got only Hearts", kohHolder)
		}

		// Lead R♥ on Trick 1 and verify deal does NOT end early and scores -160 total after 8 tricks.
		if err := g.PlayCard(kohHolder, kingOfHearts); err != nil {
			t.Fatalf("expected Trick 1 R♥ lead in Salade with mixed hand to succeed, got %v", err)
		}
		for cIdx := 1; cIdx < 4; cIdx++ {
			curr := g.CurrentTurn
			legal := g.GetLegalPlays(curr)
			if len(legal) == 0 {
				t.Fatalf("no legal plays for %v on Trick 1", curr)
			}
			if err := g.PlayCard(curr, legal[0]); err != nil {
				t.Fatalf("Trick 1 follow for %v failed: %v", curr, err)
			}
		}

		if g.Status != game.Playing {
			t.Fatalf("expected Salade deal to remain Playing after Trick 1, got %v", g.Status)
		}
		if g.TricksCompleted != 1 {
			t.Fatalf("expected TricksCompleted == 1, got %d", g.TricksCompleted)
		}

		// Identify Trick 1 winner (who captured R♥) and verify R♥ stats recorded.
		trick1Winner := g.CurrentTurn
		if g.DealStats.KingOfHeartsTaker[trick1Winner] != 1 {
			t.Fatalf("expected %v to have KingOfHeartsTaker == 1, got %d", trick1Winner, g.DealStats.KingOfHeartsTaker[trick1Winner])
		}

		// Finish remaining 7 tricks.
		for trick := 1; trick < 8 && g.Status == game.Playing; trick++ {
			for cIdx := 0; cIdx < 4; cIdx++ {
				curr := g.CurrentTurn
				legal := g.GetLegalPlays(curr)
				if err := g.PlayCard(curr, legal[0]); err != nil {
					t.Fatalf("trick %d play %d failed: %v", trick, cIdx, err)
				}
			}
		}

		if g.Status != game.DealFinished || g.TricksCompleted != 8 {
			t.Fatalf("expected Salade DealFinished after 8 tricks, got status=%v tricks=%d", g.Status, g.TricksCompleted)
		}

		total := 0
		for _, p := range g.Players {
			if p.Score > 0 {
				t.Fatalf("Salade player %v had positive score %d", p.Position, p.Score)
			}
			total += p.Score
		}
		if total != -160 {
			t.Fatalf("expected Salade deal total -160, got %d", total)
		}
		// Trick 1 winner took R♥ (-40 King + -5 Heart) plus Trick 1 (-5) = at least -50 penalty.
		if g.Players[trick1Winner].Score > -50 {
			t.Fatalf("expected R♥ taker %v score <= -50 (includes -45 for R♥ and -5 for trick), got %d", trick1Winner, g.Players[trick1Winner].Score)
		}
	})
}

func TestPlayCard_AllFiveTrickContracts_HeartAndNonHeartFollowSuitAndSubsequentLead(t *testing.T) {
	allTrickContracts := []contract.Contract{
		contract.RoiDeCoeur,
		contract.LesPlis,
		contract.LesDames,
		contract.LesCoeurs,
		contract.Salade,
	}

	for _, c := range allTrickContracts {
		t.Run(c.String(), func(t *testing.T) {
			g := setupTestGame(c, player.North)

			coeur8 := card.Card{Suit: card.Coeur, Rank: card.Huit}
			coeur9 := card.Card{Suit: card.Coeur, Rank: card.Neuf}
			coeurValet := card.Card{Suit: card.Coeur, Rank: card.Valet}
			coeurDame := card.Card{Suit: card.Coeur, Rank: card.Dame}
			pique7 := card.Card{Suit: card.Pique, Rank: card.Sept}
			piqueAs := card.Card{Suit: card.Pique, Rank: card.As}
			trefle7 := card.Card{Suit: card.Trefle, Rank: card.Sept}
			trefle8 := card.Card{Suit: card.Trefle, Rank: card.Huit}
			carreau7 := card.Card{Suit: card.Carreau, Rank: card.Sept}

			g.Players[player.North].Hand = deck.Hand{coeur8, pique7}
			g.Players[player.East].Hand = deck.Hand{trefle7, carreau7} // Void in Coeur & Pique
			g.Players[player.South].Hand = deck.Hand{coeur9, trefle8}
			g.Players[player.West].Hand = deck.Hand{coeurValet, coeurDame, piqueAs}

			// Trick 1: North leads Heart with mixed hand -> East sloughs -> South must follow Coeur -> West must follow Coeur.
			if err := g.PlayCard(player.North, coeur8); err != nil {
				t.Fatalf("Trick 1 Heart lead failed: %v", err)
			}
			if err := g.PlayCard(player.East, trefle7); err != nil {
				t.Fatalf("East void slough failed: %v", err)
			}
			if err := g.PlayCard(player.South, trefle8); !errors.Is(err, game.ErrMustFollowSuit) {
				t.Fatalf("expected ErrMustFollowSuit for South on Heart lead, got %v", err)
			}
			if err := g.PlayCard(player.South, coeur9); err != nil {
				t.Fatalf("South follow Coeur failed: %v", err)
			}
			if err := g.PlayCard(player.West, piqueAs); !errors.Is(err, game.ErrMustFollowSuit) {
				t.Fatalf("expected ErrMustFollowSuit for West on Heart lead, got %v", err)
			}
			if err := g.PlayCard(player.West, coeurValet); err != nil {
				t.Fatalf("West follow Coeur failed: %v", err)
			}

			// West won Trick 1 and leads Trick 2 with a Heart despite holding PiqueAs.
			if g.CurrentTurn != player.West {
				t.Fatalf("expected West to win Trick 1, got %v", g.CurrentTurn)
			}
			if err := g.PlayCard(player.West, coeurDame); err != nil {
				t.Fatalf("Trick 2 Heart lead by West failed: %v", err)
			}
			// North holds only Pique7 (void in Coeur) -> can slough Pique7.
			if err := g.PlayCard(player.North, pique7); err != nil {
				t.Fatalf("North void slough failed: %v", err)
			}
		})
	}
}
