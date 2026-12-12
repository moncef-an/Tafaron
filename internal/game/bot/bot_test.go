package bot

import (
	"errors"
	"math/rand"
	"testing"

	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/deck"
	"github.com/moncef-an/Tafaron/internal/game/game"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

func setupTestGame(c contract.Contract) *game.Game {
	players := [4]player.Player{
		{Position: player.North, Name: "North"},
		{Position: player.East, Name: "East"},
		{Position: player.South, Name: "South"},
		{Position: player.West, Name: "West"},
	}
	g := game.NewGame(players)
	g.Announcer = player.North
	_ = g.SelectContract(c)
	return g
}

func TestNewBot_Tiers(t *testing.T) {
	baby, err := NewBot(DifficultyBaby, WithSeed(42))
	if err != nil || baby.Difficulty() != DifficultyBaby {
		t.Fatalf("expected Baby bot, got %v, err: %v", baby, err)
	}

	playerBot, err := NewBot(DifficultyPlayer, WithSeed(42))
	if err != nil || playerBot.Difficulty() != DifficultyPlayer {
		t.Fatalf("expected Player bot, got %v, err: %v", playerBot, err)
	}

	expert, err := NewBot(DifficultyExpert, WithSeed(42), WithSimulations(10), WithMaxDepth(3))
	if err != nil || expert.Difficulty() != DifficultyExpert {
		t.Fatalf("expected Expert bot, got %v, err: %v", expert, err)
	}

	_, err = NewBot(Difficulty(99))
	if err == nil {
		t.Fatal("expected error for unknown difficulty")
	}
}

func TestBot_SelectContract(t *testing.T) {
	baby, _ := NewBot(DifficultyBaby, WithSeed(1))
	playerBot, _ := NewBot(DifficultyPlayer, WithSeed(2))
	expert, _ := NewBot(DifficultyExpert, WithSeed(3))

	all := []contract.Contract{
		contract.RoiDeCoeur,
		contract.LesPlis,
		contract.LesDames,
		contract.LesCoeurs,
		contract.Reussite,
		contract.Salade,
	}

	// 1. Error on empty remaining
	if _, err := baby.SelectContract(nil, nil); err != ErrNoRemainingContracts {
		t.Errorf("expected ErrNoRemainingContracts on baby, got %v", err)
	}
	if _, err := playerBot.SelectContract(nil, nil); err != ErrNoRemainingContracts {
		t.Errorf("expected ErrNoRemainingContracts on playerBot, got %v", err)
	}
	if _, err := expert.SelectContract(nil, nil); err != ErrNoRemainingContracts {
		t.Errorf("expected ErrNoRemainingContracts on expert, got %v", err)
	}

	// 2. BabyBot chooses a valid remaining contract
	c, err := baby.SelectContract(all, nil)
	if err != nil || !c.IsValid() {
		t.Fatalf("expected valid contract from baby bot, got %v, err %v", c, err)
	}

	// 3. PlayerBot avoids Roi de Coeur when holding R♥
	handWithKing := deck.Hand{
		{Suit: card.Coeur, Rank: card.Roi}, // Dangerous R♥
		{Suit: card.Coeur, Rank: card.Dame},
		{Suit: card.Pique, Rank: card.As},
		{Suit: card.Trefle, Rank: card.Roi},
	}
	c, err = playerBot.SelectContract([]contract.Contract{contract.RoiDeCoeur, contract.LesPlis}, handWithKing)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if c == contract.RoiDeCoeur {
		t.Fatalf("PlayerBot must NOT select RoiDeCoeur when holding R♥!")
	}

	// 4. PlayerBot favors Reussite when holding long connected suit
	handGoodReussite := deck.Hand{
		{Suit: card.Pique, Rank: card.Huit},
		{Suit: card.Pique, Rank: card.Neuf},
		{Suit: card.Pique, Rank: card.Dix},
		{Suit: card.Pique, Rank: card.Valet},
		{Suit: card.Carreau, Rank: card.Neuf},
		{Suit: card.Carreau, Rank: card.Dix},
	}
	c, err = playerBot.SelectContract([]contract.Contract{contract.RoiDeCoeur, contract.Reussite}, handGoodReussite)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if c != contract.Reussite {
		t.Fatalf("PlayerBot should favor Reussite for connected suit hand, got %v", c)
	}

	// 5. ExpertBot avoids RoiDeCoeur and Salade when holding R♥
	c, err = expert.SelectContract([]contract.Contract{contract.RoiDeCoeur, contract.Salade, contract.LesPlis}, handWithKing)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if c == contract.RoiDeCoeur || c == contract.Salade {
		t.Fatalf("ExpertBot must avoid RoiDeCoeur/Salade when holding R♥, got %v", c)
	}

	// 6. ExpertBot single remaining contract returns immediately
	c, err = expert.SelectContract([]contract.Contract{contract.LesPlis}, handWithKing)
	if err != nil || c != contract.LesPlis {
		t.Fatalf("expected LesPlis, got %v, err %v", c, err)
	}
}

func TestBabyBot_TrickSelection(t *testing.T) {
	g := setupTestGame(contract.LesPlis)
	b, _ := NewBot(DifficultyBaby, WithSeed(12345))

	g.Players[player.North].Hand = []card.Card{
		{Suit: card.Carreau, Rank: card.Sept},
		{Suit: card.Carreau, Rank: card.Huit},
	}
	g.CurrentTurn = player.North

	action, err := b.SelectAction(g, player.North)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if action.Type != ActionPlayCard {
		t.Fatalf("expected ActionPlayCard, got %v", action.Type)
	}
	if action.Card.Suit != card.Carreau {
		t.Fatalf("expected valid card, got %v", action.Card)
	}
}

func TestBabyBot_ReussiteSelection(t *testing.T) {
	g := setupTestGame(contract.Reussite)
	b, _ := NewBot(DifficultyBaby, WithSeed(12345))

	// Opening move
	g.Players[player.North].Hand = []card.Card{
		{Suit: card.Coeur, Rank: card.Valet},
		{Suit: card.Coeur, Rank: card.Sept}, // Forbidden opening
	}
	act, err := b.SelectAction(g, player.North)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if act.Type != ActionPlayReussiteOpening || act.Card.Rank != card.Valet {
		t.Fatalf("expected opening with Valet, got %+v", act)
	}

	// Play opening
	_ = PlayTurn(b, g, player.North)

	// East has zero legal moves -> should pass
	g.Players[player.East].Hand = []card.Card{
		{Suit: card.Pique, Rank: card.Sept},
	}
	act, err = b.SelectAction(g, player.East)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if act.Type != ActionPassReussite {
		t.Fatalf("expected ActionPassReussite, got %+v", act)
	}
}

func TestPlayerBot_RoiDeCoeur_NeverPlaysKingUnlessCompelled(t *testing.T) {
	g := setupTestGame(contract.RoiDeCoeur)
	b, _ := NewBot(DifficultyPlayer)

	kingOfHearts := card.Card{Suit: card.Coeur, Rank: card.Roi}
	safeCard := card.Card{Suit: card.Coeur, Rank: card.Sept}

	// Leading: PlayerBot avoids leading R♥ when holding another safe Heart.
	g.Players[player.North].Hand = []card.Card{kingOfHearts, safeCard}
	g.CurrentTurn = player.North

	act, err := b.SelectAction(g, player.North)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if act.Card == kingOfHearts {
		t.Fatalf("PlayerBot must NEVER play R♥ when safeCard is available!")
	}

	// Following: Heart is led, bot has safeCard and King
	g.CurrentTrick = game.Trick{
		Leader:     player.East,
		LeadSuit:   card.Coeur,
		CardsCount: 1,
		Cards: [4]game.PlayedCard{
			{Position: player.East, Card: card.Card{Suit: card.Coeur, Rank: card.Dix}},
		},
	}
	g.CurrentTurn = player.North

	act, err = b.SelectAction(g, player.North)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if act.Card == kingOfHearts {
		t.Fatalf("PlayerBot must not play R♥ when safe Sept is available!")
	}
}

func TestPlayerBot_RoiDeCoeur_SloughsHighCardsWhenVoid(t *testing.T) {
	g := setupTestGame(contract.RoiDeCoeur)
	b, _ := NewBot(DifficultyPlayer)

	// East leads Carreau
	g.CurrentTrick = game.Trick{
		Leader:     player.East,
		LeadSuit:   card.Carreau,
		CardsCount: 1,
		Cards: [4]game.PlayedCard{
			{Position: player.East, Card: card.Card{Suit: card.Carreau, Rank: card.Sept}},
		},
	}
	g.CurrentTurn = player.North

	// North is void in Carreau, holds high dangerous Ace/Roi of Spades and low Clubs
	aceSpades := card.Card{Suit: card.Pique, Rank: card.As}
	sevenClubs := card.Card{Suit: card.Trefle, Rank: card.Sept}
	g.Players[player.North].Hand = []card.Card{sevenClubs, aceSpades}

	act, err := b.SelectAction(g, player.North)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if act.Card != aceSpades {
		t.Fatalf("PlayerBot should slough highest dangerous card (As of Spades), got %v", act.Card)
	}
}

func TestPlayerBot_LesPlis_UnderRuffsAndDumpsHighWhenForced(t *testing.T) {
	g := setupTestGame(contract.LesPlis)
	b, _ := NewBot(DifficultyPlayer)

	// East leads 10 of Carreau (Rank = 4)
	g.CurrentTrick = game.Trick{
		Leader:     player.East,
		LeadSuit:   card.Carreau,
		CardsCount: 1,
		Cards: [4]game.PlayedCard{
			{Position: player.East, Card: card.Card{Suit: card.Carreau, Rank: card.Dix}},
		},
	}
	g.CurrentTurn = player.North

	// Case 1: Can duck. Holds Sept (1), Neuf (3), and Valet (5).
	// Should choose Neuf (3): highest card still lower than Dix (4).
	g.Players[player.North].Hand = []card.Card{
		{Suit: card.Carreau, Rank: card.Sept},
		{Suit: card.Carreau, Rank: card.Neuf},
		{Suit: card.Carreau, Rank: card.Valet},
	}
	act, err := b.SelectAction(g, player.North)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if act.Card.Rank != card.Neuf {
		t.Fatalf("expected under-ruff with Neuf (highest losing card), got %v", act.Card)
	}

	// Case 2: Forced to win. Holds Valet (5) and As (8).
	// Should play As (8): highest possible winning card to dump big cards.
	g.Players[player.North].Hand = []card.Card{
		{Suit: card.Carreau, Rank: card.Valet},
		{Suit: card.Carreau, Rank: card.As},
	}
	act, err = b.SelectAction(g, player.North)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if act.Card.Rank != card.As {
		t.Fatalf("expected forced win with As (max winning card), got %v", act.Card)
	}
}

func TestPlayerBot_LesDames_DumpsQueenWhenVoid(t *testing.T) {
	g := setupTestGame(contract.LesDames)
	b, _ := NewBot(DifficultyPlayer)

	// East leads Spades
	g.CurrentTrick = game.Trick{
		Leader:     player.East,
		LeadSuit:   card.Pique,
		CardsCount: 1,
		Cards: [4]game.PlayedCard{
			{Position: player.East, Card: card.Card{Suit: card.Pique, Rank: card.Valet}},
		},
	}
	g.CurrentTurn = player.North

	// North is void in Spades, holds Queen of Hearts and 8 of Clubs
	queenHearts := card.Card{Suit: card.Coeur, Rank: card.Dame}
	eightClubs := card.Card{Suit: card.Trefle, Rank: card.Huit}
	g.Players[player.North].Hand = []card.Card{eightClubs, queenHearts}

	act, err := b.SelectAction(g, player.North)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if act.Card != queenHearts {
		t.Fatalf("PlayerBot must dump Queen when void, got %v", act.Card)
	}
}

func TestPlayerBot_LesCoeurs_DumpsHighHeartsWhenVoid(t *testing.T) {
	g := setupTestGame(contract.LesCoeurs)
	b, _ := NewBot(DifficultyPlayer)

	// East leads Spades
	g.CurrentTrick = game.Trick{
		Leader:     player.East,
		LeadSuit:   card.Pique,
		CardsCount: 1,
		Cards: [4]game.PlayedCard{
			{Position: player.East, Card: card.Card{Suit: card.Pique, Rank: card.Valet}},
		},
	}
	g.CurrentTurn = player.North

	// North is void in Spades, holds As of Hearts, 8 of Hearts, and 7 of Clubs
	aceHearts := card.Card{Suit: card.Coeur, Rank: card.As}
	eightHearts := card.Card{Suit: card.Coeur, Rank: card.Huit}
	sevenClubs := card.Card{Suit: card.Trefle, Rank: card.Sept}
	g.Players[player.North].Hand = []card.Card{sevenClubs, eightHearts, aceHearts}

	act, err := b.SelectAction(g, player.North)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if act.Card != aceHearts {
		t.Fatalf("PlayerBot must dump highest Heart (As) when void, got %v", act.Card)
	}
}

func TestPlayerBot_Reussite_PrioritizesLongestSuit(t *testing.T) {
	g := setupTestGame(contract.Reussite)
	b, _ := NewBot(DifficultyPlayer)

	// Board opened with BaseRank = Dix
	g.ReussiteBoard.IsOpened = true
	g.ReussiteBoard.BaseRank = card.Dix
	g.ReussiteBoard.Suits[card.Coeur] = game.ReussiteSuitSequence{
		IsOpen:   true,
		LowRank:  card.Dix,
		HighRank: card.Dix,
	}
	g.ReussiteBoard.Suits[card.Carreau] = game.ReussiteSuitSequence{
		IsOpen:   true,
		LowRank:  card.Dix,
		HighRank: card.Dix,
	}
	g.CurrentTurn = player.North

	// North holds 3 Coeur cards (Dix+1=Valet, Dame, Roi) and 1 singleton Carreau (Valet)
	valetCoeur := card.Card{Suit: card.Coeur, Rank: card.Valet}
	dameCoeur := card.Card{Suit: card.Coeur, Rank: card.Dame}
	roiCoeur := card.Card{Suit: card.Coeur, Rank: card.Roi}
	valetCarreau := card.Card{Suit: card.Carreau, Rank: card.Valet}

	g.Players[player.North].Hand = []card.Card{valetCarreau, valetCoeur, dameCoeur, roiCoeur}

	act, err := b.SelectAction(g, player.North)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if act.Card.Suit != card.Coeur {
		t.Fatalf("PlayerBot should prioritize long suit (Coeur) over singleton (Carreau), got %v", act.Card)
	}
}

func TestTracker_VoidInferenceAndSampling(t *testing.T) {
	tr := NewTracker()

	// North leads Spades, East plays Hearts (fails to follow suit)
	tr.ObservePlay(player.North, card.Card{Suit: card.Pique, Rank: card.Sept}, card.Pique, true)
	tr.ObservePlay(player.East, card.Card{Suit: card.Coeur, Rank: card.Dix}, card.Pique, false)

	if !tr.IsVoid(player.East, card.Pique) {
		t.Fatalf("expected East to be deduced as void in Pique")
	}
	if tr.IsVoid(player.East, card.Coeur) {
		t.Fatalf("East should not be void in Coeur")
	}

	// Test SampleWorld with void constraints
	g := setupTestGame(contract.LesPlis)
	g.Players[player.North].Hand = []card.Card{
		{Suit: card.Pique, Rank: card.As},
	}
	g.Players[player.East].Hand = []card.Card{
		{Suit: card.Coeur, Rank: card.Sept},
	}
	g.Players[player.South].Hand = []card.Card{
		{Suit: card.Pique, Rank: card.Roi},
	}
	g.Players[player.West].Hand = []card.Card{
		{Suit: card.Pique, Rank: card.Dame},
	}

	rng := rand.New(rand.NewSource(42))
	world, err := tr.SampleWorld(g, player.North, rng)
	if err != nil {
		t.Fatalf("SampleWorld failed: %v", err)
	}

	// East must NOT hold any Pique cards in the sampled world
	for _, c := range world[player.East] {
		if c.Suit == card.Pique {
			t.Fatalf("East was dealt Pique despite being void: %v", c)
		}
	}
}

func TestExpertBot_Reussite_BottleneckingAndAceReplay(t *testing.T) {
	g := setupTestGame(contract.Reussite)
	b, _ := NewBot(DifficultyExpert, WithSeed(42))

	g.ReussiteBoard.IsOpened = true
	g.ReussiteBoard.BaseRank = card.Dix
	g.ReussiteBoard.Suits[card.Coeur] = game.ReussiteSuitSequence{
		IsOpen:   true,
		LowRank:  card.Dix,
		HighRank: card.Roi,
	}
	g.CurrentTurn = player.North

	// North holds Ace of Coeur and a candidate that can be chained
	aceCoeur := card.Card{Suit: card.Coeur, Rank: card.As}
	dixCarreau := card.Card{Suit: card.Carreau, Rank: card.Dix} // Opens new suit on bonus turn
	g.Players[player.North].Hand = []card.Card{dixCarreau, aceCoeur}

	act, err := b.SelectAction(g, player.North)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if act.Card != aceCoeur {
		t.Fatalf("ExpertBot should prioritize Ace Replay Chaining, got %v", act.Card)
	}
}

func TestFullDeal_AllBotsAutonomousSimulation(t *testing.T) {
	contracts := []contract.Contract{
		contract.RoiDeCoeur,
		contract.LesPlis,
		contract.LesDames,
		contract.LesCoeurs,
		contract.Salade,
		contract.Reussite,
	}

	for _, c := range contracts {
		t.Run(c.String(), func(t *testing.T) {
			g := setupTestGame(c)
			d := deck.NewDeck()
			d.Shuffle()
			_ = g.DealCards(d)

			// Setup 4 bots: 1 Expert, 1 Player, 2 Baby
			bots := [4]Bot{}
			bots[player.North], _ = NewBot(DifficultyExpert, WithSeed(1), WithSimulations(5), WithMaxDepth(2))
			bots[player.East], _ = NewBot(DifficultyPlayer, WithSeed(2))
			bots[player.South], _ = NewBot(DifficultyBaby, WithSeed(3))
			bots[player.West], _ = NewBot(DifficultyBaby, WithSeed(4))

			// Play the deal to completion
			maxTurns := 120
			turns := 0
			for g.Status == game.Playing && turns < maxTurns {
				curr := g.CurrentTurn
				err := PlayTurn(bots[curr], g, curr)
				if err != nil {
					t.Fatalf("error on turn %d for %v in %v: %v", turns, curr, c, err)
				}
				turns++
			}

			if g.Status != game.DealFinished {
				t.Fatalf("expected DealFinished for %v, got %v after %d turns", c, g.Status, turns)
			}
		})
	}
}

func TestBots_AllowHeartLeadInAllContracts(t *testing.T) {
	for _, diff := range []Difficulty{DifficultyBaby, DifficultyPlayer, DifficultyExpert} {
		for _, c := range []contract.Contract{contract.LesCoeurs, contract.RoiDeCoeur, contract.Salade} {
			t.Run(diff.String()+"_"+c.String(), func(t *testing.T) {
				g := setupTestGame(c)
				g.CurrentTurn = player.North
				g.Players[player.North].Hand = deck.Hand{
					{Suit: card.Coeur, Rank: card.Sept},
					{Suit: card.Pique, Rank: card.As},
				}
				g.Players[player.East].Hand = deck.Hand{{Suit: card.Trefle, Rank: card.Sept}}
				g.Players[player.South].Hand = deck.Hand{{Suit: card.Trefle, Rank: card.Huit}}
				g.Players[player.West].Hand = deck.Hand{{Suit: card.Trefle, Rank: card.Neuf}}

				legal := g.GetLegalPlays(player.North)
				if len(legal) != 2 {
					t.Fatalf("expected 2 legal plays (including Heart) on Trick 1 lead in %v, got %d", c, len(legal))
				}

				b, err := NewBot(diff, WithSeed(7), WithSimulations(3), WithMaxDepth(1))
				if err != nil {
					t.Fatal(err)
				}
				act, err := b.SelectAction(g, player.North)
				if err != nil {
					t.Fatalf("SelectAction failed: %v", err)
				}
				if act.Type != ActionPlayCard {
					t.Fatalf("expected ActionPlayCard, got %v", act.Type)
				}
				if err := PlayTurn(b, g, player.North); err != nil {
					t.Fatalf("PlayTurn failed for %s in %v: %v", diff, c, err)
				}
			})
		}
	}
}

func TestExpertBot_TrackerCapturesPostBotPlaysAndRevealedVoids(t *testing.T) {
	// Construct a deterministic 32-card deal where North (ExpertBot) leads Trèfle
	// and South (acting after North) is void in Trèfle and sloughs Cœur.
	g := setupTestGame(contract.LesPlis)
	g.Players[player.North].Hand = deck.Hand{
		{Suit: card.Trefle, Rank: card.Sept},
		{Suit: card.Trefle, Rank: card.Roi},
		{Suit: card.Carreau, Rank: card.Sept},
		{Suit: card.Carreau, Rank: card.Huit},
		{Suit: card.Carreau, Rank: card.Neuf},
		{Suit: card.Pique, Rank: card.Sept},
		{Suit: card.Pique, Rank: card.Huit},
		{Suit: card.Pique, Rank: card.Neuf},
	}
	g.Players[player.East].Hand = deck.Hand{
		{Suit: card.Trefle, Rank: card.Huit},
		{Suit: card.Trefle, Rank: card.Dame},
		{Suit: card.Carreau, Rank: card.Dix},
		{Suit: card.Carreau, Rank: card.Valet},
		{Suit: card.Coeur, Rank: card.Sept},
		{Suit: card.Coeur, Rank: card.Huit},
		{Suit: card.Pique, Rank: card.Dix},
		{Suit: card.Pique, Rank: card.Valet},
	}
	g.Players[player.South].Hand = deck.Hand{
		// Void in Trèfle!
		{Suit: card.Coeur, Rank: card.Neuf},
		{Suit: card.Coeur, Rank: card.Dix},
		{Suit: card.Coeur, Rank: card.Valet},
		{Suit: card.Coeur, Rank: card.Dame},
		{Suit: card.Carreau, Rank: card.Dame},
		{Suit: card.Carreau, Rank: card.Roi},
		{Suit: card.Pique, Rank: card.Dame},
		{Suit: card.Pique, Rank: card.Roi},
	}
	g.Players[player.West].Hand = deck.Hand{
		{Suit: card.Trefle, Rank: card.Neuf},
		{Suit: card.Trefle, Rank: card.Dix},
		{Suit: card.Trefle, Rank: card.Valet},
		{Suit: card.Trefle, Rank: card.As},
		{Suit: card.Coeur, Rank: card.Roi},
		{Suit: card.Coeur, Rank: card.As},
		{Suit: card.Carreau, Rank: card.As},
		{Suit: card.Pique, Rank: card.As},
	}
	g.CurrentTurn = player.North

	botNorth := newExpertBot(botConfig{seed: 11, numSimulations: 10, maxDepth: 2})

	// Trick 1: North plays 7♣ (using ExpertBot), then East, South (discards 9♥ revealing Trèfle void), West (wins with A♣)
	nCard := card.Card{Suit: card.Trefle, Rank: card.Sept}
	if _, err := botNorth.SelectAction(g, player.North); err != nil {
		t.Fatalf("North SelectAction failed: %v", err)
	}
	if err := g.PlayCard(player.North, nCard); err != nil {
		t.Fatalf("North PlayCard failed: %v", err)
	}
	eCard := card.Card{Suit: card.Trefle, Rank: card.Huit}
	sCard := card.Card{Suit: card.Coeur, Rank: card.Neuf}
	wCard := card.Card{Suit: card.Trefle, Rank: card.As}
	for _, move := range []struct {
		pos player.Position
		c   card.Card
	}{
		{player.East, eCard},
		{player.South, sCard},
		{player.West, wCard},
	} {
		if err := g.PlayCard(move.pos, move.c); err != nil {
			t.Fatalf("Trick 1 PlayCard(%v, %v) failed: %v", move.pos, move.c, err)
		}
	}

	if g.TricksCompleted != 1 || len(g.CompletedTricks) != 1 {
		t.Fatalf("expected 1 completed trick, got TricksCompleted=%d CompletedTricks=%d", g.TricksCompleted, len(g.CompletedTricks))
	}

	// Trick 2: West leads A♠ before North acts.
	w2Card := card.Card{Suit: card.Pique, Rank: card.As}
	if err := g.PlayCard(player.West, w2Card); err != nil {
		t.Fatalf("Trick 2 West lead failed: %v", err)
	}

	// North acts in Trick 2: SyncFromGame must pick up ALL Trick 1 post-bot cards & South's Trèfle void.
	if _, err := botNorth.SelectAction(g, player.North); err != nil {
		t.Fatalf("North Trick 2 SelectAction failed: %v", err)
	}

	tr := botNorth.Tracker()
	for _, played := range []card.Card{nCard, eCard, sCard, wCard, w2Card} {
		if !tr.PlayedCards[played] {
			t.Fatalf("expected tracker PlayedCards to contain %v from Trick 1/2", played)
		}
	}
	if !tr.IsVoid(player.South, card.Trefle) {
		t.Fatalf("expected tracker to deduce South is void in Trèfle from Trick 1 discard")
	}

	// SampleWorld must never include any played card and must satisfy exact hand sizes & South's void.
	world, err := tr.SampleWorld(g, player.North, rand.New(rand.NewSource(99)))
	if err != nil {
		t.Fatalf("SampleWorld failed: %v", err)
	}

	seenSampled := make(map[card.Card]bool, 32)
	for _, p := range []player.Position{player.North, player.East, player.South, player.West} {
		if len(world[p]) != len(g.Players[p].Hand) {
			t.Fatalf("expected sampled hand len %d for %v, got %d", len(g.Players[p].Hand), p, len(world[p]))
		}
		for _, c := range world[p] {
			if tr.PlayedCards[c] {
				t.Fatalf("SampleWorld leaked played card %v into %v's hand", c, p)
			}
			if p == player.South && c.Suit == card.Trefle {
				t.Fatalf("SampleWorld dealt Trèfle %v to void South", c)
			}
			if seenSampled[c] {
				t.Fatalf("SampleWorld duplicated card %v", c)
			}
			seenSampled[c] = true
		}
	}
}

func TestTracker_SampleWorldConsistencyAcrossFullEightTrickDeal(t *testing.T) {
	g := setupTestGame(contract.Salade)
	d := deck.NewDeck()
	if err := g.DealCards(d); err != nil {
		t.Fatalf("DealCards failed: %v", err)
	}
	g.CurrentTurn = player.North

	bots := [4]*ExpertBot{
		newExpertBot(botConfig{seed: 1, numSimulations: 5, maxDepth: 1}),
		newExpertBot(botConfig{seed: 2, numSimulations: 5, maxDepth: 1}),
		newExpertBot(botConfig{seed: 3, numSimulations: 5, maxDepth: 1}),
		newExpertBot(botConfig{seed: 4, numSimulations: 5, maxDepth: 1}),
	}
	rng := rand.New(rand.NewSource(123))

	for g.Status == game.Playing {
		turn := g.CurrentTurn
		b := bots[turn]
		act, err := b.SelectAction(g, turn)
		if err != nil {
			t.Fatalf("SelectAction failed at trick %d: %v", g.TricksCompleted, err)
		}

		world, err := b.Tracker().SampleWorld(g, turn, rng)
		if err != nil {
			t.Fatalf("SampleWorld failed at trick %d: %v", g.TricksCompleted, err)
		}

		// Verify 32-card conservation: PlayedCards + world[0..3] == 32 unique cards
		seen := make(map[card.Card]bool, 32)
		for pc := range b.Tracker().PlayedCards {
			seen[pc] = true
		}
		for i := 0; i < 4; i++ {
			if len(world[i]) != len(g.Players[i].Hand) {
				t.Fatalf("hand count mismatch at seat %d: got %d, want %d", i, len(world[i]), len(g.Players[i].Hand))
			}
			for _, c := range world[i] {
				if b.Tracker().PlayedCards[c] {
					t.Fatalf("sampled already-played card %v at trick %d", c, g.TricksCompleted)
				}
				if seen[c] {
					t.Fatalf("duplicate card %v across sampled world at trick %d", c, g.TricksCompleted)
				}
				seen[c] = true
			}
		}
		if len(seen) != 32 {
			t.Fatalf("expected 32 total cards accounted for, got %d at trick %d", len(seen), g.TricksCompleted)
		}

		if err := g.PlayCard(turn, act.Card); err != nil {
			t.Fatalf("PlayCard failed at trick %d: %v", g.TricksCompleted, err)
		}
	}
}

func TestTracker_SampleWorldErrorsWhenUnseenBelowTotalNeeded(t *testing.T) {
	tr := NewTracker()
	g := setupTestGame(contract.LesPlis)
	// Mark 30 cards played while opponents still claim to hold 3 cards -> impossible
	d := deck.NewDeck()
	for i := 0; i < 30; i++ {
		tr.PlayedCards[d[i]] = true
	}
	g.Players[player.North].Hand = deck.Hand{d[30]}
	g.Players[player.East].Hand = deck.Hand{d[31]}
	g.Players[player.South].Hand = deck.Hand{d[0]}
	g.Players[player.West].Hand = deck.Hand{d[1]}

	_, err := tr.SampleWorld(g, player.North, rand.New(rand.NewSource(7)))
	if !errors.Is(err, ErrSamplingImpossible) {
		t.Fatalf("expected ErrSamplingImpossible, got %v", err)
	}
}
