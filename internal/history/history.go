package history

import (
	"context"
	"errors"
	"time"

	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/match"
	"github.com/moncef-an/Tafaron/internal/game/player"
	"github.com/moncef-an/Tafaron/internal/stats"
)

var (
	ErrMatchNotFound = errors.New("match history not found")
)

// MatchRecord represents the complete persisted summary of a finished match.
type MatchRecord struct {
	ID           string                `json:"id"`
	Mode         match.MatchMode       `json:"mode"`
	Category     stats.GameCategory    `json:"category"`
	TotalDeals   int                   `json:"total_deals"`
	WinnerID     string                `json:"winner_id"`
	StartedAt    time.Time             `json:"started_at"`
	FinishedAt   time.Time             `json:"finished_at"`
	Participants []ParticipantRecord   `json:"participants"`
	Deals        []DealHistoryRecord   `json:"deals"`
}

// ParticipantRecord stores player placement and score in a match.
type ParticipantRecord struct {
	MatchID    string          `json:"match_id"`
	PlayerID   string          `json:"player_id"`
	PlayerName string          `json:"player_name"`
	Position   player.Position `json:"position"`
	FinalScore int             `json:"final_score"`
	Rank       int             `json:"rank"`
	IsWinner   bool            `json:"is_winner"`
}

// DealHistoryRecord stores per-deal scores and announcements.
type DealHistoryRecord struct {
	MatchID      string            `json:"match_id"`
	DealNumber   int               `json:"deal_number"`
	SeriesNumber int               `json:"series_number"`
	Announcer    player.Position   `json:"announcer"`
	Contract     contract.Contract `json:"contract"`
	Scores       [4]int            `json:"scores"`
}

// Repository defines match history persistence.
type Repository interface {
	SaveMatch(ctx context.Context, record *MatchRecord) error
	GetMatch(ctx context.Context, matchID string) (*MatchRecord, error)
	ListMatchesByPlayer(ctx context.Context, playerID string, limit, offset int) ([]*MatchRecord, error)
}
