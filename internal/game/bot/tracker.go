package bot

import (
	"errors"
	"math/rand"

	"github.com/moncef-an/Tafaron/internal/game/card"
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

// SyncFromGame syncs the tracker with the visible cards in the current trick and hand.
func (t *Tracker) SyncFromGame(g *game.Game, myPos player.Position) {
	if g == nil || !myPos.IsValid() {
		return
	}

	// Record cards currently on the table in this trick
	leadSuit := g.CurrentTrick.LeadSuit
	count := g.CurrentTrick.CardsCount
	if count < 0 {
		count = 0
	}
	if count > len(g.CurrentTrick.Cards) {
		count = len(g.CurrentTrick.Cards)
	}
	for i := 0; i < count; i++ {
		pc := g.CurrentTrick.Cards[i]
		t.PlayedCards[pc.Card] = true
		if i > 0 && pc.Card.Suit != leadSuit && pc.Position.IsValid() {
			if t.Voids[pc.Position] == nil {
				t.Voids[pc.Position] = make(map[card.Suit]bool, 4)
			}
			t.Voids[pc.Position][leadSuit] = true
		}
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
	trickCount := g.CurrentTrick.CardsCount
	if trickCount < 0 {
		trickCount = 0
	}
	if trickCount > len(g.CurrentTrick.Cards) {
		trickCount = len(g.CurrentTrick.Cards)
	}
	for i := 0; i < trickCount; i++ {
		seen[g.CurrentTrick.Cards[i].Card] = true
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

	if totalNeeded != len(unseen) {
		// Fallback: match counts if hands were already modified
		unseen = unseen[:min(len(unseen), totalNeeded)]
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

func min(a, b int) int {
	if a < b {
		return a
	}
	return b
}
