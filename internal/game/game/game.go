package game

import (
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

type Game struct {
	// Players are the four seats at the table.
	Players [4]player.Player

	// Announcer is the position of the current announcer.
	Announcer player.Position

	// CurrentContract is the contract currently being played.
	CurrentContract contract.Contract

	// Status is the state of the match.
	Status GameStatus

	// PlayedContracts tracks, independently for each player position,
	// which contracts that player has already announced.
	PlayedContracts map[player.Position]map[contract.Contract]bool
}

// allPositions lists the four seats of the table.
var allPositions = [4]player.Position{
	player.North,
	player.East,
	player.South,
	player.West,
}

// NewGame returns a Game whose PlayedContracts map is fully initialized:
// every player position gets its own empty inner map, so writing to
// g.PlayedContracts[pos][c] never panics with "assignment to entry in nil map".
func NewGame(players [4]player.Player) *Game {
	played := make(map[player.Position]map[contract.Contract]bool, len(allPositions))
	for _, pos := range allPositions {
		played[pos] = make(map[contract.Contract]bool)
	}

	return &Game{
		Players:         players,
		Status:          Waiting,
		PlayedContracts: played,
	}
}

func (g *Game) IsValid() bool {
	if g == nil {
		return false
	}
	if !g.Status.IsValid() {
		return false
	}
	if !g.Announcer.IsValid() {
		return false
	}
	for i, p := range g.Players {
		if p.Position != allPositions[i] {
			return false
		}
	}
	if g.Status == Playing && !g.CurrentContract.IsValid() {
		return false
	}
	return true
}
