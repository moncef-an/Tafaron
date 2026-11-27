package bot

import (
	"crypto/rand"
	"encoding/binary"
	"errors"
	"fmt"
	"time"

	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/deck"
	"github.com/moncef-an/Tafaron/internal/game/game"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

const (
	maxBotSimulations = 1000
	maxBotSearchDepth = 8
)

var (
	ErrNilGame              = errors.New("game cannot be nil")
	ErrNoLegalPlays         = errors.New("no legal plays available")
	ErrInvalidPlayer        = errors.New("invalid player position")
	ErrNotPlayerTurn        = errors.New("not player's turn to act")
	ErrNoRemainingContracts = errors.New("no remaining contracts to select")
)

// Difficulty defines the AI tier of a bot.
type Difficulty int

const (
	DifficultyBaby Difficulty = iota + 1
	DifficultyPlayer
	DifficultyExpert
)

func (d Difficulty) String() string {
	switch d {
	case DifficultyBaby:
		return "Baby (Tier 1)"
	case DifficultyPlayer:
		return "Player (Tier 2)"
	case DifficultyExpert:
		return "Expert (Tier 3)"
	default:
		return fmt.Sprintf("Unknown (%d)", d)
	}
}

// ActionType distinguishes between trick plays, Réussite openings, card plays, and passes.
type ActionType int

const (
	ActionPlayCard ActionType = iota + 1
	ActionPlayReussiteOpening
	ActionPlayReussiteCard
	ActionPassReussite
)

func (a ActionType) String() string {
	switch a {
	case ActionPlayCard:
		return "PlayCard"
	case ActionPlayReussiteOpening:
		return "PlayReussiteOpening"
	case ActionPlayReussiteCard:
		return "PlayReussiteCard"
	case ActionPassReussite:
		return "PassReussite"
	default:
		return fmt.Sprintf("UnknownAction (%d)", a)
	}
}

// BotAction represents a chosen turn action for any contract.
type BotAction struct {
	Type ActionType
	Card card.Card
}

// Bot is the universal interface implemented by all 3 AI tiers.
type Bot interface {
	Difficulty() Difficulty
	SelectCard(g *game.Game, pos player.Position) (card.Card, error)
	SelectAction(g *game.Game, pos player.Position) (BotAction, error)
	SelectContract(remaining []contract.Contract, hand deck.Hand) (contract.Contract, error)
	Reset()
}

// Option configures bot parameters.
type Option func(*botConfig)

type botConfig struct {
	seed           int64
	numSimulations int
	maxDepth       int
}

// WithSeed provides a deterministic PRNG seed for reproducible bot decisions.
func WithSeed(seed int64) Option {
	return func(c *botConfig) {
		c.seed = seed
	}
}

// WithSimulations sets the number of Monte Carlo world samples for Expert Bot.
func WithSimulations(n int) Option {
	return func(c *botConfig) {
		if n > 0 {
			if n > maxBotSimulations {
				n = maxBotSimulations
			}
			c.numSimulations = n
		}
	}
}

// WithMaxDepth sets the search tree depth limit for Expert Bot minimax.
func WithMaxDepth(depth int) Option {
	return func(c *botConfig) {
		if depth > 0 {
			if depth > maxBotSearchDepth {
				depth = maxBotSearchDepth
			}
			c.maxDepth = depth
		}
	}
}

// cryptoSeed returns a cryptographically random non-zero 64-bit seed.
func cryptoSeed() int64 {
	var b [8]byte
	if _, err := rand.Read(b[:]); err == nil {
		s := int64(binary.LittleEndian.Uint64(b[:]))
		if s != 0 {
			return s
		}
	}
	return time.Now().UnixNano()
}

// filterValidContracts returns only valid contracts from remaining.
func filterValidContracts(remaining []contract.Contract) []contract.Contract {
	valid := make([]contract.Contract, 0, len(remaining))
	for _, c := range remaining {
		if c.IsValid() {
			valid = append(valid, c)
		}
	}
	return valid
}

// NewBot constructs a bot corresponding to the specified difficulty tier.
func NewBot(difficulty Difficulty, opts ...Option) (Bot, error) {
	cfg := botConfig{
		seed:           0,
		numSimulations: 25,
		maxDepth:       4,
	}
	for _, opt := range opts {
		opt(&cfg)
	}

	switch difficulty {
	case DifficultyBaby:
		return newBabyBot(cfg), nil
	case DifficultyPlayer:
		return newPlayerBot(cfg), nil
	case DifficultyExpert:
		return newExpertBot(cfg), nil
	default:
		return nil, fmt.Errorf("unsupported difficulty tier %d", difficulty)
	}
}

// PlayTurn queries the bot for its chosen action and applies it directly to the Game engine.
func PlayTurn(b Bot, g *game.Game, pos player.Position) error {
	if g == nil {
		return ErrNilGame
	}
	action, err := b.SelectAction(g, pos)
	if err != nil {
		return err
	}

	switch action.Type {
	case ActionPlayCard:
		return g.PlayCard(pos, action.Card)
	case ActionPlayReussiteOpening:
		return g.PlayReussiteOpening(pos, action.Card)
	case ActionPlayReussiteCard:
		return g.PlayReussiteCard(pos, action.Card)
	case ActionPassReussite:
		return g.PassReussite(pos)
	default:
		return fmt.Errorf("invalid action type %v", action.Type)
	}
}

// defaultSelectCard extracts a card from SelectAction for convenience.
func defaultSelectCard(b Bot, g *game.Game, pos player.Position) (card.Card, error) {
	act, err := b.SelectAction(g, pos)
	if err != nil {
		return card.Card{}, err
	}
	if act.Type == ActionPassReussite {
		return card.Card{}, ErrNoLegalPlays
	}
	return act.Card, nil
}

// validateTurn performs baseline guard validation before bot evaluation.
func validateTurn(g *game.Game, pos player.Position) error {
	if g == nil {
		return ErrNilGame
	}
	if g.Status != game.Playing {
		return game.ErrInvalidStatus
	}
	if !pos.IsValid() {
		return ErrInvalidPlayer
	}
	if pos != g.CurrentTurn {
		return ErrNotPlayerTurn
	}
	return nil
}
