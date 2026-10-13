package game

import "fmt"

type GameStatus int

const (
	Waiting GameStatus = iota + 1
	Playing
	Finished
)

func (s GameStatus) IsValid() bool {
	return s >= Waiting && s <= Finished
}

func (s GameStatus) String() string {
	switch s {
	case Waiting:
		return "Waiting"
	case Playing:
		return "Playing"
	case Finished:
		return "Finished"
	default:
		return fmt.Sprintf("Unknown (%d)", s)
	}
}

