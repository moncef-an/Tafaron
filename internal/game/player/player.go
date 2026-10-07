package player

import "github.com/moncef-an/Tafaron/internal/game/deck"

type Player struct {
	ID       string
	Name     string
	Position Position
	Hand     deck.Hand
	Score    int
}

type Position int

const (
	North Position = 0
	East  Position = 1
	South Position = 2
	West  Position = 3
)

func NextPosition(position Position)Position{
	next := (position + 1) %4
	return next
}