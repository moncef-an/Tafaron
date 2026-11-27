package service

import (
	"github.com/moncef-an/Tafaron/internal/dto"
	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
)

// RulesService provides the authoritative Tafaron rules specification for clients.
type RulesService struct{}

// NewRulesService constructs a new RulesService.
func NewRulesService() *RulesService {
	return &RulesService{}
}

// GetRules returns the complete, structured game rules and contract definitions.
func (s *RulesService) GetRules() *dto.RulesResponse {
	return &dto.RulesResponse{
		GameTitle:             "Tafaron",
		PlayersCount:          4,
		DeckSize:              32,
		CardsPerPlayer:        8,
		Ranks:                 []string{"Sept (1)", "Huit (2)", "Neuf (3)", "Dix (4)", "Valet (5)", "Dame (6)", "Roi (7)", "As (8)"},
		Suits:                 []string{"Trèfle (♣)", "Cœur (♥)", "Carreau (♦)", "Pique (♠)"},
		TurnDirection:         "Counter-clockwise: North (0) -> East (1) -> South (2) -> West (3)",
		Trumps:                "None (Aucun)",
		MatchProgression:      "4 announcer series × 6 consecutive contracts per announcer = 24 deals total",
		AnnouncerRotation:     "1st announcer -> 2nd announcer -> 3rd announcer -> shuffler (last announcer)",
		ShufflerDetermination: "At match start, player dealt King of Hearts (Roi de cœur) is the shuffler",
		ZeroSumInvariants: []string{
			"Deal Score: RoiDeCoeur = -40, LesPlis = -40, LesDames = -40, LesCoeurs = -40, Salade = -160, Reussite = +320",
			"Series Zero-Sum: Sum of all points scored across 4 players in each 6-deal series is strictly 0",
			"Match Zero-Sum: Sum of all 4 players' final cumulative scores across all 24 deals is strictly 0",
		},
		Contracts: []dto.ContractRuleDTO{
			{
				ID:                int(contract.RoiDeCoeur),
				Slug:              "roi_de_coeur",
				Name:              "Roi de cœur",
				Description:       "Avoid taking the King of Hearts (R♥). Taking R♥ penalizes -40 points and ends the deal immediately.",
				DealPointsFormula: "-40 for taking trick containing R♥, 0 for others",
				TotalDealPoints:   -40,
				LeadRestrictions:  "Cannot lead a Heart until Hearts are broken or hand contains strictly Hearts",
			},
			{
				ID:                int(contract.LesPlis),
				Slug:              "les_plis",
				Name:              "Les plis",
				Description:       "Avoid taking tricks. Each trick taken penalizes -5 points.",
				DealPointsFormula: "-5 per trick taken (8 tricks × -5)",
				TotalDealPoints:   -40,
				LeadRestrictions:  "None (may open any suit)",
			},
			{
				ID:                int(contract.LesDames),
				Slug:              "les_dames",
				Name:              "Les dames",
				Description:       "Avoid taking Queens. Each Queen taken penalizes -10 points.",
				DealPointsFormula: "-10 per Queen taken (4 Queens × -10)",
				TotalDealPoints:   -40,
				LeadRestrictions:  "None (may open any suit)",
			},
			{
				ID:                int(contract.LesCoeurs),
				Slug:              "les_coeurs",
				Name:              "Les cœurs",
				Description:       "Avoid taking Hearts. Each Heart taken penalizes -5 points.",
				DealPointsFormula: "-5 per Heart taken (8 Hearts × -5)",
				TotalDealPoints:   -40,
				LeadRestrictions:  "Cannot lead a Heart until Hearts are broken or hand contains strictly Hearts",
			},
			{
				ID:                    int(contract.Reussite),
				Slug:                  "reussite",
				Name:                  "Réussite (Domino)",
				Description:           "Domino shedding layout. First to empty hand scores +200, second scores +120. Playing an Ace awards an immediate consecutive turn. Ends as soon as 2 players finish.",
				DealPointsFormula:     "+200 for 1st finisher, +120 for 2nd finisher, 0 for 3rd and 4th",
				TotalDealPoints:       320,
				ForbiddenOpeningRanks: []string{"Sept (1)", "As (8)"},
			},
			{
				ID:                int(contract.Salade),
				Slug:              "salade",
				Name:              "Salade",
				Description:       "Cumulative penalty of all 4 negative contracts: Tricks (-5), Queens (-10), Hearts (-5), and King of Hearts (-40). R♥ penalty is -45 points total.",
				DealPointsFormula: "Sum of Tricks (-40) + Queens (-40) + Hearts (-40) + King of Hearts (-40) = -160",
				TotalDealPoints:   -160,
				LeadRestrictions:  "Cannot lead a Heart unless hand contains strictly Hearts",
			},
		},
	}
}

// ContractToDTO converts a domain contract to a ContractRuleDTO.
func ContractToDTO(c contract.Contract) *dto.ContractRuleDTO {
	switch c {
	case contract.RoiDeCoeur:
		return &dto.ContractRuleDTO{
			ID:                int(c),
			Slug:              "roi_de_coeur",
			Name:              "Roi de cœur",
			Description:       "Avoid taking the King of Hearts (R♥). Deal ends immediately when R♥ is taken.",
			DealPointsFormula: "-40 for trick containing R♥",
			TotalDealPoints:   -40,
			LeadRestrictions:  "Heart lead forbidden until Hearts are broken or holding only Hearts",
		}
	case contract.LesPlis:
		return &dto.ContractRuleDTO{
			ID:                int(c),
			Slug:              "les_plis",
			Name:              "Les plis",
			Description:       "Avoid taking tricks.",
			DealPointsFormula: "-5 per trick",
			TotalDealPoints:   -40,
		}
	case contract.LesDames:
		return &dto.ContractRuleDTO{
			ID:                int(c),
			Slug:              "les_dames",
			Name:              "Les dames",
			Description:       "Avoid taking Queens.",
			DealPointsFormula: "-10 per Queen",
			TotalDealPoints:   -40,
		}
	case contract.LesCoeurs:
		return &dto.ContractRuleDTO{
			ID:                int(c),
			Slug:              "les_coeurs",
			Name:              "Les cœurs",
			Description:       "Avoid taking Hearts.",
			DealPointsFormula: "-5 per Heart",
			TotalDealPoints:   -40,
			LeadRestrictions:  "Heart lead forbidden until Hearts are broken or holding only Hearts",
		}
	case contract.Reussite:
		return &dto.ContractRuleDTO{
			ID:                    int(c),
			Slug:                  "reussite",
			Name:                  "Réussite",
			Description:           "Domino shedding layout. 1st: +200, 2nd: +120.",
			DealPointsFormula:     "+200 1st, +120 2nd",
			TotalDealPoints:       320,
			ForbiddenOpeningRanks: []string{"Sept (1)", "As (8)"},
		}
	case contract.Salade:
		return &dto.ContractRuleDTO{
			ID:                int(c),
			Slug:              "salade",
			Name:              "Salade",
			Description:       "All 4 negative contracts combined.",
			DealPointsFormula: "-160 deal total",
			TotalDealPoints:   -160,
			LeadRestrictions:  "Heart lead forbidden unless holding only Hearts",
		}
	default:
		return nil
	}
}

// CardToDTO converts a domain card.Card to a dto.CardDTO.
func CardToDTO(c card.Card) dto.CardDTO {
	return dto.CardDTO{
		Suit:     c.Suit.String(),
		Rank:     int(c.Rank),
		RankName: c.Rank.String(),
		Short:    c.ShortString(),
	}
}
