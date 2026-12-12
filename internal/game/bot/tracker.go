package bot

import (
	"errors"
	"fmt"
	"math/rand"

	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/deck"
	"github.com/moncef-an/Tafaron/internal/game/game"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

var (
	ErrSamplingImpossible = errors.New("unable to find plausible card distribution matching void constraints")
)

// Tracker maintains card counts, observed plays, and inferred player voids.
type Tracker struct {
	PlayedCards map[card.Card]bool
	Voids       map[player.Position]map[card.Suit]bool
}

// NewTracker creates an empty belief state tracker for all 4 seats.
func NewTracker() *Tracker {
	t := &Tracker{
		PlayedCards: make(map[card.Card]bool, 32),
		Voids:       make(map[player.Position]map[card.Suit]bool, 4),
	}
	for _, p := range []player.Position{player.North, player.East, player.South, player.West} {
		t.Voids[p] = make(map[card.Suit]bool, 4)
	}
	return t
}

// Reset clears the belief state for a fresh deal.
func (t *Tracker) Reset() {
	t.PlayedCards = make(map[card.Card]bool, 32)
	for _, p := range []player.Position{player.North, player.East, player.South, player.West} {
		t.Voids[p] = make(map[card.Suit]bool, 4)
	}
}

// ObservePlay logs a played card and deducts suit voids when a player fails to follow suit.
func (t *Tracker) ObservePlay(pos player.Position, c card.Card, leadSuit card.Suit, isLead bool) {
	if !pos.IsValid() {
		return
	}
	t.PlayedCards[c] = true
	if !isLead && c.Suit != leadSuit {
		if t.Voids[pos] == nil {
			t.Voids[pos] = make(map[card.Suit]bool, 4)
		}
		t.Voids[pos][leadSuit] = true
	}
}

// SyncFromGame syncs the tracker with all completed tricks, the active trick,
// and any open Réussite sequences in g.
func (t *Tracker) SyncFromGame(g *game.Game, myPos player.Position) {
	if g == nil || !myPos.IsValid() {
		return
	}

	// If a new deal started without an explicit Reset(), previously played cards
	// can collide with our fresh hand; reset stale deal state automatically.
	for _, c := range g.Players[myPos].Hand {
		if t.PlayedCards[c] {
			t.Reset()
			break
		}
	}

	// Record all completed tricks from earlier in the deal (including post-bot plays)
	for _, completed := range g.CompletedTricks {
		t.observeTrick(completed)
	}

	// Record cards currently on the table in the active trick
	t.observeTrick(g.CurrentTrick)

	// In Réussite, any card already placed on the domino board is seen/played
	if g.CurrentContract == contract.Reussite && g.ReussiteBoard.IsOpened {
		for s := 0; s < 4; s++ {
			seq := g.ReussiteBoard.Suits[s]
			if !seq.IsOpen {
				continue
			}
			for r := seq.LowRank; r <= seq.HighRank; r++ {
				t.PlayedCards[card.Card{Suit: card.Suit(s), Rank: r}] = true
			}
		}
	}
}

func (t *Tracker) observeTrick(tr game.Trick) {
	leadSuit := tr.LeadSuit
	count := tr.CardsCount
	if count < 0 {
		count = 0
	}
	if count > len(tr.Cards) {
		count = len(tr.Cards)
	}
	if count > 0 && !leadSuit.IsValid() {
		leadSuit = tr.Cards[0].Card.Suit
	}
	for i := 0; i < count; i++ {
		pc := tr.Cards[i]
		t.ObservePlay(pc.Position, pc.Card, leadSuit, i == 0)
	}
}

// IsVoid returns whether the player is known to hold zero cards of the suit.
func (t *Tracker) IsVoid(pos player.Position, s card.Suit) bool {
	if t.Voids[pos] == nil {
		return false
	}
	return t.Voids[pos][s]
}

// SampleWorld distributes unseen cards to opponents matching all known void constraints.
func (t *Tracker) SampleWorld(g *game.Game, myPos player.Position, rng *rand.Rand) ([4]deck.Hand, error) {
	var world [4]deck.Hand
	if g == nil {
		return world, ErrNilGame
	}
	if !myPos.IsValid() {
		return world, ErrInvalidPlayer
	}
	if rng == nil {
		return world, errors.New("rng cannot be nil")
	}

	// Ensure tracker reflects all completed tricks, active trick, and Réussite board
	t.SyncFromGame(g, myPos)

	// My own hand is known with certainty
	myHand := make(deck.Hand, len(g.Players[myPos].Hand))
	copy(myHand, g.Players[myPos].Hand)
	world[myPos] = myHand

	// Identify unseen cards from the 32-card deck
	allDeck := deck.NewDeck()
	seen := make(map[card.Card]bool, 32)
	for _, c := range myHand {
		seen[c] = true
	}
	for c := range t.PlayedCards {
		seen[c] = true
	}

	var unseen []card.Card
	for _, c := range allDeck {
		if !seen[c] {
			unseen = append(unseen, c)
		}
	}

	// Identify remaining hand counts required for opponents
	allPositions := []player.Position{player.North, player.East, player.South, player.West}
	opponents := make([]player.Position, 0, 3)
	needed := make(map[player.Position]int, 3)
	totalNeeded := 0

	for _, p := range allPositions {
		if p == myPos {
			continue
		}
		cnt := len(g.Players[p].Hand)
		needed[p] = cnt
		totalNeeded += cnt
		if cnt > 0 {
			opponents = append(opponents, p)
		}
	}

	if len(unseen) < totalNeeded {
		return world, fmt.Errorf("%w: unseen=%d totalNeeded=%d", ErrSamplingImpossible, len(unseen), totalNeeded)
	}
	if len(unseen) > totalNeeded {
		// Synthetic partial-hand test case where fewer than 32 cards were dealt:
		// shuffle unseen candidates before sizing down so suits are not biased.
		rng.Shuffle(len(unseen), func(i, j int) {
			unseen[i], unseen[j] = unseen[j], unseen[i]
		})
		unseen = unseen[:totalNeeded]
	}

	// If no unseen cards remain, assignment is trivial
	if len(unseen) == 0 {
		for _, p := range opponents {
			world[p] = deck.Hand{}
		}
		return world, nil
	}

	// Multi-pass constraint-satisfying shuffle
	for attempt := 0; attempt < 50; attempt++ {
		// Shuffle unseen cards
		shuffled := make([]card.Card, len(unseen))
		copy(shuffled, unseen)
		rng.Shuffle(len(shuffled), func(i, j int) {
			shuffled[i], shuffled[j] = shuffled[j], shuffled[i]
		})

		hands := make(map[player.Position]deck.Hand, 3)
		for _, p := range opponents {
			hands[p] = make(deck.Hand, 0, needed[p])
		}

		success := true
		for _, c := range shuffled {
			// Find valid candidate opponents who need cards and are not void in c.Suit
			var candidates []player.Position
			for _, p := range opponents {
				if len(hands[p]) < needed[p] && !t.IsVoid(p, c.Suit) {
					candidates = append(candidates, p)
				}
			}

			if len(candidates) == 0 {
				success = false
				break
			}

			// Assign to candidate with the most remaining open capacity (or random tie)
			best := candidates[rng.Intn(len(candidates))]
			hands[best] = append(hands[best], c)
		}

		if success {
			for _, p := range opponents {
				world[p] = hands[p]
			}
			return world, nil
		}
	}

	// Graceful fallback if strict void constraints deadlock: relax voids
	fallbackShuffled := make([]card.Card, len(unseen))
	copy(fallbackShuffled, unseen)
	rng.Shuffle(len(fallbackShuffled), func(i, j int) {
		fallbackShuffled[i], fallbackShuffled[j] = fallbackShuffled[j], fallbackShuffled[i]
	})

	idx := 0
	for _, p := range opponents {
		k := needed[p]
		if idx+k <= len(fallbackShuffled) {
			world[p] = fallbackShuffled[idx : idx+k]
			idx += k
		} else {
			world[p] = fallbackShuffled[idx:]
			idx = len(fallbackShuffled)
		}
	}

	return world, nil
}
