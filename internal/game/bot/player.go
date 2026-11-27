package bot

import (
	"math/rand"
	"sync"

	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/deck"
	"github.com/moncef-an/Tafaron/internal/game/game"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

// PlayerBot implements Tier 2 (Intermediate / Heuristic Greedy).
// Uses rule-based heuristics to play solid, greedy defense for every contract.
type PlayerBot struct {
	mu  sync.Mutex
	rng *rand.Rand
}

func newPlayerBot(cfg botConfig) *PlayerBot {
	seed := cfg.seed
	if seed == 0 {
		seed = cryptoSeed()
	}
	return &PlayerBot{
		rng: rand.New(rand.NewSource(seed)),
	}
}

func (p *PlayerBot) Difficulty() Difficulty {
	return DifficultyPlayer
}

func (p *PlayerBot) Reset() {}

// SelectContract selects a contract based on greedy heuristic hand evaluation.
func (p *PlayerBot) SelectContract(remaining []contract.Contract, hand deck.Hand) (contract.Contract, error) {
	remaining = filterValidContracts(remaining)
	if len(remaining) == 0 {
		return 0, ErrNoRemainingContracts
	}
	if len(remaining) == 1 {
		return remaining[0], nil
	}

	bestContract := remaining[0]
	bestScore := -10000

	suitLengths := make(map[card.Suit]int, 4)
	longestSuitLen := 0
	sequencePairs := 0
	hasKingOfHearts := false
	heartCount := 0
	highHeartCount := 0
	queenCount := 0
	lowCardCount := 0
	highCardCount := 0

	for _, c := range hand {
		suitLengths[c.Suit]++
		if suitLengths[c.Suit] > longestSuitLen {
			longestSuitLen = suitLengths[c.Suit]
		}
		if c.Suit == card.Coeur {
			heartCount++
			if c.Rank == card.Roi {
				hasKingOfHearts = true
			}
			if c.Rank >= card.Valet {
				highHeartCount++
			}
		}
		if c.Rank == card.Dame {
			queenCount++
		}
		if c.Rank <= card.Neuf {
			lowCardCount++
		}
		if c.Rank >= card.Roi {
			highCardCount++
		}
	}

	// Count adjacent sequence pairs in hand
	for i := 0; i < len(hand); i++ {
		for j := i + 1; j < len(hand); j++ {
			if hand[i].Suit == hand[j].Suit && abs(int(hand[i].Rank)-int(hand[j].Rank)) == 1 {
				sequencePairs++
			}
		}
	}

	for _, c := range remaining {
		score := 0
		switch c {
		case contract.Reussite:
			// Favors Réussite if holding cards in sequence or long suits
			score = 60 + (longestSuitLen * 15) + (sequencePairs * 12)
			if lowCardCount >= 3 && highCardCount <= 2 {
				score += 15
			}
		case contract.RoiDeCoeur:
			// Strictly avoid if holding King of Hearts
			score = 50
			if hasKingOfHearts {
				score -= 200
			} else if heartCount <= 1 {
				score -= 30 // Vulnerable if forced to slough
			} else if heartCount >= 3 {
				score += 35 // Well protected
			}
		case contract.LesCoeurs:
			// Avoid if holding dangerous/high Hearts
			score = 50 - (heartCount * 12) - (highHeartCount * 18)
			if heartCount == 0 {
				score += 50
			}
		case contract.LesDames:
			// Avoid if holding Queens
			score = 50 - (queenCount * 40)
			if queenCount == 0 {
				score += 35
			}
		case contract.LesPlis:
			// Favors Les Plis if holding very low cards, avoids if high cards
			score = 40 + (lowCardCount * 14) - (highCardCount * 15)
		case contract.Salade:
			// Highly dangerous (-160 pts). Favor only if hand has overwhelmingly low cards and no Queens/R♥
			score = 20 + (lowCardCount * 12) - (highCardCount * 16) - (queenCount * 35)
			if hasKingOfHearts {
				score -= 150
			}
		}

		if score > bestScore {
			bestScore = score
			bestContract = c
		}
	}

	return bestContract, nil
}

func (p *PlayerBot) SelectCard(g *game.Game, pos player.Position) (card.Card, error) {
	return defaultSelectCard(p, g, pos)
}

func (p *PlayerBot) SelectAction(g *game.Game, pos player.Position) (BotAction, error) {
	if err := validateTurn(g, pos); err != nil {
		return BotAction{}, err
	}

	p.mu.Lock()
	defer p.mu.Unlock()

	if g.CurrentContract == contract.Reussite {
		return p.selectReussiteAction(g, pos)
	}

	legalPlays := g.GetLegalPlays(pos)
	if len(legalPlays) == 0 {
		return BotAction{}, ErrNoLegalPlays
	}
	if len(legalPlays) == 1 {
		return BotAction{Type: ActionPlayCard, Card: legalPlays[0]}, nil
	}

	cardChoice := p.evaluateTrickPlay(g, pos, legalPlays)
	return BotAction{Type: ActionPlayCard, Card: cardChoice}, nil
}

func (p *PlayerBot) evaluateTrickPlay(g *game.Game, pos player.Position, legalPlays []card.Card) card.Card {
	// If leading trick 0
	if g.CurrentTrick.CardsCount == 0 {
		return p.evaluateLeadPlay(g, pos, legalPlays)
	}

	// Following or sloughing
	leadSuit := g.CurrentTrick.LeadSuit
	isVoid := legalPlays[0].Suit != leadSuit

	if isVoid {
		return p.evaluateVoidSlough(g, pos, legalPlays)
	}

	return p.evaluateFollowingPlay(g, pos, legalPlays)
}

// evaluateLeadPlay selects the best opening card for a trick.
func (p *PlayerBot) evaluateLeadPlay(g *game.Game, pos player.Position, legalPlays []card.Card) card.Card {
	switch g.CurrentContract {
	case contract.RoiDeCoeur:
		// Lead lowest safe non-R♥ card
		kingOfHearts := card.Card{Suit: card.Coeur, Rank: card.Roi}
		safe := filterCards(legalPlays, func(c card.Card) bool { return c != kingOfHearts })
		if len(safe) > 0 {
			return minRankCard(safe)
		}
		return minRankCard(legalPlays)
	case contract.LesPlis:
		// Lead lowest card to avoid winning trick
		return minRankCard(legalPlays)
	case contract.LesDames:
		// Avoid leading Queens; lead lowest non-Queen card
		nonQueens := filterCards(legalPlays, func(c card.Card) bool { return c.Rank != card.Dame })
		if len(nonQueens) > 0 {
			return minRankCard(nonQueens)
		}
		return minRankCard(legalPlays)
	case contract.LesCoeurs, contract.Salade:
		// Lead lowest card in non-Heart suit
		nonHearts := filterCards(legalPlays, func(c card.Card) bool { return c.Suit != card.Coeur })
		if len(nonHearts) > 0 {
			// In Salade, also avoid leading Queens
			if g.CurrentContract == contract.Salade {
				safe := filterCards(nonHearts, func(c card.Card) bool { return c.Rank != card.Dame })
				if len(safe) > 0 {
					return minRankCard(safe)
				}
			}
			return minRankCard(nonHearts)
		}
		return minRankCard(legalPlays)
	default:
		return minRankCard(legalPlays)
	}
}

// evaluateFollowingPlay selects a card when following the led suit.
func (p *PlayerBot) evaluateFollowingPlay(g *game.Game, pos player.Position, legalPlays []card.Card) card.Card {
	leadSuit := g.CurrentTrick.LeadSuit
	winningCard := getWinningCardOfTrick(g.CurrentTrick, leadSuit)
	kingOfHearts := card.Card{Suit: card.Coeur, Rank: card.Roi}

	// Separate legal plays into losing cards (ducking) and winning cards
	var losing, winning []card.Card
	for _, c := range legalPlays {
		if c.Rank < winningCard.Rank {
			losing = append(losing, c)
		} else {
			winning = append(winning, c)
		}
	}

	switch g.CurrentContract {
	case contract.RoiDeCoeur:
		// Never play R♥ unless legally compelled
		filtered := filterCards(legalPlays, func(c card.Card) bool { return c != kingOfHearts })
		if len(filtered) > 0 {
			legalPlays = filtered
			losing = filterCards(losing, func(c card.Card) bool { return c != kingOfHearts })
			winning = filterCards(winning, func(c card.Card) bool { return c != kingOfHearts })
		}

		hasPenaltyInTrick := containsCardInTrick(g.CurrentTrick, kingOfHearts)
		if hasPenaltyInTrick {
			// Avoid winning at all costs!
			if len(losing) > 0 {
				return maxRankCard(losing) // Duck with highest losing card
			}
			return minRankCard(winning) // Forced to win: take with lowest winning
		}

		// Duck with lowest winning or losing card
		if len(losing) > 0 {
			return minRankCard(losing)
		}
		return minRankCard(winning)

	case contract.LesPlis:
		// "Avoids winning tricks: plays the highest card that is still lower than the current winning card; if forced to win, plays as high as possible."
		if len(losing) > 0 {
			return maxRankCard(losing) // Highest card that is still lower than current winning card
		}
		return maxRankCard(winning) // Forced to win: play as high as possible

	case contract.LesDames:
		// Never play Queens if winning the trick
		if len(losing) > 0 {
			// If trick has Queen, duck under winning card
			return maxRankCard(losing)
		}
		// Forced to win: never play Queen if we can avoid it
		nonQueens := filterCards(winning, func(c card.Card) bool { return c.Rank != card.Dame })
		if len(nonQueens) > 0 {
			return minRankCard(nonQueens)
		}
		return minRankCard(winning)

	case contract.LesCoeurs:
		// Never play Hearts if winning the trick
		if len(losing) > 0 {
			return maxRankCard(losing)
		}
		// Forced to win
		nonHearts := filterCards(winning, func(c card.Card) bool { return c.Suit != card.Coeur })
		if len(nonHearts) > 0 {
			return minRankCard(nonHearts)
		}
		return minRankCard(winning)

	case contract.Salade:
		// Combined: avoid winning, duck with highest losing
		if len(losing) > 0 {
			return maxRankCard(losing)
		}
		// Forced to win: avoid playing penalties on yourself
		safe := filterCards(winning, func(c card.Card) bool {
			return c != kingOfHearts && c.Rank != card.Dame && c.Suit != card.Coeur
		})
		if len(safe) > 0 {
			return minRankCard(safe)
		}
		return minRankCard(winning)

	default:
		if len(losing) > 0 {
			return maxRankCard(losing)
		}
		return minRankCard(winning)
	}
}

// evaluateVoidSlough selects which card to discard when unable to follow suit.
func (p *PlayerBot) evaluateVoidSlough(g *game.Game, pos player.Position, legalPlays []card.Card) card.Card {
	kingOfHearts := card.Card{Suit: card.Coeur, Rank: card.Roi}

	switch g.CurrentContract {
	case contract.RoiDeCoeur:
		// "If void: immediately sloughs highest cards (As, Roi) to empty dangerous suits."
		// Never slough R♥ unless compelled
		safe := filterCards(legalPlays, func(c card.Card) bool { return c != kingOfHearts })
		if len(safe) > 0 {
			return maxRankCard(safe)
		}
		return legalPlays[0]

	case contract.LesPlis:
		// Slough highest rank to ditch dangerous winners
		return maxRankCard(legalPlays)

	case contract.LesDames:
		// "Dumps Queens and high Hearts when void."
		queens := filterCards(legalPlays, func(c card.Card) bool { return c.Rank == card.Dame })
		if len(queens) > 0 {
			return queens[0] // Dump Queen on opponent
		}
		return maxRankCard(legalPlays)

	case contract.LesCoeurs:
		// "Dumps Queens and high Hearts when void."
		hearts := filterCards(legalPlays, func(c card.Card) bool { return c.Suit == card.Coeur })
		if len(hearts) > 0 {
			return maxRankCard(hearts) // Dump highest Heart
		}
		return maxRankCard(legalPlays)

	case contract.Salade:
		// Dumps Queens, R♥, and high Hearts when void
		queens := filterCards(legalPlays, func(c card.Card) bool { return c.Rank == card.Dame })
		if len(queens) > 0 {
			return queens[0]
		}
		if containsCard(legalPlays, kingOfHearts) {
			return kingOfHearts
		}
		hearts := filterCards(legalPlays, func(c card.Card) bool { return c.Suit == card.Coeur })
		if len(hearts) > 0 {
			return maxRankCard(hearts)
		}
		return maxRankCard(legalPlays)

	default:
		return maxRankCard(legalPlays)
	}
}

// selectReussiteAction implements Tier 2 Réussite logic:
// Prioritizes longest suits, holds cards that only help opponents.
func (p *PlayerBot) selectReussiteAction(g *game.Game, pos player.Position) (BotAction, error) {
	hand := g.Players[pos].Hand

	// Suit lengths in hand
	suitCounts := make(map[card.Suit]int, 4)
	for _, c := range hand {
		suitCounts[c.Suit]++
	}

	if !g.ReussiteBoard.IsOpened {
		// Announcer opening move: prioritize card from longest suit
		legalPlays := g.GetLegalPlays(pos)
		if len(legalPlays) == 0 {
			return BotAction{}, ErrNoLegalPlays
		}

		bestCard := legalPlays[0]
		bestScore := -100
		for _, c := range legalPlays {
			score := suitCounts[c.Suit] * 10
			// Prefer middle ranks (Dix, Valet) over extremes
			distFromMid := abs(int(c.Rank) - int(card.Valet))
			score -= distFromMid * 2
			if score > bestScore {
				bestScore = score
				bestCard = c
			}
		}

		return BotAction{
			Type: ActionPlayReussiteOpening,
			Card: bestCard,
		}, nil
	}

	legalPlays := g.GetLegalPlays(pos)
	if len(legalPlays) == 0 {
		return BotAction{Type: ActionPassReussite}, nil
	}
	if len(legalPlays) == 1 {
		return BotAction{Type: ActionPlayReussiteCard, Card: legalPlays[0]}, nil
	}

	// Score each candidate card:
	// 1. Longest suit priority: suitCounts[c.Suit] * 10
	// 2. Unblocks own cards: +8 per adjacent rank held in same suit
	// 3. Holds cards that only help opponents: -15 if singleton in hand
	bestCard := legalPlays[0]
	bestScore := -1000

	for _, c := range legalPlays {
		score := suitCounts[c.Suit] * 10

		hasUp := handContainsRank(hand, c.Suit, c.Rank+1)
		hasDown := handContainsRank(hand, c.Suit, c.Rank-1)
		if hasUp {
			score += 8
		}
		if hasDown {
			score += 8
		}

		// Singleton play check: does bot hold any other cards in this suit?
		if suitCounts[c.Suit] == 1 {
			score -= 15 // Helps opponents without helping own hand
		}

		if score > bestScore {
			bestScore = score
			bestCard = c
		}
	}

	return BotAction{
		Type: ActionPlayReussiteCard,
		Card: bestCard,
	}, nil
}

// Helpers

func getWinningCardOfTrick(trick game.Trick, leadSuit card.Suit) card.Card {
	count := trick.CardsCount
	if count <= 0 {
		return card.Card{}
	}
	if count > len(trick.Cards) {
		count = len(trick.Cards)
	}
	winner := trick.Cards[0].Card
	for i := 1; i < count; i++ {
		c := trick.Cards[i].Card
		if c.Suit == leadSuit && c.Rank > winner.Rank {
			winner = c
		}
	}
	return winner
}

func containsCardInTrick(trick game.Trick, target card.Card) bool {
	for i := 0; i < trick.CardsCount; i++ {
		if trick.Cards[i].Card == target {
			return true
		}
	}
	return false
}

func containsCard(cards []card.Card, target card.Card) bool {
	for _, c := range cards {
		if c == target {
			return true
		}
	}
	return false
}

func filterCards(cards []card.Card, predicate func(card.Card) bool) []card.Card {
	var result []card.Card
	for _, c := range cards {
		if predicate(c) {
			result = append(result, c)
		}
	}
	return result
}

func minRankCard(cards []card.Card) card.Card {
	if len(cards) == 0 {
		return card.Card{}
	}
	best := cards[0]
	for _, c := range cards[1:] {
		if c.Rank < best.Rank {
			best = c
		}
	}
	return best
}

func maxRankCard(cards []card.Card) card.Card {
	if len(cards) == 0 {
		return card.Card{}
	}
	best := cards[0]
	for _, c := range cards[1:] {
		if c.Rank > best.Rank {
			best = c
		}
	}
	return best
}

func handContainsRank(hand []card.Card, s card.Suit, r card.Rank) bool {
	for _, c := range hand {
		if c.Suit == s && c.Rank == r {
			return true
		}
	}
	return false
}

func abs(x int) int {
	if x < 0 {
		return -x
	}
	return x
}
