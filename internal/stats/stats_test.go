package stats

import (
	"context"
	"testing"
)

func TestPlayerStats_Formulas(t *testing.T) {
	st := &PlayerStats{
		PlayerID:      "u-1",
		Category:      CategoryOfflinePlayer,
		MatchesPlayed: 10,
		MatchesWon:    6,
		DealsPlayed:   120,
		TotalPoints:   600,
		BestScore:     150,
	}

	if st.WinRate() != 60.0 {
		t.Errorf("expected WinRate 60.0, got %.2f", st.WinRate())
	}
	if st.AvgPointsPerDeal() != 5.0 {
		t.Errorf("expected AvgPointsPerDeal 5.0, got %.2f", st.AvgPointsPerDeal())
	}
	if st.AvgPointsPerMatch() != 60.0 {
		t.Errorf("expected AvgPointsPerMatch 60.0, got %.2f", st.AvgPointsPerMatch())
	}

	// Zero match guard
	zeroSt := &PlayerStats{}
	if zeroSt.WinRate() != 0.0 || zeroSt.AvgPointsPerDeal() != 0.0 || zeroSt.AvgPointsPerMatch() != 0.0 {
		t.Error("expected zero metrics for unplayed stats")
	}
}

func TestMemoryRepository_RecordAndRetrieve(t *testing.T) {
	ctx := context.Background()
	repo := NewMemoryRepository()

	// Initial query returns ErrStatsNotFound
	_, err := repo.GetStats(ctx, "u-test", CategoryOfflineExpert)
	if err != ErrStatsNotFound {
		t.Fatalf("expected ErrStatsNotFound, got %v", err)
	}

	// Record match 1 (loss, +40 pts)
	err = repo.RecordMatchOutcome(ctx, "u-test", CategoryOfflineExpert, false, 40, 24)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}

	st, err := repo.GetStats(ctx, "u-test", CategoryOfflineExpert)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if st.MatchesPlayed != 1 || st.MatchesWon != 0 || st.TotalPoints != 40 || st.BestScore != 40 {
		t.Errorf("unexpected stat values after match 1: %+v", st)
	}

	// Record match 2 (win, +120 pts)
	err = repo.RecordMatchOutcome(ctx, "u-test", CategoryOfflineExpert, true, 120, 24)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}

	st, err = repo.GetStats(ctx, "u-test", CategoryOfflineExpert)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if st.MatchesPlayed != 2 || st.MatchesWon != 1 || st.TotalPoints != 160 || st.BestScore != 120 {
		t.Errorf("unexpected stat values after match 2: %+v", st)
	}

	// Category isolation: CategoryOfflineBaby must still be empty
	_, err = repo.GetStats(ctx, "u-test", CategoryOfflineBaby)
	if err != ErrStatsNotFound {
		t.Fatalf("expected CategoryOfflineBaby to be empty, got %v", err)
	}

	// Record baby match
	_ = repo.RecordMatchOutcome(ctx, "u-test", CategoryOfflineBaby, true, 200, 6)

	all, err := repo.GetAllStats(ctx, "u-test")
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if len(all) != 2 {
		t.Fatalf("expected 2 distinct category records, got %d", len(all))
	}
}
