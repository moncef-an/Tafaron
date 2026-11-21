package card

import "fmt"

type Suit int
type Rank int

// Backwards-compatible aliases
type suit = Suit
type rank = Rank

const (
	Trefle  Suit = 0
	Coeur   Suit = 1
	Carreau Suit = 2
	Pique   Suit = 3
)

const (
	Sept  Rank = 1
	Huit  Rank = 2
	Neuf  Rank = 3
	Dix   Rank = 4
	Valet Rank = 5
	Dame  Rank = 6
	Roi   Rank = 7
	As    Rank = 8
)

type Card struct {
	Suit Suit
	Rank Rank
}

func NewCard(s Suit, r Rank) Card {
	return Card{Suit: s, Rank: r}
}

func (s Suit) IsValid() bool {
	return s >= Trefle && s <= Pique
}

func (s Suit) String() string {
	switch s {
	case Trefle:
		return "Trèfle"
	case Coeur:
		return "Cœur"
	case Carreau:
		return "Carreau"
	case Pique:
		return "Pique"
	default:
		return fmt.Sprintf("Suit(%d)", s)
	}
}

func (s Suit) Symbol() string {
	switch s {
	case Trefle:
		return "♣"
	case Coeur:
		return "♥"
	case Carreau:
		return "♦"
	case Pique:
		return "♠"
	default:
		return "?"
	}
}

func (r Rank) IsValid() bool {
	return r >= Sept && r <= As
}

func (r Rank) String() string {
	switch r {
	case Sept:
		return "Sept"
	case Huit:
		return "Huit"
	case Neuf:
		return "Neuf"
	case Dix:
		return "Dix"
	case Valet:
		return "Valet"
	case Dame:
		return "Dame"
	case Roi:
		return "Roi"
	case As:
		return "As"
	default:
		return fmt.Sprintf("Rank(%d)", r)
	}
}

func (r Rank) ShortString() string {
	switch r {
	case Sept:
		return "7"
	case Huit:
		return "8"
	case Neuf:
		return "9"
	case Dix:
		return "10"
	case Valet:
		return "V"
	case Dame:
		return "D"
	case Roi:
		return "R"
	case As:
		return "A"
	default:
		return fmt.Sprintf("%d", r)
	}
}

func (c Card) String() string {
	return fmt.Sprintf("%s de %s", c.Rank.String(), c.Suit.String())
}

func (c Card) ShortString() string {
	return fmt.Sprintf("%s%s", c.Rank.ShortString(), c.Suit.Symbol())
}
