package game

import (
	"errors"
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

func TestGame_RemainingContracts_NoneDeclared(t *testing.T) {
	g := NewGame([4]player.Player{})
	remaining := g.RemainingContracts(player.North)
	if len(remaining) != 6 {
		t.Errorf("Expected 6 remaining contracts, got %d", len(remaining))
	}
}

func TestGame_RemainingContracts_OneDeclared(t *testing.T) {
	g := NewGame([4]player.Player{})
	g.PlayedContracts[player.North][contract.RoiDeCoeur] = true

	remaining := g.RemainingContracts(player.North)
	if len(remaining) != 5 {
		t.Errorf("Expected 5 remaining contracts, got %d", len(remaining))
	}
	for _, c := range remaining {
		if c == contract.RoiDeCoeur {
			t.Errorf("Expected RoiDeCoeur to be excluded from remaining contracts")
		}
	}
}

func TestGame_RemainingContracts_ThreeDeclared(t *testing.T) {
	g := NewGame([4]player.Player{})
	g.PlayedContracts[player.North][contract.RoiDeCoeur] = true
	g.PlayedContracts[player.North][contract.LesPlis] = true
	g.PlayedContracts[player.North][contract.LesDames] = true

	remaining := g.RemainingContracts(player.North)
	if len(remaining) != 3 {
		t.Errorf("Expected 3 remaining contracts, got %d", len(remaining))
	}
}

func TestGame_RemainingContracts_AllDeclared(t *testing.T) {
	g := NewGame([4]player.Player{})
	contracts := []contract.Contract{
		contract.RoiDeCoeur,
		contract.LesPlis,
		contract.LesDames,
		contract.LesCoeurs,
		contract.Reussite,
		contract.Salade,
	}
	for _, c := range contracts {
		g.PlayedContracts[player.North][c] = true
	}

	remaining := g.RemainingContracts(player.North)
	if len(remaining) != 0 {
		t.Errorf("Expected 0 remaining contracts, got %d", len(remaining))
	}
}

func TestGame_RemainingContracts_IndependentPerPosition(t *testing.T) {
	g := NewGame([4]player.Player{})
	g.PlayedContracts[player.North][contract.RoiDeCoeur] = true

	remainingEast := g.RemainingContracts(player.East)
	if len(remainingEast) != 6 {
		t.Errorf("Expected 6 remaining contracts for East, got %d", len(remainingEast))
	}
}

func TestGame_RemainingContracts_InvalidPosition(t *testing.T) {
	g := NewGame([4]player.Player{})
	invalidPos := player.Position(99)

	defer func() {
		if r := recover(); r != nil {
			t.Errorf("RemainingContracts panicked on invalid position: %v", r)
		}
	}()

	remaining := g.RemainingContracts(invalidPos)
	if len(remaining) != 0 {
		t.Errorf("Expected empty contracts for invalid position, got %d", len(remaining))
	}
}

func TestGame_SelectContract_NilGame(t *testing.T) {
	var g *Game
	err := g.SelectContract(contract.RoiDeCoeur)
	if err == nil {
		t.Error("Expected error for nil game, got nil")
	}
}

func TestGame_SelectContract_InvalidStatusPlaying(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}
	g := NewGame(players)
	g.Status = Playing
	g.Announcer = player.North

	err := g.SelectContract(contract.RoiDeCoeur)
	if err == nil {
		t.Error("Expected error when selecting contract in Playing status, got nil")
	}
}

func TestGame_SelectContract_InvalidStatusFinished(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}
	g := NewGame(players)
	g.Status = Finished
	g.Announcer = player.North

	err := g.SelectContract(contract.RoiDeCoeur)
	if err == nil {
		t.Error("Expected error when selecting contract in Finished status, got nil")
	}
}

func TestGame_SelectContract_InvalidContract(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}
	g := NewGame(players)
	g.Status = Waiting
	g.Announcer = player.North

	invalidContract := contract.Contract(99)
	err := g.SelectContract(invalidContract)
	if err == nil {
		t.Error("Expected error for invalid contract, got nil")
	}
}

