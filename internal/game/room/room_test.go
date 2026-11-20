package room

import (
	"fmt"
	"math/rand"
	"sync"
	"testing"

	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/deck"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

func makeTestPlayers() [4]player.Player {
	return [4]player.Player{
		{Position: player.North, Name: "North"},
		{Position: player.East, Name: "East"},
		{Position: player.South, Name: "South"},
		{Position: player.West, Name: "West"},
	}
}

func TestRoom_BasicLifecycle(t *testing.T) {
	r := NewRoom("room-basic", makeTestPlayers())
	defer r.Close()

	if r.ID() != "room-basic" {
		t.Fatalf("expected id 'room-basic', got %s", r.ID())
	}

	snap, err := r.GetSnapshot()
	if err != nil {
		t.Fatalf("unexpected error getting snapshot: %v", err)
	}
	if snap.Status.String() != "Waiting" {
		t.Fatalf("expected initial status Waiting, got %v", snap.Status)
	}

	// Deal cards
	d := deck.NewDeck()
	d.Shuffle()
	err = r.DealCards(d)
	if err != nil {
		t.Fatalf("unexpected error dealing cards: %v", err)
	}

	// Select contract
	err = r.SelectContract(player.North, contract.LesPlis)
	if err != nil {
		t.Fatalf("unexpected error selecting contract: %v", err)
	}

	plays, err := r.GetLegalPlays(player.North)
	if err != nil {
		t.Fatalf("unexpected error getting legal plays: %v", err)
	}
	if len(plays) != 8 {
		t.Fatalf("expected 8 legal plays for lead, got %d", len(plays))
	}
}

// TestRoomActor_StressTest100ConcurrentGames simulates 100 concurrent rooms
// with 4 goroutines per room (400 goroutines total) hammering concurrent reads and writes
// into the room actor channels. Must pass with zero warnings under `go test -race`.
func TestRoomActor_StressTest100ConcurrentGames(t *testing.T) {
	const numRooms = 100
	const numGoroutinesPerRoom = 4
	const actionsPerGoroutine = 50

	var wg sync.WaitGroup
	rooms := make([]*Room, numRooms)

	for i := 0; i < numRooms; i++ {
		roomID := fmt.Sprintf("room-%03d", i)
		r := NewRoom(roomID, makeTestPlayers())
		rooms[i] = r

		// Setup deal
		d := deck.NewDeck()
		d.Shuffle()
		_ = r.DealCards(d)

		// Alternate contracts across rooms
		c := contract.Contract((i % 6) + 1)
		_ = r.SelectContract(player.North, c)
	}

	allPositions := []player.Position{player.North, player.East, player.South, player.West}

	// Launch 400 concurrent hammering goroutines
	for i := 0; i < numRooms; i++ {
		r := rooms[i]

		for pIdx := 0; pIdx < numGoroutinesPerRoom; pIdx++ {
			wg.Add(1)
			pos := allPositions[pIdx]

			go func(rm *Room, p player.Position, seed int64) {
				defer wg.Done()
				rng := rand.New(rand.NewSource(seed))

				for a := 0; a < actionsPerGoroutine; a++ {
					// Randomly hammer reads and writes
					actionChoice := rng.Intn(7)

					switch actionChoice {
					case 0, 1:
						// Concurrent Read: Snapshot
						_, _ = rm.GetSnapshot()

					case 2:
						// Concurrent Read: Legal Plays
						_, _ = rm.GetLegalPlays(p)

					case 3:
						// Concurrent Write: PlayCard
						plays, err := rm.GetLegalPlays(p)
						if err == nil && len(plays) > 0 {
							_ = rm.PlayCard(p, plays[rng.Intn(len(plays))])
						} else {
							_ = rm.PlayCard(p, card.Card{Suit: card.Suit(rng.Intn(4)), Rank: card.Rank(rng.Intn(8) + 1)})
						}

					case 4:
						// Concurrent Write: Réussite Card
						plays, err := rm.GetLegalPlays(p)
						if err == nil && len(plays) > 0 {
							_ = rm.PlayReussiteCard(p, plays[rng.Intn(len(plays))])
						} else {
							_ = rm.PlayReussiteCard(p, card.Card{Suit: card.Suit(rng.Intn(4)), Rank: card.Rank(rng.Intn(8) + 1)})
						}

					case 5:
						// Concurrent Write: Pass Réussite
						_ = rm.PassReussite(p)

					case 6:
						// Concurrent Write: Re-select contract or open
						_ = rm.SelectContract(p, contract.RoiDeCoeur)
						_ = rm.PlayReussiteOpening(p, card.Card{Suit: card.Coeur, Rank: card.Valet})
					}
				}
			}(r, pos, int64(i*10+pIdx+1))
		}
	}

	wg.Wait()

	// Verify all 100 rooms remain integral and close them cleanly
	for i := 0; i < numRooms; i++ {
		snap, err := rooms[i].GetSnapshot()
		if err != nil {
			t.Errorf("failed to get final snapshot for room %d: %v", i, err)
		}
		if snap.ID == "" {
			t.Errorf("empty ID for room %d", i)
		}
		rooms[i].Close()
	}
}
