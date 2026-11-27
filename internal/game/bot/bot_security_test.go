package bot

import (
	"sync"
	"testing"

	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/deck"
	"github.com/moncef-an/Tafaron/internal/game/game"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

// TestBot_ExpertZeroInformationLeakage verifies that ExpertBot never peeks at
// opponents' private hands: permuting opponent cards must not alter its decision
// when seeded identically.
func TestBot_ExpertZeroInformationLeakage(t *testing.T) {
	d := deck.NewDeck()
	hands, err := d.Deal()
	if err != nil {
		t.Fatalf("deal failed: %v", err)
	}

	makeGame := func(oppHands [4]deck.Hand) *game.Game {
		players := [4]player.Player{
			{Position: player.North, Name: "North", Hand: append(deck.Hand(nil), oppHands[0]...)},
			{Position: player.East, Name: "East", Hand: append(deck.Hand(nil), oppHands[1]...)},
			{Position: player.South, Name: "South", Hand: append(deck.Hand(nil), oppHands[2]...)},
			{Position: player.West, Name: "West", Hand: append(deck.Hand(nil), oppHands[3]...)},
		}
		g := game.NewGame(players)
		g.Announcer = player.North
		_ = g.SelectContract(contract.Salade)
		g.CurrentTurn = player.North
		return g
	}

	g1 := makeGame(hands)

	// Rotate opponents' private hands (North's hand and opponent hand counts stay identical)
	permuted := [4]deck.Hand{
		hands[0],
		hands[2],
		hands[3],
		hands[1],
	}
	g2 := makeGame(permuted)

	b1, err := NewBot(DifficultyExpert, WithSeed(1337), WithSimulations(15), WithMaxDepth(3))
	if err != nil {
		t.Fatalf("NewBot failed: %v", err)
	}
	b2, err := NewBot(DifficultyExpert, WithSeed(1337), WithSimulations(15), WithMaxDepth(3))
	if err != nil {
		t.Fatalf("NewBot failed: %v", err)
	}

	act1, err := b1.SelectAction(g1, player.North)
	if err != nil {
		t.Fatalf("b1 SelectAction failed: %v", err)
	}
	act2, err := b2.SelectAction(g2, player.North)
	if err != nil {
		t.Fatalf("b2 SelectAction failed: %v", err)
	}

	if act1 != act2 {
		t.Fatalf("ExpertBot decision changed when opponent private hands were permuted: %v vs %v", act1, act2)
	}
}

// TestBot_MalformedInputResilience ensures bots and Tracker handle nil,
// out-of-bounds, and corrupted state without panicking.
func TestBot_MalformedInputResilience(t *testing.T) {
	tiers := []Difficulty{DifficultyBaby, DifficultyPlayer, DifficultyExpert}
	for _, tier := range tiers {
		b, err := NewBot(tier, WithSimulations(9999999), WithMaxDepth(9999999))
		if err != nil {
			t.Fatalf("NewBot(%v) failed: %v", tier, err)
		}

		// Nil game
		if _, err := b.SelectAction(nil, player.North); err != ErrNilGame {
			t.Errorf("tier %v: expected ErrNilGame, got %v", tier, err)
		}

		// Invalid contract list
		if _, err := b.SelectContract([]contract.Contract{contract.Contract(999)}, nil); err != ErrNoRemainingContracts {
			t.Errorf("tier %v: expected ErrNoRemainingContracts for invalid contract, got %v", tier, err)
		}

		// Corrupted Trick.CardsCount
		g := setupTestGame(contract.LesPlis)
		g.Players[player.North].Hand = deck.Hand{{Suit: card.Pique, Rank: card.As}}
		g.CurrentTurn = player.North
		g.CurrentTrick.CardsCount = 99 // out-of-bounds
		if _, err := b.SelectAction(g, player.North); err != nil {
			t.Errorf("tier %v: unexpected error on corrupted CardsCount: %v", tier, err)
		}
	}

	// Tracker bounds
	tr := NewTracker()
	tr.ObservePlay(player.Position(99), card.Card{Suit: card.Coeur, Rank: card.As}, card.Coeur, false)
	tr.SyncFromGame(nil, player.North)
	tr.SyncFromGame(setupTestGame(contract.LesPlis), player.Position(-1))
	if _, err := tr.SampleWorld(nil, player.North, nil); err == nil {
		t.Error("expected error for nil game in SampleWorld")
	}
	if _, err := tr.SampleWorld(setupTestGame(contract.LesPlis), player.Position(99), nil); err == nil {
		t.Error("expected error for invalid position in SampleWorld")
	}
}

// TestBot_ResourceCaps verifies WithSimulations and WithMaxDepth clamp extreme values.
func TestBot_ResourceCaps(t *testing.T) {
	b, err := NewBot(DifficultyExpert, WithSimulations(1_000_000_000), WithMaxDepth(1_000_000))
	if err != nil {
		t.Fatalf("NewBot failed: %v", err)
	}
	eb := b.(*ExpertBot)
	if eb.numSimulations > maxBotSimulations {
		t.Errorf("numSimulations exceeded cap: %d > %d", eb.numSimulations, maxBotSimulations)
	}
	if eb.maxDepth > maxBotSearchDepth {
		t.Errorf("maxDepth exceeded cap: %d > %d", eb.maxDepth, maxBotSearchDepth)
	}
}

// TestBot_ConcurrentAccess exercises all bot tiers concurrently under -race.
func TestBot_ConcurrentAccess(t *testing.T) {
	tiers := []Difficulty{DifficultyBaby, DifficultyPlayer, DifficultyExpert}
	for _, tier := range tiers {
		b, err := NewBot(tier, WithSimulations(5), WithMaxDepth(2))
		if err != nil {
			t.Fatalf("NewBot(%v) failed: %v", tier, err)
		}

		g := setupTestGame(contract.LesCoeurs)
		g.Players[player.North].Hand = deck.Hand{
			{Suit: card.Pique, Rank: card.Sept},
			{Suit: card.Pique, Rank: card.Huit},
			{Suit: card.Carreau, Rank: card.Neuf},
		}
		g.CurrentTurn = player.North

		var wg sync.WaitGroup
		for i := 0; i < 8; i++ {
			wg.Add(1)
			go func() {
				defer wg.Done()
				if _, err := b.SelectAction(g, player.North); err != nil {
					t.Errorf("concurrent SelectAction failed: %v", err)
				}
				if _, err := b.SelectContract([]contract.Contract{contract.LesPlis, contract.LesDames}, g.Players[player.North].Hand); err != nil {
					t.Errorf("concurrent SelectContract failed: %v", err)
				}
			}()
		}
		wg.Wait()
	}
}
