package service

import (
	"context"
	"fmt"

	"github.com/moncef-an/Tafaron/internal/dto"
	"github.com/moncef-an/Tafaron/internal/stats"
)

// StatsService provides business logic for querying player performance statistics.
type StatsService struct {
	repo stats.Repository
}

// NewStatsService constructs a StatsService.
func NewStatsService(repo stats.Repository) *StatsService {
	return &StatsService{repo: repo}
}

// GetPlayerStats retrieves player statistics for a specific game category.
func (s *StatsService) GetPlayerStats(ctx context.Context, playerID string, category stats.GameCategory) (*dto.PlayerStatsDTO, error) {
	st, err := s.repo.GetStats(ctx, playerID, category)
	if err != nil {
		return nil, fmt.Errorf("service get stats: %w", err)
	}

	return &dto.PlayerStatsDTO{
		PlayerID:          st.PlayerID,
		Category:          string(st.Category),
		CategoryLabel:     st.Category.String(),
		MatchesPlayed:     st.MatchesPlayed,
		MatchesWon:        st.MatchesWon,
		WinRate:           st.WinRate(),
		DealsPlayed:       st.DealsPlayed,
		TotalPoints:       st.TotalPoints,
		BestScore:         st.BestScore,
		AvgPointsPerDeal:  st.AvgPointsPerDeal(),
		AvgPointsPerMatch: st.AvgPointsPerMatch(),
		UpdatedAt:         st.UpdatedAt,
	}, nil
}

// GetAllPlayerStats retrieves all category records for a player.
func (s *StatsService) GetAllPlayerStats(ctx context.Context, playerID string) ([]dto.PlayerStatsDTO, error) {
	allStats, err := s.repo.GetAllStats(ctx, playerID)
	if err != nil {
		return nil, fmt.Errorf("service get all stats: %w", err)
	}

	result := make([]dto.PlayerStatsDTO, len(allStats))
	for i, st := range allStats {
		result[i] = dto.PlayerStatsDTO{
			PlayerID:          st.PlayerID,
			Category:          string(st.Category),
			CategoryLabel:     st.Category.String(),
			MatchesPlayed:     st.MatchesPlayed,
			MatchesWon:        st.MatchesWon,
			WinRate:           st.WinRate(),
			DealsPlayed:       st.DealsPlayed,
			TotalPoints:       st.TotalPoints,
			BestScore:         st.BestScore,
			AvgPointsPerDeal:  st.AvgPointsPerDeal(),
			AvgPointsPerMatch: st.AvgPointsPerMatch(),
			UpdatedAt:         st.UpdatedAt,
		}
	}
	return result, nil
}
