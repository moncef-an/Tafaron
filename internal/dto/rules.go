package dto

// ContractRuleDTO describes a Tafaron contract specification.
type ContractRuleDTO struct {
	ID                     int      `json:"id"`
	Slug                   string   `json:"slug"`
	Name                   string   `json:"name"`
	Description            string   `json:"description"`
	DealPointsFormula      string   `json:"deal_points_formula"`
	TotalDealPoints        int      `json:"total_deal_points"`
	LeadRestrictions       string   `json:"lead_restrictions,omitempty"`
	ForbiddenOpeningRanks []string `json:"forbidden_opening_ranks,omitempty"`
}

// RulesResponse delivers the complete game rule specifications for Flutter clients.
type RulesResponse struct {
	GameTitle               string            `json:"game_title"`
	PlayersCount            int               `json:"players_count"`
	DeckSize                int               `json:"deck_size"`
	CardsPerPlayer          int               `json:"cards_per_player"`
	Ranks                   []string          `json:"ranks"`
	Suits                   []string          `json:"suits"`
	TurnDirection           string            `json:"turn_direction"`
	Trumps                  string            `json:"trumps"`
	MatchProgression        string            `json:"match_progression"`
	AnnouncerRotation       string            `json:"announcer_rotation"`
	ShufflerDetermination   string            `json:"shuffler_determination"`
	Contracts               []ContractRuleDTO `json:"contracts"`
	ZeroSumInvariants       []string          `json:"zero_sum_invariants"`
}
