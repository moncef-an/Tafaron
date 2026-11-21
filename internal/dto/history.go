package dto

import "time"

// ParticipantDTO represents a player in a saved match record.
type ParticipantDTO struct {
	PlayerID   string `json:"player_id"`
	PlayerName string `json:"player_name"`
	Position   int    `json:"position"`
	FinalScore int    `json:"final_score"`
	Rank       int    `json:"rank"`
	IsWinner   bool   `json:"is_winner"`
}

// DealHistoryDTO represents one deal in a match history record.
type DealHistoryDTO struct {
	DealNumber   int    `json:"deal_number"`
	SeriesNumber int    `json:"series_number"`
	Announcer    int    `json:"announcer"`
	Contract     string `json:"contract"`
	ContractID   int    `json:"contract_id"`
	Scores       [4]int `json:"scores"`
}

// MatchSummaryDTO provides a summary view of a historical match.
type MatchSummaryDTO struct {
	ID           string           `json:"id"`
	Mode         string           `json:"mode"`
	Category     string           `json:"category"`
	TotalDeals   int              `json:"total_deals"`
	WinnerID     string           `json:"winner_id"`
	StartedAt    time.Time        `json:"started_at"`
	FinishedAt   time.Time        `json:"finished_at"`
	Participants []ParticipantDTO `json:"participants,omitempty"`
}

// MatchDetailDTO provides a complete deep view of a historical match including deals.
type MatchDetailDTO struct {
	MatchSummaryDTO
	Deals []DealHistoryDTO `json:"deals"`
}
