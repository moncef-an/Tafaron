package history

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"time"

	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/match"
	"github.com/moncef-an/Tafaron/internal/game/player"
	"github.com/moncef-an/Tafaron/internal/stats"
)

// SQLRepository implements history.Repository backed by MySQL.
type SQLRepository struct {
	db *sql.DB
}

// NewSQLRepository constructs a MySQL-backed history repository.
func NewSQLRepository(db *sql.DB) *SQLRepository {
	return &SQLRepository{db: db}
}

func (s *SQLRepository) SaveMatch(ctx context.Context, record *MatchRecord) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return fmt.Errorf("begin tx: %w", err)
	}
	defer tx.Rollback()

	// Insert into matches
	matchQuery := `
		INSERT INTO matches (id, mode, category, total_deals, winner_id, started_at, finished_at)
		VALUES (?, ?, ?, ?, ?, ?, ?)
	`
	modeStr := "standard_24"
	if record.Mode == match.ModeQuick6 {
		modeStr = "quick_6"
	}

	var winnerIDVal sql.NullString
	if record.WinnerID != "" {
		winnerIDVal = sql.NullString{String: record.WinnerID, Valid: true}
	}

	_, err = tx.ExecContext(ctx, matchQuery,
		record.ID,
		modeStr,
		string(record.Category),
		record.TotalDeals,
		winnerIDVal,
		record.StartedAt,
		record.FinishedAt,
	)
	if err != nil {
		return fmt.Errorf("insert match: %w", err)
	}

	// Insert participants
	partQuery := `
		INSERT INTO match_participants (match_id, player_id, player_name, position, final_score, rank_pos, is_winner)
		VALUES (?, ?, ?, ?, ?, ?, ?)
	`
	for _, p := range record.Participants {
		_, err = tx.ExecContext(ctx, partQuery,
			record.ID,
			p.PlayerID,
			p.PlayerName,
			int(p.Position),
			p.FinalScore,
			p.Rank,
			p.IsWinner,
		)
		if err != nil {
			return fmt.Errorf("insert participant: %w", err)
		}
	}

	// Insert deals
	dealQuery := `
		INSERT INTO match_deals (match_id, deal_number, series_number, announcer, contract_id, north_score, east_score, south_score, west_score)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
	`
	for _, d := range record.Deals {
		_, err = tx.ExecContext(ctx, dealQuery,
			record.ID,
			d.DealNumber,
			d.SeriesNumber,
			int(d.Announcer),
			int(d.Contract),
			d.Scores[0],
			d.Scores[1],
			d.Scores[2],
			d.Scores[3],
		)
		if err != nil {
			return fmt.Errorf("insert deal: %w", err)
		}
	}

	return tx.Commit()
}

func (s *SQLRepository) GetMatch(ctx context.Context, matchID string) (*MatchRecord, error) {
	matchQuery := `
		SELECT id, mode, category, total_deals, winner_id, started_at, finished_at
		FROM matches
		WHERE id = ?
	`
	var rec MatchRecord
	var modeStr, catStr string
	var winnerIDVal sql.NullString

	err := s.db.QueryRowContext(ctx, matchQuery, matchID).Scan(
		&rec.ID,
		&modeStr,
		&catStr,
		&rec.TotalDeals,
		&winnerIDVal,
		&rec.StartedAt,
		&rec.FinishedAt,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrMatchNotFound
		}
		return nil, fmt.Errorf("query match: %w", err)
	}

	if modeStr == "quick_6" {
		rec.Mode = match.ModeQuick6
	} else {
		rec.Mode = match.ModeStandard24
	}
	rec.Category = stats.GameCategory(catStr)
	if winnerIDVal.Valid {
		rec.WinnerID = winnerIDVal.String
	}

	// Fetch participants
	partQuery := `
		SELECT player_id, player_name, position, final_score, rank_pos, is_winner
		FROM match_participants
		WHERE match_id = ?
		ORDER BY rank_pos ASC
	`
	partRows, err := s.db.QueryContext(ctx, partQuery, matchID)
	if err != nil {
		return nil, fmt.Errorf("query participants: %w", err)
	}
	defer partRows.Close()

	for partRows.Next() {
		var p ParticipantRecord
		p.MatchID = matchID
		var posInt int
		if err := partRows.Scan(&p.PlayerID, &p.PlayerName, &posInt, &p.FinalScore, &p.Rank, &p.IsWinner); err != nil {
			return nil, fmt.Errorf("scan participant: %w", err)
		}
		p.Position = player.Position(posInt)
		rec.Participants = append(rec.Participants, p)
	}

	return &rec, nil
}

func (s *SQLRepository) ListMatchesByPlayer(ctx context.Context, playerID string, limit, offset int) ([]*MatchRecord, error) {
	query := `
		SELECT m.id, m.mode, m.category, m.total_deals, m.winner_id, m.started_at, m.finished_at
		FROM matches m
		INNER JOIN match_participants mp ON m.id = mp.match_id
		WHERE mp.player_id = ?
		ORDER BY m.finished_at DESC
		LIMIT ? OFFSET ?
	`
	if limit <= 0 {
		limit = 20
	}
	rows, err := s.db.QueryContext(ctx, query, playerID, limit, offset)
	if err != nil {
		return nil, fmt.Errorf("list matches: %w", err)
	}
	defer rows.Close()

	var records []*MatchRecord
	for rows.Next() {
		var rec MatchRecord
		var modeStr, catStr string
		var winnerIDVal sql.NullString
		if err := rows.Scan(
			&rec.ID,
			&modeStr,
			&catStr,
			&rec.TotalDeals,
			&winnerIDVal,
			&rec.StartedAt,
			&rec.FinishedAt,
		); err != nil {
			return nil, fmt.Errorf("scan match: %w", err)
		}
		if modeStr == "quick_6" {
			rec.Mode = match.ModeQuick6
		} else {
			rec.Mode = match.ModeStandard24
		}
		rec.Category = stats.GameCategory(catStr)
		if winnerIDVal.Valid {
			rec.WinnerID = winnerIDVal.String
		}
		records = append(records, &rec)
	}

	return records, rows.Err()
}

// Suppress unused imports
var _ = time.Now
var _ = contract.RoiDeCoeur
