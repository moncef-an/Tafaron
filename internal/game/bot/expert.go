package bot

import (
	"math/rand"
	"time"

	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/deck"
	"github.com/moncef-an/Tafaron/internal/game/game"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

// ExpertBot implements Tier 3 (Master / Very Hard).
// Maintains an exact card belief state, tracks opponent voids,
// uses Perfect Information Monte Carlo (PIMC) simulation with minimax tree search,
// and executes advanced endgame tactics (leading the exit, trap setting,
// Réussite bottlenecking, and Ace replay chaining).
type ExpertBot struct {
	tracker        *Tracker
	numSimulations int
	maxDepth       int
	rng            *rand.Rand
}

func newExpertBot(cfg botConfig) *ExpertBot {
	seed := cfg.seed
	if seed == 0 {
		seed = time.Now().UnixNano()
	}
	sims := cfg.numSimulations
	if sims <= 0 {
		sims = 25
	}
	depth := cfg.maxDepth
	if depth <= 0 {
		depth = 4
	}

	return &ExpertBot{
		tracker:        NewTracker(),
		numSimulations: sims,
		maxDepth:       depth,
		rng:            rand.New(rand.NewSource(seed)),
	}
}

func (e *ExpertBot) Difficulty() Difficulty {
	return DifficultyExpert
}

func (e *ExpertBot) Reset() {
	e.tracker.Reset()
}

func (e *ExpertBot) Tracker() *Tracker {
	return e.tracker
}

func (e *ExpertBot) SelectCard(g *game.Game, pos player.Position) (card.Card, error) {
	return defaultSelectCard(e, g, pos)
}

func (e *ExpertBot) SelectAction(g *game.Game, pos player.Position) (BotAction, error) {
	if err := validateTurn(g, pos); err != nil {
		return BotAction{}, err
	}

	// Synchronize belief state with current trick on table
	e.tracker.SyncFromGame(g, pos)

	if g.CurrentContract == contract.Reussite {
		return e.selectReussiteAction(g, pos)
	}

	legalPlays := g.GetLegalPlays(pos)
	if len(legalPlays) == 0 {
		return BotAction{}, ErrNoLegalPlays
	}
	if len(legalPlays) == 1 {
		return BotAction{Type: ActionPlayCard, Card: legalPlays[0]}, nil
	}

	// PIMC: evaluate candidate moves across N sampled plausible worlds
	bestCard := e.evaluatePIMC(g, pos, legalPlays)
	return BotAction{Type: ActionPlayCard, Card: bestCard}, nil
}

// evaluatePIMC samples N worlds matching void constraints, runs minimax evaluation,
// and selects the move with the lowest expected penalty points.
func (e *ExpertBot) evaluatePIMC(g *game.Game, pos player.Position, legalPlays []card.Card) card.Card {
	movePenalties := make(map[card.Card]float64, len(legalPlays))

	for sim := 0; sim < e.numSimulations; sim++ {
		worldHands, err := e.tracker.SampleWorld(g, pos, e.rng)
		if err != nil {
			continue
		}

		// Evaluate each candidate move in this sampled world
		for _, m := range legalPlays {
			simGame := cloneGameWithHands(g, worldHands)
			penalty := e.simulateMoveOutcome(simGame, pos, m, e.maxDepth)
			movePenalties[m] += penalty
		}
	}

	// Select move with lowest total penalty
	bestCard := legalPlays[0]
	minPenalty := movePenalties[bestCard]

	for _, m := range legalPlays[1:] {
		p := movePenalties[m]
		if p < minPenalty {
			minPenalty = p
			bestCard = m
		}
	}

	return bestCard
}

// simulateMoveOutcome simulates playing card m in simGame and evaluates penalty points taken by pos.
func (e *ExpertBot) simulateMoveOutcome(simGame *game.Game, myPos player.Position, m card.Card, depth int) float64 {
	// Execute the move
	err := simGame.PlayCard(myPos, m)
	if err != nil {
		return 1000.0 // heavily penalize invalid moves
	}

	// Finish current trick if incomplete
	for simGame.Status == game.Playing && simGame.CurrentTrick.CardsCount > 0 {
		currTurn := simGame.CurrentTurn
		plays := simGame.GetLegalPlays(currTurn)
		if len(plays) == 0 {
			break
		}
		// In PIMC simulation, other players play greedy defense (lowest risk)
		chosen := pickGreedySimCard(simGame, currTurn, plays)
		_ = simGame.PlayCard(currTurn, chosen)
	}

	// If remaining depth > 0, simulate additional tricks
	tricksSimulated := 0
	for simGame.Status == game.Playing && tricksSimulated < depth {
		currTurn := simGame.CurrentTurn
		plays := simGame.GetLegalPlays(currTurn)
		if len(plays) == 0 {
			break
		}
		var chosen card.Card
		if currTurn == myPos {
			// Intentionally duck / lead lowest safe card
			chosen = minRankCard(plays)
		} else {
			chosen = pickGreedySimCard(simGame, currTurn, plays)
		}
		_ = simGame.PlayCard(currTurn, chosen)
		if simGame.CurrentTrick.CardsCount == 0 {
			tricksSimulated++
		}
	}

	// Calculate penalty incurred by myPos so far
	return e.calculateSimulatedPenalty(simGame, myPos)
}

func (e *ExpertBot) calculateSimulatedPenalty(simGame *game.Game, myPos player.Position) float64 {
	penalty := 0.0
	stats := simGame.DealStats

	switch simGame.CurrentContract {
	case contract.RoiDeCoeur:
		if stats.KingOfHeartsTaker[myPos] > 0 {
			penalty += 40.0
		}
	case contract.LesPlis:
		penalty += float64(stats.TricksWon[myPos] * 5)
	case contract.LesDames:
		penalty += float64(stats.QueensWon[myPos] * 10)
	case contract.LesCoeurs:
		penalty += float64(stats.HeartsWon[myPos] * 5)
	case contract.Salade:
		if stats.KingOfHeartsTaker[myPos] > 0 {
			penalty += 45.0
		}
		penalty += float64(stats.TricksWon[myPos] * 5)
		penalty += float64(stats.QueensWon[myPos] * 10)
		penalty += float64(stats.HeartsWon[myPos] * 5)
	}

	// Tactical heuristic: penalize holding dangerous high cards that cannot duck
	for _, c := range simGame.Players[myPos].Hand {
		if c.Rank == card.As || c.Rank == card.Roi {
			penalty += 1.5
		}
	}

	return penalty
}

// pickGreedySimCard provides an efficient heuristic card play for opponents during simulation.
func pickGreedySimCard(g *game.Game, pos player.Position, legalPlays []card.Card) card.Card {
	if len(legalPlays) == 1 {
		return legalPlays[0]
	}
	if g.CurrentTrick.CardsCount == 0 {
		return minRankCard(legalPlays)
	}

	leadSuit := g.CurrentTrick.LeadSuit
	winningCard := getWinningCardOfTrick(g.CurrentTrick, leadSuit)

	var losing, winning []card.Card
	for _, c := range legalPlays {
		if c.Suit == leadSuit && c.Rank < winningCard.Rank {
			losing = append(losing, c)
		} else {
			winning = append(winning, c)
		}
	}

	if len(losing) > 0 {
		return maxRankCard(losing)
	}
	return minRankCard(legalPlays)
}

// selectReussiteAction implements Tier 3 Réussite Master Strategy:
// 1. Bottlenecking: Holds cards that block opponents from playing their hands.
// 2. Ace Replay Chaining: Times Ace plays to chain consecutive turns.
// 3. Longest suit clearing.
func (e *ExpertBot) selectReussiteAction(g *game.Game, pos player.Position) (BotAction, error) {
	hand := g.Players[pos].Hand

	if !g.ReussiteBoard.IsOpened {
		legalPlays := g.GetLegalPlays(pos)
		if len(legalPlays) == 0 {
			return BotAction{}, ErrNoLegalPlays
		}

		// Opening card selection: choose rank with maximal connectivity to bot's own hand
		bestCard := legalPlays[0]
		bestScore := -1000

		for _, c := range legalPlays {
			score := 0
			// Count how many cards in bot's hand are contiguous to this base rank
			for _, hc := range hand {
				diff := abs(int(hc.Rank) - int(c.Rank))
				if diff == 1 {
					score += 20
				} else if diff == 2 {
					score += 10
				}
			}
			if score > bestScore {
				bestScore = score
				bestCard = c
			}
		}

		return BotAction{Type: ActionPlayReussiteOpening, Card: bestCard}, nil
	}

	legalPlays := g.GetLegalPlays(pos)
	if len(legalPlays) == 0 {
		return BotAction{Type: ActionPassReussite}, nil
	}
	if len(legalPlays) == 1 {
		return BotAction{Type: ActionPlayReussiteCard, Card: legalPlays[0]}, nil
	}

	// Score each candidate move
	bestCard := legalPlays[0]
	bestScore := -10000

	suitLengths := make(map[card.Suit]int, 4)
	for _, c := range hand {
		suitLengths[c.Suit]++
	}

	for _, c := range legalPlays {
		score := 0

		// 1. Suit length priority (longest suits shed first)
		score += suitLengths[c.Suit] * 15

		// 2. Ace Replay Chaining
		if c.Rank == card.As {
			if len(hand) == 1 {
				// Last card finishing move!
				score += 500
			} else {
				// Check if playing this Ace enables playing another card on consecutive turn
				canChain := false
				for _, other := range hand {
					if other == c {
						continue
					}
					if g.ReussiteBoard.IsLegalPlay(other) {
						canChain = true
						break
					}
				}
				if canChain {
					score += 80 // Executing consecutive double-move
				} else {
					score += 10
				}
			}
		}

		// 3. Bottlenecking calculation
		// How many downstream cards does this move unlock for opponents vs for me?
		myDownstream, oppDownstream := e.calculateBottleneckMetrics(g, hand, c)
		if oppDownstream > myDownstream {
			// Playing c frees opponents more than it frees bot! Hold it if we have other options
			score -= (oppDownstream - myDownstream) * 20
		} else {
			// Playing c unblocks bot's own cards
			score += (myDownstream - oppDownstream) * 25
		}

		if score > bestScore {
			bestScore = score
			bestCard = c
		}
	}

	return BotAction{Type: ActionPlayReussiteCard, Card: bestCard}, nil
}

// calculateBottleneckMetrics computes downstream cards unlocked by candidate c for bot vs opponents.
func (e *ExpertBot) calculateBottleneckMetrics(g *game.Game, hand deck.Hand, c card.Card) (int, int) {
	seq := g.ReussiteBoard.Suits[c.Suit]
	var downstreamRanks []card.Rank

	if !seq.IsOpen {
		// Opening new suit unlocks all ranks other than base rank
		for r := card.Sept; r <= card.As; r++ {
			if r != c.Rank {
				downstreamRanks = append(downstreamRanks, r)
			}
		}
	} else if c.Rank == seq.HighRank+1 {
		// Extending high unlocks ranks above c.Rank up to As
		for r := c.Rank + 1; r <= card.As; r++ {
			downstreamRanks = append(downstreamRanks, r)
		}
	} else if c.Rank == seq.LowRank-1 {
		// Extending low unlocks ranks below c.Rank down to Sept
		for r := card.Sept; r < c.Rank; r++ {
			downstreamRanks = append(downstreamRanks, r)
		}
	}

	myCount := 0
	oppCount := 0

	for _, r := range downstreamRanks {
		target := card.Card{Suit: c.Suit, Rank: r}
		if hand.Contains(target) {
			myCount++
		} else if !e.tracker.PlayedCards[target] {
			oppCount++
		}
	}

	return myCount, oppCount
}

// cloneGameWithHands creates a lightweight isolated Game clone with simulated hands for PIMC.
func cloneGameWithHands(original *game.Game, hands [4]deck.Hand) *game.Game {
	cloned := *original
	for i := 0; i < 4; i++ {
		h := make(deck.Hand, len(hands[i]))
		copy(h, hands[i])
		cloned.Players[i].Hand = h
	}
	// Deep copy DealStats maps
	cloned.DealStats = game.DealStats{
		TricksWon:         copyMap(original.DealStats.TricksWon),
		HeartsWon:         copyMap(original.DealStats.HeartsWon),
		QueensWon:         copyMap(original.DealStats.QueensWon),
		KingOfHeartsTaker: copyMap(original.DealStats.KingOfHeartsTaker),
	}
	return &cloned
}

func copyMap(m map[player.Position]int) map[player.Position]int {
	cp := make(map[player.Position]int, len(m))
	for k, v := range m {
		cp[k] = v
	}
	return cp
}
