package dto

// CardDTO represents a card in a player-friendly format.
type CardDTO struct {
	Suit     string `json:"suit"`
	Rank     int    `json:"rank"`
	RankName string `json:"rank_name"`
	Short    string `json:"short"`
}

// TrickCardDTO represents a card played in a trick.
type TrickCardDTO struct {
	Position int     `json:"position"`
	Player   string  `json:"player"`
	Card     CardDTO `json:"card"`
}

// ReussiteSequenceDTO represents an open domino sequence on the table.
type ReussiteSequenceDTO struct {
	Suit     string `json:"suit"`
	IsOpen   bool   `json:"is_open"`
	LowRank  int    `json:"low_rank"`
	HighRank int    `json:"high_rank"`
}

// ReussiteBoardDTO represents the entire table state in Réussite.
type ReussiteBoardDTO struct {
	IsOpened  bool                  `json:"is_opened"`
	BaseRank  int                   `json:"base_rank"`
	Suits     []ReussiteSequenceDTO `json:"suits"`
	Finishers []int                 `json:"finishers"`
}

// PlayerRankDTO represents player ranking in a match.
type PlayerRankDTO struct {
	Rank       int    `json:"rank"`
	Position   int    `json:"position"`
	PlayerName string `json:"player_name"`
	Score      int    `json:"score"`
	IsWinner   bool   `json:"is_winner"`
}

// BotEventDTO describes an action taken by an AI bot during automation.
type BotEventDTO struct {
	Position   int      `json:"position"`
	PlayerName string   `json:"player_name"`
	Action     string   `json:"action"` // "contract_selected", "card_played", "pass"
	Contract   string   `json:"contract,omitempty"`
	Card       *CardDTO `json:"card,omitempty"`
	Commentary string   `json:"commentary,omitempty"`
}

// CreateMatchRequest is the payload to start a new match.
type CreateMatchRequest struct {
	Mode           string          `json:"mode"`                     // "standard_24" or "quick_6"
	Category       string          `json:"category"`                 // "offline_baby", "offline_player", "offline_expert", "online"
	PlayerID       string          `json:"player_id,omitempty"`      // optional player identifier
	PlayerName     string          `json:"player_name"`              // defaults to "Player"
	PlayerPosition int             `json:"player_position"`          // defaults to 0 (North)
	BotDifficulty  string          `json:"bot_difficulty"`           // "baby", "player", "expert"
	OnlinePlayers  []RoomPlayerDTO `json:"online_players,omitempty"` // when len==4, creates a 4-human online match
}

// SelectContractRequest allows the human announcer to choose a contract.
type SelectContractRequest struct {
	Contract string `json:"contract"`            // e.g. "roi_de_coeur", "les_plis", etc. or numeric 1-6
	PlayerID string `json:"player_id,omitempty"` // required in 4-human online matches
}

// PlayActionRequest allows the human player to play a card or pass.
type PlayActionRequest struct {
	Action   string   `json:"action"` // "play" or "pass"
	Card     *CardDTO `json:"card,omitempty"`
	PlayerID string   `json:"player_id,omitempty"` // required in 4-human online matches
}

// MatchStateResponse returns full observable state of a match.
type MatchStateResponse struct {
	MatchID            string            `json:"match_id"`
	Mode               string            `json:"mode"`
	Category           string            `json:"category"`
	Status             string            `json:"status"` // "waiting_contract", "playing_deal", "deal_finished", "match_finished"
	TotalDeals         int               `json:"total_deals"`
	CurrentDeal        int               `json:"current_deal"`
	CurrentSeries      int               `json:"current_series"`
	Shuffler           int               `json:"shuffler"`
	Announcer          int               `json:"announcer"`
	HumanPosition      int               `json:"human_position"`
	PlayerNames        map[string]string `json:"player_names,omitempty"`
	ActiveContract     *ContractRuleDTO  `json:"active_contract,omitempty"`
	UnplayedContracts  []string          `json:"unplayed_contracts"`
	CurrentTurn        int               `json:"current_turn"`
	IsHumanTurn        bool              `json:"is_human_turn"`
	MustPass           bool              `json:"must_pass"`
	HumanHand          []CardDTO         `json:"human_hand"`
	LegalPlays         []CardDTO         `json:"legal_plays"`
	OpponentCardCounts map[string]int    `json:"opponent_card_counts"`
	CurrentTrick       []TrickCardDTO    `json:"current_trick,omitempty"`
	LastTrickWinner    *int              `json:"last_trick_winner,omitempty"`
	ReussiteBoard      *ReussiteBoardDTO `json:"reussite_board,omitempty"`
	CumulativeScores   map[string]int    `json:"cumulative_scores"`
	LastDealScores     map[string]int    `json:"last_deal_scores,omitempty"`
	Rankings           []PlayerRankDTO   `json:"rankings,omitempty"`
	Winner             *PlayerRankDTO    `json:"winner,omitempty"`
}

// PlayActionResponse returns the outcome of an action including any bot moves triggered.
type PlayActionResponse struct {
	Success    bool               `json:"success"`
	Action     string             `json:"action"`
	BotEvents  []BotEventDTO      `json:"bot_events,omitempty"`
	MatchState MatchStateResponse `json:"match_state"`
}
