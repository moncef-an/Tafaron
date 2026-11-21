package cli

import (
	"fmt"
	"strings"

	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
)

// FormatSuit returns a clear Unicode suit symbol.
func FormatSuit(s card.Suit) string {
	switch s {
	case card.Trefle:
		return "♣"
	case card.Coeur:
		return "♥"
	case card.Carreau:
		return "♦"
	case card.Pique:
		return "♠"
	default:
		return "?"
	}
}

// FormatRank returns the standard French deck rank abbreviation.
func FormatRank(r card.Rank) string {
	switch r {
	case card.Sept:
		return "7"
	case card.Huit:
		return "8"
	case card.Neuf:
		return "9"
	case card.Dix:
		return "10"
	case card.Valet:
		return "V"
	case card.Dame:
		return "D"
	case card.Roi:
		return "R"
	case card.As:
		return "A"
	default:
		return "?"
	}
}

// FormatCard formats a card as a readable token, e.g. [10♥] or [R♠].
func FormatCard(c card.Card) string {
	return fmt.Sprintf("[%s%s]", FormatRank(c.Rank), FormatSuit(c.Suit))
}

// FormatHand formats a slice of cards for display.
func FormatHand(hand []card.Card) string {
	if len(hand) == 0 {
		return "(empty)"
	}
	parts := make([]string, len(hand))
	for i, c := range hand {
		parts[i] = FormatCard(c)
	}
	return strings.Join(parts, " ")
}

// ExplainContract returns real-time learning rules and scoring details for any contract.
func ExplainContract(c contract.Contract) string {
	switch c {
	case contract.RoiDeCoeur:
		return `Roi de Cœur (King of Hearts)
Objective: Avoid taking the King of Hearts (R♥).
Scoring: The player who takes the trick containing R♥ receives -40 pts. Others: 0 pts. Total: -40 pts.
Rules: Leading Hearts is FORBIDDEN unless your hand contains only Hearts.`

	case contract.LesPlis:
		return `Les Plis (Tricks)
Objective: Avoid winning tricks.
Scoring: Each trick won inflicts -5 pts (8 tricks × -5 = -40 pts total).
Rules: Must follow led suit if able. Highest card of led suit wins.`

	case contract.LesDames:
		return `Les Dames (Queens)
Objective: Avoid taking Queens (D♠, D♥, D♦, D♣).
Scoring: Each Queen won inflicts -10 pts (4 Queens × -10 = -40 pts total).
Rules: Slough Queens onto opponents when you are void in the led suit!`

	case contract.LesCoeurs:
		return `Les Cœurs (Hearts)
Objective: Avoid taking any Heart cards.
Scoring: Each Heart won inflicts -5 pts (8 Hearts × -5 = -40 pts total).
Rules: Leading Hearts is FORBIDDEN unless your hand contains only Hearts.`

	case contract.Salade:
		return `Salade (The Salad / Compote)
Objective: Avoid ALL penalty elements simultaneously.
Scoring: Cumulative sum of all 4 negative contracts (-160 pts total):
  • Tricks: -5 pts each (8 tricks = -40 pts)
  • Queens: -10 pts each (4 Queens = -40 pts)
  • Hearts: -5 pts each (8 Hearts = -40 pts)
  • King of Hearts: -40 pts (-45 pts total including Heart penalty)
Rules: Leading Hearts is FORBIDDEN unless your hand contains only Hearts.`

	case contract.Reussite:
		return `Réussite (Domino / Fan Tan)
Objective: Shed all cards in your hand as quickly as possible.
Scoring: 1st out: +200 pts | 2nd out: +120 pts | 3rd & 4th: 0 pts. Total: +320 pts.
Rules:
  • Opening: Announcer sets Base Rank (As and Sept are strictly forbidden).
  • Play: Play matching Base Rank to open a new suit, or extend open suits (+1 up / -1 down).
  • Ace Replay Rule: Playing an Ace awards an immediate consecutive turn!
  • Mandatory Play: If you hold any legal card, passing is strictly forbidden.`

	default:
		return "Unknown contract."
	}
}
