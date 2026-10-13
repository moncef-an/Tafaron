package scoring

import (
	"errors"
	"fmt"

	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

// Scoring constants (32-card deck, 4 players, 8 tricks per contract).
const (
	numPlayers = 4

	totalTricks        = 8
	totalQueens        = 4
	totalHearts        = 8
	totalKingsOfHearts = 1

	pointsPerTrick     = -5
	pointsPerQueen     = -10
	pointsPerHeart     = -5
	pointsKingOfHearts = -40
)

// reussiteBonus is indexed by finishing rank - 1 (1st: +200, 2nd: +120, 3rd/4th: 0).
var reussiteBonus = [numPlayers]int{200, 120, 0, 0}

// ScoreRes maps each position to the points it scored for a contract.
type ScoreRes map[player.Position]int

// Total returns the sum of all players' points.
func (s ScoreRes) Total() int {
	sum := 0
	for _, v := range s {
		sum += v
	}
	return sum
}

// Add merges another result into s (used to accumulate scores across contracts).
func (s ScoreRes) Add(other ScoreRes) {
	for pos, v := range other {
		s[pos] += v
	}
}

// SaladeStats holds everything needed to score the Salade contract,
// which combines all four negative contracts.
type SaladeStats struct {
	Tricks       map[player.Position]int // tricks taken (total 8)
	KingOfHearts map[player.Position]int // 1 for the player who took it, 0 for others (total 1)
	Queens       map[player.Position]int // queens taken (total 4)
	Hearts       map[player.Position]int // hearts taken (total 8)
}

// CalculateScore scores a single contract from per-position stats.
//
// The meaning of stats depends on the contract:
//   - LesPlis:     tricks taken per position (sum = 8)
//   - RoiDeCoeur:  1 for the player who took the King of Hearts, 0 for others (sum = 1)
//   - LesDames:    queens taken per position (sum = 4)
//   - LesCoeurs:   hearts taken per position (sum = 8)
//   - Reussite:    finishing rank per position (1..4, each rank used once)
//
// Salade needs several stats at once: use CalculateSaladeScore.
func CalculateScore(c contract.Contract, stats map[player.Position]int) (ScoreRes, error) {
	if !c.IsValid() {
		return nil, fmt.Errorf("invalid contract type %v", c)
	}
	switch c {
	case contract.LesPlis:
		return calculateLesPlisScore(stats)
	case contract.RoiDeCoeur:
		return calculateRoiDeCoeurScore(stats)
	case contract.LesDames:
		return calculateLesDamesScore(stats)
	case contract.LesCoeurs:
		return calculateLesCoeursScore(stats)
	case contract.Reussite:
		return calculateReussiteScore(stats)
	case contract.Salade:
		return nil, errors.New("salade requires several stats: use CalculateSaladeScore")
	}
	return nil, fmt.Errorf("unexpected contract type %v", c)
}

// validateCounts checks that stats has one non-negative entry per valid
// position and that the entries sum to expectedTotal.
func validateCounts(stats map[player.Position]int, expectedTotal int, what string) error {
	if len(stats) != numPlayers {
		return fmt.Errorf("%s: stats must contain entries for all %d positions, got %d", what, numPlayers, len(stats))
	}

	sum := 0
	for pos, count := range stats {
		if !pos.IsValid() {
			return fmt.Errorf("%s: invalid position %v", what, pos)
		}
		if count < 0 {
			return fmt.Errorf("%s: count cannot be negative for position %v", what, pos)
		}
		sum += count
	}

	if sum != expectedTotal {
		return fmt.Errorf("%s: total must equal %d, got %d", what, expectedTotal, sum)
	}
	return nil
}

// penalize validates stats and multiplies each count by pointsPerUnit.
func penalize(stats map[player.Position]int, expectedTotal, pointsPerUnit int, what string) (ScoreRes, error) {
	if err := validateCounts(stats, expectedTotal, what); err != nil {
		return nil, err
	}
	result := make(ScoreRes, numPlayers)
	for pos, count := range stats {
		result[pos] = count * pointsPerUnit
	}
	return result, nil
}

func calculateLesPlisScore(tricks map[player.Position]int) (ScoreRes, error) {
	return penalize(tricks, totalTricks, pointsPerTrick, "les plis")
}

func calculateLesDamesScore(queens map[player.Position]int) (ScoreRes, error) {
	return penalize(queens, totalQueens, pointsPerQueen, "les dames")
}

func calculateLesCoeursScore(hearts map[player.Position]int) (ScoreRes, error) {
	return penalize(hearts, totalHearts, pointsPerHeart, "les cœurs")
}

func calculateRoiDeCoeurScore(king map[player.Position]int) (ScoreRes, error) {
	// Each entry must be 0 or 1 (a single king exists), the total check ensures only one taker.
	for pos, count := range king {
		if count > totalKingsOfHearts {
			return nil, fmt.Errorf("roi de cœur: position %v cannot take the king %d times", pos, count)
		}
	}
	return penalize(king, totalKingsOfHearts, pointsKingOfHearts, "roi de cœur")
}

// calculateReussiteScore scores the domino layout from finishing ranks.
// ranks maps each position to its finishing rank (1 = first to empty its hand).
// Finishers can be specified as only the top finishers (1st and 2nd), with non-finishers
// either omitted or given rank 0, or with all 4 positions ranked.
func calculateReussiteScore(ranks map[player.Position]int) (ScoreRes, error) {
	if ranks == nil {
		return nil, errors.New("réussite: ranks cannot be nil")
	}

	used := make(map[int]bool, numPlayers)
	numFinishers := 0

	for pos, rank := range ranks {
		if !pos.IsValid() {
			return nil, fmt.Errorf("réussite: invalid position %v", pos)
		}
		if rank < 0 || rank > numPlayers {
			return nil, fmt.Errorf("réussite: rank for position %v must be between 0 and %d, got %d", pos, numPlayers, rank)
		}
		if rank > 0 {
			if used[rank] {
				return nil, fmt.Errorf("réussite: rank %d assigned more than once", rank)
			}
			used[rank] = true
			numFinishers++
		}
	}

	if numFinishers != 2 && numFinishers != numPlayers {
		return nil, fmt.Errorf("réussite: expected 2 finishers or all %d ranks, got %d finishers", numPlayers, numFinishers)
	}

	for r := 1; r <= numFinishers; r++ {
		if !used[r] {
			return nil, fmt.Errorf("réussite: missing rank %d", r)
		}
	}

	result := make(ScoreRes, numPlayers)
	for _, pos := range []player.Position{player.North, player.East, player.South, player.West} {
		result[pos] = 0
	}
	for pos, rank := range ranks {
		if rank > 0 {
			result[pos] = reussiteBonus[rank-1]
		}
	}
	return result, nil
}

// CalculateSaladeScore scores Salade: the sum of Les plis, Roi de cœur,
// Les dames and Les cœurs (-160 points distributed in total).
func CalculateSaladeScore(s SaladeStats) (ScoreRes, error) {
	parts := []struct {
		fn    func(map[player.Position]int) (ScoreRes, error)
		stats map[player.Position]int
	}{
		{calculateLesPlisScore, s.Tricks},
		{calculateRoiDeCoeurScore, s.KingOfHearts},
		{calculateLesDamesScore, s.Queens},
		{calculateLesCoeursScore, s.Hearts},
	}

	result := make(ScoreRes, numPlayers)
	for _, p := range parts {
		partial, err := p.fn(p.stats)
		if err != nil {
			return nil, fmt.Errorf("salade: %w", err)
		}
		result.Add(partial)
	}
	return result, nil
}