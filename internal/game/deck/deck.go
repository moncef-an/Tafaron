package deck

import (
	"errors"
	"math/rand"

	"github.com/moncef-an/Tafaron/internal/game/card"
)

type Deck []card.Card

func NewDeck() Deck {
	Deck := make(Deck, 0, 32)
	for i := card.Trefle; i <= card.Pique; i++ {
		for j := card.Sept; j <= card.As; j++ {
			Deck = append(Deck, card.Card{
				Suit: i,
				Rank: j,
			})
		}
	}
	return Deck
}

func (d Deck) Shuffle() {
	rand.Shuffle(len(d), func(i, j int) {
		d[i], d[j] = d[j], d[i]
	})
}

func (d Deck) Len() int {
	return len(d)
}

type Hand []card.Card

func (d Deck) Deal() ([4]Hand, error) {
	if len(d) != 32 {
		return [4]Hand{}, errors.New("deck must contain 32 cards")
	}
	var hand [4]Hand
	for i := 0; i < 4; i++ {
		hand[i] = Hand(d[i*8 : (i+1)*8])
	}
	return hand, nil

}
