package service

import (
	"context"
	"fmt"

	"github.com/moncef-an/Tafaron/internal/dto"
	"github.com/moncef-an/Tafaron/internal/history"
)

// HistoryService provides business logic for querying match history and deal logs.
type HistoryService struct {
	repo history.Repository
}

// NewHistoryService constructs a HistoryService.
func NewHistoryService(repo history.Repository) *HistoryService {
	return &HistoryService{repo: repo}
}

// GetMatch retrieves the complete detailed record of a match.
func (s *HistoryService) GetMatch(ctx context.Context, matchID string) (*dto.MatchDetailDTO, error) {
	rec, err := s.repo.GetMatch(ctx, matchID)
	if err != nil {
		return nil, fmt.Errorf("service get match: %w", err)
	}

	participants := make([]dto.ParticipantDTO, len(rec.Participants))
	for i, p := range rec.Participants {
		participants[i] = dto.ParticipantDTO{
			PlayerID:   p.PlayerID,
			PlayerName: p.PlayerName,
			Position:   int(p.Position),
			FinalScore: p.FinalScore,
			Rank:       p.Rank,
			IsWinner:   p.IsWinner,
		}
	}

	deals := make([]dto.DealHistoryDTO, len(rec.Deals))
	for i, d := range rec.Deals {
		deals[i] = dto.DealHistoryDTO{
			DealNumber:   d.DealNumber,
			SeriesNumber: d.SeriesNumber,
			Announcer:    int(d.Announcer),
			Contract:     d.Contract.String(),
			ContractID:   int(d.Contract),
			Scores:       d.Scores,
		}
	}

	return &dto.MatchDetailDTO{
		MatchSummaryDTO: dto.MatchSummaryDTO{
			ID:           rec.ID,
			Mode:         rec.Mode.String(),
			Category:     string(rec.Category),
			TotalDeals:   rec.TotalDeals,
			WinnerID:     rec.WinnerID,
			StartedAt:    rec.StartedAt,
			FinishedAt:   rec.FinishedAt,
			Participants: participants,
		},
		Deals: deals,
	}, nil
}

// ListMatchesByPlayer retrieves recent match records for a player.
func (s *HistoryService) ListMatchesByPlayer(ctx context.Context, playerID string, limit, offset int) ([]dto.MatchSummaryDTO, error) {
	matches, err := s.repo.ListMatchesByPlayer(ctx, playerID, limit, offset)
	if err != nil {
		return nil, fmt.Errorf("service list matches: %w", err)
	}

	result := make([]dto.MatchSummaryDTO, len(matches))
	for i, m := range matches {
		participants := make([]dto.ParticipantDTO, len(m.Participants))
		for j, p := range m.Participants {
			participants[j] = dto.ParticipantDTO{
				PlayerID:   p.PlayerID,
				PlayerName: p.PlayerName,
				Position:   int(p.Position),
				FinalScore: p.FinalScore,
				Rank:       p.Rank,
				IsWinner:   p.IsWinner,
			}
		}

		result[i] = dto.MatchSummaryDTO{
			ID:           m.ID,
			Mode:         m.Mode.String(),
			Category:     string(m.Category),
			TotalDeals:   m.TotalDeals,
			WinnerID:     m.WinnerID,
			StartedAt:    m.StartedAt,
			FinishedAt:   m.FinishedAt,
			Participants: participants,
		}
	}
	return result, nil
}
