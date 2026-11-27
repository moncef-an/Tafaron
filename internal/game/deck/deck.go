package deck

import (
	"crypto/rand"
	"encoding/binary"
	"errors"
	"math/big"
	mrand "math/rand"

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

// Shuffle performs an unbiased Fisher-Yates shuffle using crypto/rand.
func (d Deck) Shuffle() {
	for i := len(d) - 1; i > 0; i-- {
		n, err := rand.Int(rand.Reader, big.NewInt(int64(i+1)))
		if err != nil {
			// Fallback to a crypto-seeded PRNG if Reader unexpectedly fails
			var b [8]byte
			_, _ = rand.Read(b[:])
			r := mrand.New(mrand.NewSource(int64(binary.LittleEndian.Uint64(b[:]))))
			j := r.Intn(i + 1)
			d[i], d[j] = d[j], d[i]
			continue
		}
		j := int(n.Int64())
		d[i], d[j] = d[j], d[i]
	}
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
		h := make(Hand, 8)
		copy(h, d[i*8:(i+1)*8])
		hand[i] = h
	}
	return hand, nil
}

// Contains returns true if the hand contains the specified card.
func (h Hand) Contains(c card.Card) bool {
	for _, cardInHand := range h {
		if cardInHand == c {
			return true
		}
	}
	return false
}

// RemoveCard returns a new Hand with the first occurrence of c removed,
// and a boolean indicating whether the card was found and removed.
// The original Hand slice is not modified.
func (h Hand) RemoveCard(c card.Card) (Hand, bool) {
	for i, cardInHand := range h {
		if cardInHand == c {
			newHand := make(Hand, 0, len(h)-1)
			newHand = append(newHand, h[:i]...)
			newHand = append(newHand, h[i+1:]...)
			return newHand, true
		}
	}
	return h, false
}

// HasSuit returns true if the hand contains at least one card of the specified suit.
func (h Hand) HasSuit(s card.Suit) bool {
	for _, c := range h {
		if c.Suit == s {
			return true
		}
	}
	return false
}

// HasOnlySuit returns true if the hand is non-empty and contains only cards of the specified suit.
func (h Hand) HasOnlySuit(s card.Suit) bool {
	if len(h) == 0 {
		return false
	}
	for _, c := range h {
		if c.Suit != s {
			return false
		}
	}
	return true
}
