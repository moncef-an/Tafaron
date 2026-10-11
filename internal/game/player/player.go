package player

import (
	"fmt"

	"github.com/moncef-an/Tafaron/internal/game/deck"
)

type Player struct {
	ID       string
	Name     string
	Position Position
	Hand     deck.Hand
	Score    int
}

type Position int

const (
	North Position = iota
	East
	South
	West
)

func NextPosition(position Position) Position {
	next := (position + 1) % 4
	return next
}

func (p Position) String() string {
	switch p {
	case North:
		return "North"
	case East:
		return "East"
	case South:
		return "South"
	case West:
		return "West"
	default:
		return fmt.Sprintf("Unknown (%d)", p)
	}

}

func (p Position) IsValid() bool {
	return p >= North && p <= West
}
