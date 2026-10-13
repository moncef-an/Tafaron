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