package card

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
