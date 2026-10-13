package game

import (
	"testing"

	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

func TestNewGame_InitializesInnerMapsForEveryPosition(t *testing.T) {
	g := NewGame([4]player.Player{})

	for _, pos := range allPositions {
		inner, ok := g.PlayedContracts[pos]
		if !ok || inner == nil {
			t.Fatalf("PlayedContracts[%v] must be initialized, got %v", pos, inner)
		}
	}
}

func TestGame_PlayedContracts_AreIsolatedPerAnnouncer(t *testing.T) {
	g := NewGame([4]player.Player{})

	c := contract.Contract(1)

	// Must not panic: inner maps are initialized by NewGame.
	g.PlayedContracts[player.North][c] = true

	if !g.PlayedContracts[player.North][c] {
		t.Fatalf("contract %v should be recorded for North", c)
	}

	for _, pos := range []player.Position{player.East, player.South, player.West} {
		if g.PlayedContracts[pos][c] {
			t.Errorf("contract %v leaked to %v; announcers must be independent", c, pos)
		}
		if len(g.PlayedContracts[pos]) != 0 {
			t.Errorf("PlayedContracts[%v] should be empty, got %v", pos, g.PlayedContracts[pos])
		}
	}
}

func TestGame_IsValid_NilGame(t *testing.T) {
	var g *Game
	if g.IsValid() {
		t.Error("Expected nil game to be invalid")
	}
}

func TestGame_IsValid_ValidGame(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}

	g := NewGame(players)
	g.Status = Waiting
	g.Announcer = player.North

	if !g.IsValid() {
		t.Error("Expected game to be valid, but got invalid")
	}
}

func TestGame_IsValid_InvalidStatus(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}

	g := NewGame(players)
	g.Status = GameStatus(99)
	g.Announcer = player.North

	if g.IsValid() {
		t.Error("Expected game with invalid status to be invalid")
	}
}

func TestNewGame_InitializesStatusToWaiting(t *testing.T) {
	g := NewGame([4]player.Player{})
	if g.Status != Waiting {
		t.Fatalf("expected Status to be Waiting, got %v", g.Status)
	}
}

func TestGame_IsValid_PlayingStatus_InvalidContract(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}

	g := NewGame(players)
	g.Status = Playing
	g.Announcer = player.North
	g.CurrentContract = contract.Contract(0)

	if g.IsValid() {
		t.Error("Expected game in Playing status with invalid contract to be invalid")
	}
}

func TestGame_IsValid_PlayingStatus_ValidContract(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}

	g := NewGame(players)
	g.Status = Playing
	g.Announcer = player.North
	g.CurrentContract = contract.RoiDeCoeur

	if !g.IsValid() {
		t.Error("Expected game in Playing status with valid contract (RoiDeCoeur) to be valid")
	}
}

func TestGame_IsValid_PlayerPositionMismatch(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}

	g := NewGame(players)
	g.Status = Waiting
	g.Announcer = player.North

	// Modify a player's Position field so that it mismatches their array slot index
	g.Players[1].Position = player.West

	if g.IsValid() {
		t.Error("Expected game with player position mismatch to be invalid")
	}
}
