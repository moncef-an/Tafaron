package scoring

import (
	"errors"
	"fmt"

	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

type ScoreRes map[player.Position]int

func CalculateScore(c contract.Contract, tricks map[player.Position]int) (ScoreRes, error) {
	if !c.IsValid() {
		return nil, fmt.Errorf("Invalid contract type %v ", c)
	}
	switch c {
	case contract.LesPlis:
		return calculateLesPlisScore(tricks)
		// case contract.RoiDeCoeur:
		// 	return calculateRoiDeCoeurScore(tricks)
		// case contract.LesDames:
		// 	return calculateLesDamesScore(tricks)
		// case contract.LesCoeurs:
		// 	return calculateLesCoeursScore(tricks)
		// case contract.Reussite:
		// 	return calculateReussiteScore(tricks)
		// case contract.Salade:
		// 	return calculateSaladeScore(tricks)
		//
	}
	return nil, errors.New("Unexpected contract type")
}

func calculateLesPlisScore(tricks map[player.Position]int) (ScoreRes, error) {
	if len(tricks) != 4 {
		return nil, errors.New("stats must contain entries for all 4 positions")
	}

	totalTricks := 0
	for pos, count := range tricks {
		if !pos.IsValid() {
			return nil, fmt.Errorf("invalid position %v", pos)
		}

		if count < 0 {
			return nil, fmt.Errorf("trick count cannot be negative for position %v", pos)
		}
		totalTricks += count
	}

	if totalTricks != 8 {
		return nil, fmt.Errorf("total tricks must equal 8, got %d", totalTricks)
	}

	result := make(ScoreRes)
	for pos, count := range tricks {
		result[pos] = count * -5
	}

	return result, nil
}

// func calculateLesDamesScore(tricks map[player.Position]int) (ScoreRes, error){
// 	return nil,nil
// }

// func calculateLesPlisScore(tricks map[player.Position]int) (ScoreRes, error){
// 	return nil,nil
// }

// func calculateRoiDeCoeurScore(tricks map[player.Position]int) (ScoreRes, error){
// 	return nil,nil
// }

// func calculateReussiteScore(tricks map[player.Position]int) (ScoreRes, error){
// 	return nil,nil
// }

// func calculateSaladeScore(tricks map[player.Position]int) (ScoreRes, error){
// 	return nil,nil
// }
