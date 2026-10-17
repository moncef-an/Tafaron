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

func TestDeal_SliceIndependence(t *testing.T) {
	d := NewDeck()
	hands, err := d.Deal()
	if err != nil {
		t.Fatalf("unexpected error from Deal(): %v", err)
	}

	// Modify hand 0 by replacing its first card
	originalCard := hands[0][0]
	hands[0][0] = card.Card{Suit: card.Suit(99), Rank: card.Rank(99)}

	// Verify deck itself was not modified
	if d[0] == hands[0][0] {
		t.Errorf("mutating dealt hand modified the source deck; slice was aliased")
	}
	if d[0] != originalCard {
		t.Errorf("deck card changed, got %v, want %v", d[0], originalCard)
	}

	// Verify hand 1 was not affected
	if hands[1][0] == hands[0][0] {
		t.Errorf("mutating hand 0 affected hand 1")
	}
}

func TestHand_Contains(t *testing.T) {
	c1 := card.Card{Suit: card.Coeur, Rank: card.Roi}
	c2 := card.Card{Suit: card.Pique, Rank: card.As}
	c3 := card.Card{Suit: card.Trefle, Rank: card.Sept}

	h := Hand{c1, c2}

	if !h.Contains(c1) {
		t.Errorf("expected hand to contain %v", c1)
	}
	if !h.Contains(c2) {
		t.Errorf("expected hand to contain %v", c2)
	}
	if h.Contains(c3) {
		t.Errorf("expected hand to NOT contain %v", c3)
	}
}

func TestHand_RemoveCard(t *testing.T) {
	c1 := card.Card{Suit: card.Coeur, Rank: card.Roi}
	c2 := card.Card{Suit: card.Pique, Rank: card.As}
	c3 := card.Card{Suit: card.Trefle, Rank: card.Sept}

	original := Hand{c1, c2, c3}
	newHand, ok := original.RemoveCard(c2)
	if !ok {
		t.Fatalf("expected RemoveCard to return true for %v", c2)
	}
	if len(newHand) != 2 {
		t.Errorf("expected new hand length 2, got %d", len(newHand))
	}
	if newHand.Contains(c2) {
		t.Errorf("expected removed card %v to be gone from new hand", c2)
	}

	// Verify immutability: original slice must be untouched
	if len(original) != 3 {
		t.Errorf("original hand was mutated, length = %d", len(original))
	}
	if !original.Contains(c2) {
		t.Errorf("original hand lost card %v", c2)
	}

	// Attempt removing card not in hand
	missingCard := card.Card{Suit: card.Carreau, Rank: card.Dix}
	unmodifiedHand, ok := original.RemoveCard(missingCard)
	if ok {
		t.Errorf("expected RemoveCard to return false for missing card")
	}
	if len(unmodifiedHand) != len(original) {
		t.Errorf("expected hand length %d, got %d", len(original), len(unmodifiedHand))
	}
}

func TestHand_HasSuit(t *testing.T) {
	h := Hand{
		card.Card{Suit: card.Coeur, Rank: card.Roi},
		card.Card{Suit: card.Pique, Rank: card.As},
	}

	if !h.HasSuit(card.Coeur) {
		t.Errorf("expected HasSuit(Coeur) to be true")
	}
	if !h.HasSuit(card.Pique) {
		t.Errorf("expected HasSuit(Pique) to be true")
	}
	if h.HasSuit(card.Trefle) {
		t.Errorf("expected HasSuit(Trefle) to be false")
	}
	if h.HasSuit(card.Carreau) {
		t.Errorf("expected HasSuit(Carreau) to be false")
	}
}

func TestHand_HasOnlySuit(t *testing.T) {
	empty := Hand{}
	if empty.HasOnlySuit(card.Coeur) {
		t.Errorf("expected empty hand HasOnlySuit to be false")
	}

	mixed := Hand{
		card.Card{Suit: card.Coeur, Rank: card.Roi},
		card.Card{Suit: card.Pique, Rank: card.As},
	}
	if mixed.HasOnlySuit(card.Coeur) {
		t.Errorf("expected mixed hand HasOnlySuit(Coeur) to be false")
	}

	onlyHearts := Hand{
		card.Card{Suit: card.Coeur, Rank: card.Sept},
		card.Card{Suit: card.Coeur, Rank: card.Roi},
		card.Card{Suit: card.Coeur, Rank: card.As},
	}
	if !onlyHearts.HasOnlySuit(card.Coeur) {
		t.Errorf("expected onlyHearts HasOnlySuit(Coeur) to be true")
	}
	if onlyHearts.HasOnlySuit(card.Pique) {
		t.Errorf("expected onlyHearts HasOnlySuit(Pique) to be false")
	}
}
