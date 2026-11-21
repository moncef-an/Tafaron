package stats

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"time"

	"github.com/moncef-an/Tafaron/internal/db"
)

// SQLCRepository implements stats.Repository backed by sqlc-generated queries.
type SQLCRepository struct {
	q *db.Queries
}

// NewSQLCRepository constructs a stats repository using sqlc queries.
func NewSQLCRepository(dbtx db.DBTX) *SQLCRepository {
	return &SQLCRepository{q: db.New(dbtx)}
}

func (s *SQLCRepository) GetStats(ctx context.Context, playerID string, category GameCategory) (*PlayerStats, error) {
	row, err := s.q.GetPlayerStats(ctx, db.GetPlayerStatsParams{
		PlayerID: playerID,
		Category: string(category),
	})
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrStatsNotFound
		}
		return nil, fmt.Errorf("get player stats: %w", err)
	}

	return &PlayerStats{
		PlayerID:      row.PlayerID,
		Category:      GameCategory(row.Category),
		MatchesPlayed: int(row.MatchesPlayed),
		MatchesWon:    int(row.MatchesWon),
		DealsPlayed:   int(row.DealsPlayed),
		TotalPoints:   int(row.TotalPoints),
		BestScore:     int(row.BestScore),
		UpdatedAt:     row.UpdatedAt,
	}, nil
}

func (s *SQLCRepository) GetAllStats(ctx context.Context, playerID string) ([]*PlayerStats, error) {
	rows, err := s.q.GetAllPlayerStats(ctx, playerID)
	if err != nil {
		return nil, fmt.Errorf("get all player stats: %w", err)
	}

	result := make([]*PlayerStats, len(rows))
	for i, row := range rows {
		result[i] = &PlayerStats{
			PlayerID:      row.PlayerID,
			Category:      GameCategory(row.Category),
			MatchesPlayed: int(row.MatchesPlayed),
			MatchesWon:    int(row.MatchesWon),
			DealsPlayed:   int(row.DealsPlayed),
			TotalPoints:   int(row.TotalPoints),
			BestScore:     int(row.BestScore),
			UpdatedAt:     row.UpdatedAt,
		}
	}
	return result, nil
}

func (s *SQLCRepository) RecordMatchOutcome(ctx context.Context, playerID string, category GameCategory, isWinner bool, matchScore int, dealsPlayed int) error {
	winIncrement := int32(0)
	if isWinner {
		winIncrement = 1
	}

	err := s.q.UpsertPlayerStats(ctx, db.UpsertPlayerStatsParams{
		PlayerID:    playerID,
		Category:    string(category),
		MatchesWon:  winIncrement,
		DealsPlayed: int32(dealsPlayed),
		TotalPoints: int32(matchScore),
		BestScore:   int32(matchScore),
		UpdatedAt:   time.Now(),
	})
	if err != nil {
		return fmt.Errorf("upsert player stats: %w", err)
	}
	return nil
}
