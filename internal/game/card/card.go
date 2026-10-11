package card

type suit int
type rank int

const (
	Trefle  suit = 0
	Coeur   suit = 1
	Carreau suit = 2
	Pique   suit = 3
)

const (
	Sept  rank = 1
	Huit  rank = 2
	Neuf  rank = 3
	Dix   rank = 4
	Valet rank = 5
	Dame  rank = 6
	Roi   rank = 7
	As    rank = 8
)

type Card struct {
	Suit suit
	Rank rank
}
