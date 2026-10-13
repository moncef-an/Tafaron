package game

import (
	"errors"

	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

var (
	ErrNilGame          = errors.New("game is nil")
	ErrInvalidStatus    = errors.New("game status must be Waiting to select a contract")
	ErrInvalidAnnouncer = errors.New("invalid announcer position")
	ErrInvalidContract  = errors.New("contract is invalid")
	ErrContractPlayed   = errors.New("contract has already been played by this announcer")
)

type Game struct {
	Players   [4]player.Player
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

func (g *Game) RemainingContracts(pos player.Position) []contract.Contract {
	if g == nil || !pos.IsValid() {
		return nil
	}

	allContracts := []contract.Contract{
		contract.RoiDeCoeur,
		contract.LesPlis,
		contract.LesDames,
		contract.LesCoeurs,
		contract.Reussite,
		contract.Salade,
	}

	playedMap := g.PlayedContracts[pos]
	var remaining []contract.Contract

	for _, c := range allContracts {
		if playedMap == nil || !playedMap[c] {
			remaining = append(remaining, c)
		}
	}

	return remaining
}

func (g *Game) SelectContract(c contract.Contract) error {
	if g == nil {
		return ErrNilGame
	}
	if g.Status != Waiting {
		return ErrInvalidStatus
	}
	if !g.Announcer.IsValid() {
		return ErrInvalidAnnouncer
	}
	if !c.IsValid() {
		return ErrInvalidContract
	}
	if g.PlayedContracts != nil && g.PlayedContracts[g.Announcer][c] {
		return ErrContractPlayed
	}

	if g.PlayedContracts == nil {
		g.PlayedContracts = make(map[player.Position]map[contract.Contract]bool)
	}
	if g.PlayedContracts[g.Announcer] == nil {
		g.PlayedContracts[g.Announcer] = make(map[contract.Contract]bool)
	}
	g.PlayedContracts[g.Announcer][c] = true
	g.CurrentContract = c
	g.Status = Playing

	return nil
}
