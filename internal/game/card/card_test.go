package card

import "testing"

func TestCard_ConstantsAndEquality(t *testing.T) {
	suits := []Suit{Trefle, Coeur, Carreau, Pique}
	if len(suits) != 4 {
		t.Fatalf("expected 4 suits, got %d", len(suits))
	}

	ranks := []Rank{Sept, Huit, Neuf, Dix, Valet, Dame, Roi, As}
	if len(ranks) != 8 {
		t.Fatalf("expected 8 ranks, got %d", len(ranks))
	}

	c1 := Card{Suit: Coeur, Rank: Roi}
	c2 := Card{Suit: Coeur, Rank: Roi}
	c3 := Card{Suit: Pique, Rank: As}

	if c1 != c2 {
		t.Errorf("expected c1 and c2 to be equal: %v vs %v", c1, c2)
	}
	if c1 == c3 {
		t.Errorf("expected c1 and c3 to be different: %v vs %v", c1, c3)
	}
}
