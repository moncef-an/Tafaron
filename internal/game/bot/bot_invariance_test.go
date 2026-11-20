package bot

import (
	"math/rand"
	"testing"

	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/deck"
	"github.com/moncef-an/Tafaron/internal/game/game"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

// TestBotInvariance_1000Deals simulates 1,000 automated deals with Bots
// (Baby vs Player vs Expert) to verify:
// 1. Zero-sum invariants hold on every single deal and series.
// 2. Expert bot statistically outperforms Baby bot by a significant score margin.
func TestBotInvariance_1000Deals(t *testing.T) {
	if testing.Short() {
		t.Skip("skipping 1,000 deals test in short mode")
	}

	const totalDeals = 1000
	allContracts := []contract.Contract{
		contract.RoiDeCoeur,
		contract.LesPlis,
		contract.LesDames,
		contract.LesCoeurs,
		contract.Salade,
		contract.Reussite,
	}

	expectedDealTotals := map[contract.Contract]int{
		contract.RoiDeCoeur: -40,
		contract.LesPlis:    -40,
		contract.LesDames:   -40,
		contract.LesCoeurs:  -40,
		contract.Salade:     -160,
		contract.Reussite:   320,
	}

	expertScore := 0
	babyScore := 0
	playerScore := 0

	seriesAccumulator := 0
	rng := rand.New(rand.NewSource(42))

	for dIdx := 0; dIdx < totalDeals; dIdx++ {
		c := allContracts[dIdx%len(allContracts)]

		// Players table
		players := [4]player.Player{
			{Position: player.North, Name: "North"},
			{Position: player.East, Name: "East"},
			{Position: player.South, Name: "South"},
			{Position: player.West, Name: "West"},
		}
		g := game.NewGame(players)

		// Rotate announcer
		announcerPos := player.Position(dIdx % 4)
		g.Announcer = announcerPos
		if err := g.SelectContract(c); err != nil {
			t.Fatalf("failed to select contract %v on deal %d: %v", c, dIdx, err)
		}

		// Deal 32 cards
		d := deck.NewDeck()
		d.Shuffle()
		if err := g.DealCards(d); err != nil {
			t.Fatalf("failed to deal cards on deal %d: %v", dIdx, err)
		}

		// Rotate bot assignments to eliminate positional bias:
		// Seat 0: Expert
		// Seat 2 (opposite): Baby
		// Seats 1 & 3: Player bots
		expertSeat := player.Position(dIdx % 4)
		babySeat := player.Position((dIdx + 2) % 4)
		playerSeat1 := player.Position((dIdx + 1) % 4)
		playerSeat2 := player.Position((dIdx + 3) % 4)

		bots := [4]Bot{}
		bots[expertSeat], _ = NewBot(DifficultyExpert, WithSeed(int64(dIdx*4+1)), WithSimulations(4), WithMaxDepth(2))
		bots[babySeat], _ = NewBot(DifficultyBaby, WithSeed(int64(dIdx*4+2)))
		bots[playerSeat1], _ = NewBot(DifficultyPlayer, WithSeed(int64(dIdx*4+3)))
		bots[playerSeat2], _ = NewBot(DifficultyPlayer, WithSeed(int64(dIdx*4+4)))

		// Play deal to completion
		maxTurns := 120
		turns := 0
		for g.Status == game.Playing && turns < maxTurns {
			curr := g.CurrentTurn
			if err := PlayTurn(bots[curr], g, curr); err != nil {
				t.Fatalf("deal %d turn %d error for %v (%v): %v", dIdx, turns, curr, c, err)
			}
			turns++
		}

		if g.Status != game.DealFinished {
			t.Fatalf("deal %d (%v) did not finish within %d turns, status=%v", dIdx, c, turns, g.Status)
		}

		// Invariant Check 1: Deal Score Totals
		dealSum := 0
		for i := 0; i < 4; i++ {
			dealSum += g.Players[i].Score
		}

		expectedSum := expectedDealTotals[c]
		if dealSum != expectedSum {
			t.Fatalf("deal %d (%v) zero-sum violation: expected %d, got %d", dIdx, c, expectedSum, dealSum)
		}

		// Accumulate series score
		seriesAccumulator += dealSum
		if (dIdx+1)%len(allContracts) == 0 {
			// Invariant Check 2: Completed 6-contract series sum MUST be strictly 0
			if seriesAccumulator != 0 {
				t.Fatalf("series completed at deal %d failed zero-sum invariant: sum = %d", dIdx, seriesAccumulator)
			}
			seriesAccumulator = 0
		}

		// Track comparative bot performance
		expertScore += g.Players[expertSeat].Score
		babyScore += g.Players[babySeat].Score
		playerScore += (g.Players[playerSeat1].Score + g.Players[playerSeat2].Score) / 2
	}

	// Performance Assertion:
	// Expert bot statistically outperforms Baby bot by a significant score margin
	t.Logf("=== 1,000 Deals Invariance & Performance Results ===")
	t.Logf("Total Deals Played: %d", totalDeals)
	t.Logf("Expert Bot Cumulative Score: %d (Avg: %.2f pts/deal)", expertScore, float64(expertScore)/float64(totalDeals))
	t.Logf("Player Bot Cumulative Score: %d (Avg: %.2f pts/deal)", playerScore, float64(playerScore)/float64(totalDeals))
	t.Logf("Baby Bot Cumulative Score:   %d (Avg: %.2f pts/deal)", babyScore, float64(babyScore)/float64(totalDeals))

	if expertScore <= babyScore {
		t.Fatalf("Expert bot (%d) failed to outperform Baby bot (%d)", expertScore, babyScore)
	}

	scoreDiff := expertScore - babyScore
	if scoreDiff < 500 {
		t.Fatalf("Expert bot score margin over Baby bot (%d) is not statistically significant (< 500)", scoreDiff)
	}

	t.Logf("Expert bot outperformed Baby bot by +%d points over %d deals!", scoreDiff, totalDeals)
	_ = rng
}
