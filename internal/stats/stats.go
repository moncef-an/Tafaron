package stats

import (
	"context"
	"errors"
	"fmt"
	"time"
)

var (
	ErrStatsNotFound = errors.New("player statistics not found")
)

// GameCategory categorizes player statistics between offline bot tiers and online play.
type GameCategory string

const (
	CategoryOfflineBaby   GameCategory = "offline_baby"
	CategoryOfflinePlayer GameCategory = "offline_player"
	CategoryOfflineExpert GameCategory = "offline_expert"
	CategoryOnline        GameCategory = "online"
)

func (c GameCategory) String() string {
	switch c {
	case CategoryOfflineBaby:
		return "Offline (Easy / Baby)"
	case CategoryOfflinePlayer:
		return "Offline (Medium / Player)"
	case CategoryOfflineExpert:
		return "Offline (Hard / Expert)"
	case CategoryOnline:
		return "Online Multiplayer"
	default:
		return fmt.Sprintf("UnknownCategory (%s)", string(c))
	}
}

func (c GameCategory) IsValid() bool {
	switch c {
	case CategoryOfflineBaby, CategoryOfflinePlayer, CategoryOfflineExpert, CategoryOnline:
		return true
	default:
		return false
	}
}

// PlayerStats captures rich player performance metrics for a specific category.
type PlayerStats struct {
	PlayerID      string       `json:"player_id"`
	Category      GameCategory `json:"category"`
	MatchesPlayed int          `json:"matches_played"`
	MatchesWon    int          `json:"matches_won"`
	DealsPlayed   int          `json:"deals_played"`
	TotalPoints   int          `json:"total_points"`
	BestScore     int          `json:"best_score"`
	UpdatedAt     time.Time    `json:"updated_at"`
}

// WinRate calculates the percentage of matches won (0.0 to 100.0).
func (s *PlayerStats) WinRate() float64 {
	if s.MatchesPlayed <= 0 {
		return 0.0
	}
	return (float64(s.MatchesWon) / float64(s.MatchesPlayed)) * 100.0
}

// AvgPointsPerDeal calculates the average points scored per deal.
func (s *PlayerStats) AvgPointsPerDeal() float64 {
	if s.DealsPlayed <= 0 {
		return 0.0
	}
	return float64(s.TotalPoints) / float64(s.DealsPlayed)
}

// AvgPointsPerMatch calculates the average points scored per completed match.
func (s *PlayerStats) AvgPointsPerMatch() float64 {
	if s.MatchesPlayed <= 0 {
		return 0.0
	}
	return float64(s.TotalPoints) / float64(s.MatchesPlayed)
}

// Repository defines the contract for reading and recording player statistics.
type Repository interface {
	GetStats(ctx context.Context, playerID string, category GameCategory) (*PlayerStats, error)
	GetAllStats(ctx context.Context, playerID string) ([]*PlayerStats, error)
	RecordMatchOutcome(ctx context.Context, playerID string, category GameCategory, isWinner bool, matchScore int, dealsPlayed int) error
}
