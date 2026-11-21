package dto

import "time"

// PlayerStatsDTO conveys structured player performance metrics.
type PlayerStatsDTO struct {
	PlayerID          string    `json:"player_id"`
	Category          string    `json:"category"`
	CategoryLabel     string    `json:"category_label"`
	MatchesPlayed     int       `json:"matches_played"`
	MatchesWon        int       `json:"matches_won"`
	WinRate           float64   `json:"win_rate"`
	DealsPlayed       int       `json:"deals_played"`
	TotalPoints       int       `json:"total_points"`
	BestScore         int       `json:"best_score"`
	AvgPointsPerDeal  float64   `json:"avg_points_per_deal"`
	AvgPointsPerMatch float64   `json:"avg_points_per_match"`
	UpdatedAt         time.Time `json:"updated_at"`
}
