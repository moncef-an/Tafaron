package history

import (
	"context"
	"testing"
	"time"

	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/match"
	"github.com/moncef-an/Tafaron/internal/game/player"
	"github.com/moncef-an/Tafaron/internal/stats"
)

func TestMemoryRepository_SaveAndGetMatch(t *testing.T) {
	ctx := context.Background()
	repo := NewMemoryRepository()

	// Initial get returns ErrMatchNotFound
	_, err := repo.GetMatch(ctx, "m-none")
	if err != ErrMatchNotFound {
		t.Fatalf("expected ErrMatchNotFound, got %v", err)
	}

	rec := &MatchRecord{
		ID:         "m-100",
		Mode:       match.ModeQuick6,
		Category:   stats.CategoryOfflinePlayer,
		TotalDeals: 6,
		WinnerID:   "u-alice",
		StartedAt:  time.Now().Add(-15 * time.Minute),
		FinishedAt: time.Now(),
		Participants: []ParticipantRecord{
			{MatchID: "m-100", PlayerID: "u-alice", PlayerName: "Alice", Position: player.North, FinalScore: 160, Rank: 1, IsWinner: true},
			{MatchID: "m-100", PlayerID: "bot-1", PlayerName: "Bob", Position: player.East, FinalScore: 40, Rank: 2, IsWinner: false},
			{MatchID: "m-100", PlayerID: "bot-2", PlayerName: "Charlie", Position: player.South, FinalScore: -80, Rank: 3, IsWinner: false},
			{MatchID: "m-100", PlayerID: "bot-3", PlayerName: "Dave", Position: player.West, FinalScore: -120, Rank: 4, IsWinner: false},
		},
		Deals: []DealHistoryRecord{
			{MatchID: "m-100", DealNumber: 1, SeriesNumber: 1, Announcer: player.North, Contract: contract.Reussite, Scores: [4]int{200, 120, 0, 0}},
		},
	}

	if err := repo.SaveMatch(ctx, rec); err != nil {
		t.Fatalf("failed to save match: %v", err)
	}

	got, err := repo.GetMatch(ctx, "m-100")
	if err != nil {
		t.Fatalf("failed to retrieve match: %v", err)
	}
	if got.WinnerID != "u-alice" || len(got.Participants) != 4 || len(got.Deals) != 1 {
		t.Errorf("mismatched retrieved match: %+v", got)
	}

	// List matches by player
	matches, err := repo.ListMatchesByPlayer(ctx, "u-alice", 10, 0)
	if err != nil {
		t.Fatalf("failed listing matches: %v", err)
	}
	if len(matches) != 1 || matches[0].ID != "m-100" {
		t.Errorf("unexpected matches listed: %v", matches)
	}

	// Non-existent player
	matches, err = repo.ListMatchesByPlayer(ctx, "u-unknown", 10, 0)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if len(matches) != 0 {
		t.Errorf("expected 0 matches for unknown player, got %d", len(matches))
	}
}
