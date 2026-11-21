package history

import (
	"context"
	"database/sql"
	"errors"
	"fmt"

	"github.com/moncef-an/Tafaron/internal/db"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/match"
	"github.com/moncef-an/Tafaron/internal/game/player"
	"github.com/moncef-an/Tafaron/internal/stats"
)

// SQLCRepository implements history.Repository backed by sqlc-generated queries.
type SQLCRepository struct {
	db *sql.DB
	q  *db.Queries
}

// NewSQLCRepository constructs a match history repository using sqlc.
func NewSQLCRepository(database *sql.DB) *SQLCRepository {
	return &SQLCRepository{
		db: database,
		q:  db.New(database),
	}
}

func (s *SQLCRepository) SaveMatch(ctx context.Context, record *MatchRecord) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return fmt.Errorf("begin tx: %w", err)
	}
	defer tx.Rollback()

	qtx := s.q.WithTx(tx)

	modeStr := "standard_24"
	if record.Mode == match.ModeQuick6 {
		modeStr = "quick_6"
	}

	winnerIDVal := sql.NullString{}
	if record.WinnerID != "" {
		winnerIDVal = sql.NullString{String: record.WinnerID, Valid: true}
	}

	finishedAtVal := sql.NullTime{}
	if !record.FinishedAt.IsZero() {
		finishedAtVal = sql.NullTime{Time: record.FinishedAt, Valid: true}
	}

	err = qtx.CreateMatch(ctx, db.CreateMatchParams{
		ID:         record.ID,
		Mode:       modeStr,
		Category:   string(record.Category),
		TotalDeals: int32(record.TotalDeals),
		WinnerID:   winnerIDVal,
		StartedAt:  record.StartedAt,
		FinishedAt: finishedAtVal,
	})
	if err != nil {
		return fmt.Errorf("create match: %w", err)
	}

	for _, p := range record.Participants {
		err = qtx.CreateMatchParticipant(ctx, db.CreateMatchParticipantParams{
			MatchID:    record.ID,
			PlayerID:   p.PlayerID,
			PlayerName: p.PlayerName,
			Position:   int8(p.Position),
			FinalScore: int32(p.FinalScore),
			RankPos:    int8(p.Rank),
			IsWinner:   p.IsWinner,
		})
		if err != nil {
			return fmt.Errorf("create participant: %w", err)
		}
	}

	for _, d := range record.Deals {
		err = qtx.CreateMatchDeal(ctx, db.CreateMatchDealParams{
			MatchID:      record.ID,
			DealNumber:   int32(d.DealNumber),
			SeriesNumber: int32(d.SeriesNumber),
			Announcer:    int8(d.Announcer),
			ContractID:   int32(d.Contract),
			NorthScore:   int32(d.Scores[0]),
			EastScore:    int32(d.Scores[1]),
			SouthScore:   int32(d.Scores[2]),
			WestScore:    int32(d.Scores[3]),
		})
		if err != nil {
			return fmt.Errorf("create match deal: %w", err)
		}
	}

	return tx.Commit()
}

func (s *SQLCRepository) GetMatch(ctx context.Context, matchID string) (*MatchRecord, error) {
	m, err := s.q.GetMatchByID(ctx, matchID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrMatchNotFound
		}
		return nil, fmt.Errorf("get match by id: %w", err)
	}

	rec := &MatchRecord{
		ID:         m.ID,
		Category:   stats.GameCategory(m.Category),
		TotalDeals: int(m.TotalDeals),
		StartedAt:  m.StartedAt,
	}
	if m.Mode == "quick_6" {
		rec.Mode = match.ModeQuick6
	} else {
		rec.Mode = match.ModeStandard24
	}
	if m.WinnerID.Valid {
		rec.WinnerID = m.WinnerID.String
	}
	if m.FinishedAt.Valid {
		rec.FinishedAt = m.FinishedAt.Time
	}

	participants, err := s.q.GetMatchParticipants(ctx, matchID)
	if err != nil {
		return nil, fmt.Errorf("get match participants: %w", err)
	}
	rec.Participants = make([]ParticipantRecord, len(participants))
	for i, p := range participants {
		rec.Participants[i] = ParticipantRecord{
			MatchID:    p.MatchID,
			PlayerID:   p.PlayerID,
			PlayerName: p.PlayerName,
			Position:   player.Position(p.Position),
			FinalScore: int(p.FinalScore),
			Rank:       int(p.RankPos),
			IsWinner:   p.IsWinner,
		}
	}

	deals, err := s.q.GetMatchDeals(ctx, matchID)
	if err != nil {
		return nil, fmt.Errorf("get match deals: %w", err)
	}
	rec.Deals = make([]DealHistoryRecord, len(deals))
	for i, d := range deals {
		rec.Deals[i] = DealHistoryRecord{
			MatchID:      d.MatchID,
			DealNumber:   int(d.DealNumber),
			SeriesNumber: int(d.SeriesNumber),
			Announcer:    player.Position(d.Announcer),
			Contract:     contract.Contract(d.ContractID),
			Scores:       [4]int{int(d.NorthScore), int(d.EastScore), int(d.SouthScore), int(d.WestScore)},
		}
	}

	return rec, nil
}

func (s *SQLCRepository) ListMatchesByPlayer(ctx context.Context, playerID string, limit, offset int) ([]*MatchRecord, error) {
	if limit <= 0 {
		limit = 20
	}
	matches, err := s.q.ListMatchesByPlayer(ctx, db.ListMatchesByPlayerParams{
		PlayerID: playerID,
		Limit:    int32(limit),
		Offset:   int32(offset),
	})
	if err != nil {
		return nil, fmt.Errorf("list matches by player: %w", err)
	}

	records := make([]*MatchRecord, len(matches))
	for i, m := range matches {
		rec := &MatchRecord{
			ID:         m.ID,
			Category:   stats.GameCategory(m.Category),
			TotalDeals: int(m.TotalDeals),
			StartedAt:  m.StartedAt,
		}
		if m.Mode == "quick_6" {
			rec.Mode = match.ModeQuick6
		} else {
			rec.Mode = match.ModeStandard24
		}
		if m.WinnerID.Valid {
			rec.WinnerID = m.WinnerID.String
		}
		if m.FinishedAt.Valid {
			rec.FinishedAt = m.FinishedAt.Time
		}
		records[i] = rec
	}
	return records, nil
}
