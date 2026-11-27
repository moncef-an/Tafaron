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

// BabyBot implements Tier 1 (Novice / Beginner).
// Plays purely legal moves uniformly at random without anticipating consequences.
type BabyBot struct {
	mu  sync.Mutex
	rng *rand.Rand
}

func newBabyBot(cfg botConfig) *BabyBot {
	seed := cfg.seed
	if seed == 0 {
		seed = cryptoSeed()
	}
	return &BabyBot{
		rng: rand.New(rand.NewSource(seed)),
	}
}

func (b *BabyBot) Difficulty() Difficulty {
	return DifficultyBaby
}

func (b *BabyBot) Reset() {}

// SelectContract selects randomly among remaining unplayed contracts.
func (b *BabyBot) SelectContract(remaining []contract.Contract, hand deck.Hand) (contract.Contract, error) {
	valid := filterValidContracts(remaining)
	if len(valid) == 0 {
		return 0, ErrNoRemainingContracts
	}
	b.mu.Lock()
	idx := b.rng.Intn(len(valid))
	b.mu.Unlock()
	return valid[idx], nil
}

func (b *BabyBot) SelectCard(g *game.Game, pos player.Position) (card.Card, error) {
	return defaultSelectCard(b, g, pos)
}

func (b *BabyBot) SelectAction(g *game.Game, pos player.Position) (BotAction, error) {
	if err := validateTurn(g, pos); err != nil {
		return BotAction{}, err
	}

	b.mu.Lock()
	defer b.mu.Unlock()

	if g.CurrentContract == contract.Reussite {
		return b.selectReussiteAction(g, pos)
	}

	// Trick-taking contract: choose uniformly at random among legal plays
	legalPlays := g.GetLegalPlays(pos)
	if len(legalPlays) == 0 {
		return BotAction{}, ErrNoLegalPlays
	}

	chosen := legalPlays[b.rng.Intn(len(legalPlays))]
	return BotAction{
		Type: ActionPlayCard,
		Card: chosen,
	}, nil
}

func (b *BabyBot) selectReussiteAction(g *game.Game, pos player.Position) (BotAction, error) {
	if !g.ReussiteBoard.IsOpened {
		// Announcer opening move
		legalPlays := g.GetLegalPlays(pos)
		if len(legalPlays) == 0 {
			return BotAction{}, ErrNoLegalPlays
		}
		chosen := legalPlays[b.rng.Intn(len(legalPlays))]
		return BotAction{
			Type: ActionPlayReussiteOpening,
			Card: chosen,
		}, nil
	}

	// Subsequent play: play random legal card if able, otherwise pass
	legalPlays := g.GetLegalPlays(pos)
	if len(legalPlays) > 0 {
		chosen := legalPlays[b.rng.Intn(len(legalPlays))]
		return BotAction{
			Type: ActionPlayReussiteCard,
			Card: chosen,
		}, nil
	}

	// Zero legal cards: mandatory pass
	return BotAction{
		Type: ActionPassReussite,
	}, nil
}
