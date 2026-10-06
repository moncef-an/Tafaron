package deck

import (
	"reflect"
	"testing"

	"github.com/moncef-an/Tafaron/internal/game/card"
)

func TestNewDeck(t *testing.T) {
	d := NewDeck()
	if len(d) != 32 {
		t.Errorf("Expected deck length of 32, but got %d", len(d))
	}

	seen := make(map[card.Card]bool)
	for _, c := range d {
		if seen[c] {
			t.Errorf("Duplicate card found: %v", c)
		}
		seen[c] = true
	}

	if len(seen) != 32 {
		t.Errorf("Expected 32 unique cards, but got %d", len(seen))
	}
}

func TestShuffle(t *testing.T) {
	d := NewDeck()
	originalDeck := make(Deck, len(d))
	copy(originalDeck, d)

	changed := false
	for i := 0; i < 5; i++ {
		d.Shuffle()

		if len(d) != 32 {
			t.Fatalf("Deck length changed after shuffle, got %d", len(d))
		}

		if !reflect.DeepEqual(d, originalDeck) {
			changed = true
			break
		}
	}

	if !changed {
		t.Errorf("Deck order did not change after 5 shuffles")
	}

	// Verify all original cards are still present exactly once
	seen := make(map[card.Card]bool)
	for _, c := range d {
		seen[c] = true
	}

	if len(seen) != 32 {
		t.Errorf("Shuffled deck does not contain all 32 original cards")
	}
}

func TestDeal(t *testing.T) {
	d := NewDeck()
	hands, err := d.Deal()
	if err != nil {
		t.Fatalf("Unexpected error from Deal(): %v", err)
	}

	if len(hands) != 4 {
		t.Errorf("Expected 4 hands, got %d", len(hands))
	}

	seen := make(map[card.Card]bool)
	cardCount := 0

	for i, h := range hands {
		if len(h) != 8 {
			t.Errorf("Expected hand %d to have 8 cards, got %d", i, len(h))
		}
		for _, c := range h {
			if seen[c] {
				t.Errorf("Duplicate card found in dealt hands: %v", c)
			}
			seen[c] = true
			cardCount++
		}
	}

	if cardCount != 32 {
		t.Errorf("Expected 32 cards dealt in total, got %d", cardCount)
	}

	// Test invalid deck size
	invalidDeck := Deck{card.Card{Suit: card.Trefle, Rank: card.As}}
	_, err = invalidDeck.Deal()
	if err == nil {
		t.Errorf("Expected error when dealing invalid deck size, got nil")
	}
}