func TestGame_SelectContract_AlreadyPlayed(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}
	g := NewGame(players)
	g.Status = Waiting
	g.Announcer = player.North
	g.PlayedContracts[player.North][contract.RoiDeCoeur] = true

	err := g.SelectContract(contract.RoiDeCoeur)
	if err == nil {
		t.Error("Expected error when selecting an already played contract, got nil")
	}
}

func TestGame_SelectContract_SuccessAndAtomicity(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}
	g := NewGame(players)
	g.Status = Waiting
	g.Announcer = player.North

	err := g.SelectContract(contract.Contract(99))
	if err == nil {
		t.Fatal("Expected error for invalid contract")
	}
	if g.Status != Waiting {
		t.Errorf("Expected status to remain Waiting after failed selection, got %v", g.Status)
	}
	if g.CurrentContract != 0 {
		t.Errorf("Expected CurrentContract to remain empty/zero, got %v", g.CurrentContract)
	}
	if g.PlayedContracts[player.North][contract.RoiDeCoeur] {
		t.Error("Expected PlayedContracts not to record anything on failure")
	}

	err = g.SelectContract(contract.RoiDeCoeur)
	if err != nil {
		t.Fatalf("Expected successful contract selection, got error: %v", err)
	}

	if g.Status != Playing {
		t.Errorf("Expected Status to become Playing, got %v", g.Status)
	}
	if g.CurrentContract != contract.RoiDeCoeur {
		t.Errorf("Expected CurrentContract to be RoiDeCoeur, got %v", g.CurrentContract)
	}
	if !g.PlayedContracts[player.North][contract.RoiDeCoeur] {
		t.Error("Expected contract to be recorded in PlayedContracts for North")
	}
}

func TestGame_SelectContract_InvalidAnnouncer(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}
	g := NewGame(players)
	g.Status = Waiting
	g.Announcer = player.Position(99)

	err := g.SelectContract(contract.RoiDeCoeur)
	if err == nil {
		t.Fatal("Expected error for invalid announcer position, got nil")
	}
	if !errors.Is(err, ErrInvalidAnnouncer) {
		t.Errorf("Expected ErrInvalidAnnouncer, got %v", err)
	}
	if g.Status != Waiting {
		t.Errorf("Expected status to remain Waiting, got %v", g.Status)
	}
	if g.CurrentContract != 0 {
		t.Errorf("Expected CurrentContract to remain empty/zero, got %v", g.CurrentContract)
	}
	for _, pos := range allPositions {
		if len(g.PlayedContracts[pos]) != 0 {
			t.Errorf("Expected PlayedContracts for %v to remain empty, got %v", pos, g.PlayedContracts[pos])
		}
	}
}

func TestGame_SelectContract_AnnouncerIndependence(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}
	g := NewGame(players)
	g.Status = Waiting
	g.Announcer = player.North

	// Mark contract as played for East only
	g.PlayedContracts[player.East][contract.RoiDeCoeur] = true

	// North should still be able to select that same contract
	err := g.SelectContract(contract.RoiDeCoeur)
	if err != nil {
		t.Fatalf("Expected North to successfully select contract played by East, got error: %v", err)
	}
	if g.Status != Playing {
		t.Errorf("Expected Status to become Playing, got %v", g.Status)
	}
	if g.CurrentContract != contract.RoiDeCoeur {
		t.Errorf("Expected CurrentContract to be RoiDeCoeur, got %v", g.CurrentContract)
	}
	if !g.PlayedContracts[player.North][contract.RoiDeCoeur] {
		t.Error("Expected contract to be recorded in PlayedContracts for North")
	}
	if !g.PlayedContracts[player.East][contract.RoiDeCoeur] {
		t.Error("Expected contract to remain recorded in PlayedContracts for East")
	}
}
