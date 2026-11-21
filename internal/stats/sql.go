package stats

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
)

// SQLRepository implements stats.Repository backed by MySQL.
type SQLRepository struct {
	db *sql.DB
}

// NewSQLRepository constructs a MySQL-backed stats repository.
func NewSQLRepository(db *sql.DB) *SQLRepository {
	return &SQLRepository{db: db}
}

func (s *SQLRepository) GetStats(ctx context.Context, playerID string, category GameCategory) (*PlayerStats, error) {
	query := `
		SELECT player_id, category, matches_played, matches_won, deals_played, total_points, best_score, updated_at
		FROM player_statistics
		WHERE player_id = ? AND category = ?
	`
	var st PlayerStats
	var catStr string
	err := s.db.QueryRowContext(ctx, query, playerID, string(category)).Scan(
		&st.PlayerID,
		&catStr,
		&st.MatchesPlayed,
		&st.MatchesWon,
		&st.DealsPlayed,
		&st.TotalPoints,
		&st.BestScore,
		&st.UpdatedAt,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrStatsNotFound
		}
		return nil, fmt.Errorf("query player statistics: %w", err)
	}

	st.Category = GameCategory(catStr)
	return &st, nil
}

func (s *SQLRepository) GetAllStats(ctx context.Context, playerID string) ([]*PlayerStats, error) {
	query := `
		SELECT player_id, category, matches_played, matches_won, deals_played, total_points, best_score, updated_at
		FROM player_statistics
		WHERE player_id = ?
		ORDER BY category ASC
	`
	rows, err := s.db.QueryContext(ctx, query, playerID)
	if err != nil {
		return nil, fmt.Errorf("query all statistics: %w", err)
	}
	defer rows.Close()

	var statsList []*PlayerStats
	for rows.Next() {
		var st PlayerStats
		var catStr string
		if err := rows.Scan(
			&st.PlayerID,
			&catStr,
			&st.MatchesPlayed,
			&st.MatchesWon,
			&st.DealsPlayed,
			&st.TotalPoints,
			&st.BestScore,
			&st.UpdatedAt,
		); err != nil {
			return nil, fmt.Errorf("scan statistics row: %w", err)
		}
		st.Category = GameCategory(catStr)
		statsList = append(statsList, &st)
	}

	return statsList, rows.Err()
}

func (s *SQLRepository) RecordMatchOutcome(ctx context.Context, playerID string, category GameCategory, isWinner bool, matchScore int, dealsPlayed int) error {
	winIncrement := 0
	if isWinner {
		winIncrement = 1
	}

	query := `
		INSERT INTO player_statistics (
			player_id, category, matches_played, matches_won, deals_played, total_points, best_score, updated_at
		) VALUES (
			?, ?, 1, ?, ?, ?, ?, NOW()
		) ON DUPLICATE KEY UPDATE
			matches_played = matches_played + 1,
			matches_won = matches_won + VALUES(matches_won),
			deals_played = deals_played + VALUES(deals_played),
			total_points = total_points + VALUES(total_points),
			best_score = GREATEST(best_score, VALUES(best_score)),
			updated_at = NOW()
	`

	_, err := s.db.ExecContext(ctx, query, playerID, string(category), winIncrement, dealsPlayed, matchScore, matchScore)
	if err != nil {
		return fmt.Errorf("upsert player statistics: %w", err)
	}

	return nil
}
