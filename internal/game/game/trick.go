package game

import (
	"errors"

	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

var (
	ErrNotPlayerTurn           = errors.New("not player's turn to act")
	ErrCardNotInHand           = errors.New("card is not in player's hand")
	ErrHeartLeadForbidden      = errors.New("cannot lead a Heart until Hearts are broken or hand contains only Hearts")
	ErrMustFollowSuit          = errors.New("must follow the led suit if able")
	ErrInvalidContractForTrick = errors.New("contract does not use trick-taking rules")
)

// PlayedCard captures a card played to the table.
type PlayedCard struct {
	Position player.Position
	Card     card.Card
}

// Trick captures the 4-card sequence in progress.
type Trick struct {
	Leader     player.Position
	LeadSuit   card.Suit
	Cards      [4]PlayedCard
	CardsCount int
}

// DealStats accumulates scoring metrics across 8 tricks.
type DealStats struct {
	TricksWon         map[player.Position]int // sum = 8
	HeartsWon         map[player.Position]int // sum = 8
	QueensWon         map[player.Position]int // sum = 4
	KingOfHeartsTaker map[player.Position]int // sum = 1
}

// NewDealStats initializes a zeroed DealStats map for all 4 positions.
func NewDealStats() DealStats {
	tricks := make(map[player.Position]int, len(allPositions))
	hearts := make(map[player.Position]int, len(allPositions))
	queens := make(map[player.Position]int, len(allPositions))
	king := make(map[player.Position]int, len(allPositions))

	for _, pos := range allPositions {
		tricks[pos] = 0
		hearts[pos] = 0
		queens[pos] = 0
		king[pos] = 0
	}

	return DealStats{
		TricksWon:         tricks,
		HeartsWon:         hearts,
		QueensWon:         queens,
		KingOfHeartsTaker: king,
	}
}
