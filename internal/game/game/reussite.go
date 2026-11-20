package game

import (
	"errors"
	"fmt"

	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/player"
	"github.com/moncef-an/Tafaron/internal/game/scoring"
)

var (
	ErrForbiddenReussiteOpening   = errors.New("cannot open reussite with an Ace or a Seven")
	ErrMandatoryPlay              = errors.New("must play a legal card if able")
	ErrReussiteAlreadyOpened      = errors.New("reussite board is already opened")
	ErrReussiteNotOpened          = errors.New("reussite board is not opened yet")
	ErrOnlyAnnouncerMayOpen       = errors.New("only the announcer may open reussite")
	ErrIllegalReussitePlay        = errors.New("card is not legally playable in reussite")
	ErrInvalidReussiteCard        = ErrIllegalReussitePlay
	ErrPlayerAlreadyFinished      = errors.New("player has already finished shedding cards")
	ErrInvalidContractForReussite = errors.New("contract is not reussite")
	ErrNotReussiteContract        = ErrInvalidContractForReussite
)

type ReussiteSuitSequence struct {
	IsOpen   bool
	LowRank  card.Rank // extends downward towards Sept
	HighRank card.Rank // extends upward towards As
}

type ReussiteBoard struct {
	BaseRank  card.Rank               // Established by opening card
	IsOpened  bool                    // True after first card played
	Suits     [4]ReussiteSuitSequence // Sequences per suit
	Finishers []player.Position       // Tracks 1st and 2nd finishers
}

// NewReussiteBoard initializes an empty ReussiteBoard.
func NewReussiteBoard() ReussiteBoard {
	return ReussiteBoard{
		Finishers: make([]player.Position, 0, 2),
	}
}

// IsLegalPlay returns true if card c can legally be played on the ReussiteBoard.
func (b ReussiteBoard) IsLegalPlay(c card.Card) bool {
	if !b.IsOpened {
		return false
	}
	if c.Suit < card.Trefle || c.Suit > card.Pique {
		return false
	}
	if c.Rank < card.Sept || c.Rank > card.As {
		return false
	}
	seq := b.Suits[c.Suit]
	if !seq.IsOpen {
		return c.Rank == b.BaseRank
	}
	return c.Rank == seq.HighRank+1 || c.Rank == seq.LowRank-1
}

// PlayReussiteOpening executes the opening move in Réussite.
// Only the announcer may open, and opening with an Ace (8) or Sept (1) is strictly forbidden.
func (g *Game) PlayReussiteOpening(pos player.Position, c card.Card) error {
	if g == nil {
		return ErrNilGame
	}
	if g.Status != Playing {
		return ErrInvalidStatus
	}
	if g.CurrentContract != contract.Reussite {
		return ErrInvalidContractForReussite
	}
	if !pos.IsValid() {
		return ErrInvalidAnnouncer
	}
	if g.ReussiteBoard.IsOpened {
		return ErrReussiteAlreadyOpened
	}
	if pos != g.Announcer {
		return ErrOnlyAnnouncerMayOpen
	}
	if pos != g.CurrentTurn {
		return ErrNotPlayerTurn
	}
	if c.Rank == card.As || c.Rank == card.Sept {
		return ErrForbiddenReussiteOpening
	}
	if !g.Players[pos].Hand.Contains(c) {
		return ErrCardNotInHand
	}

	newHand, ok := g.Players[pos].Hand.RemoveCard(c)
	if !ok {
		return ErrCardNotInHand
	}
	g.Players[pos].Hand = newHand

	g.ReussiteBoard.IsOpened = true
	g.ReussiteBoard.BaseRank = c.Rank
	g.ReussiteBoard.Suits[c.Suit] = ReussiteSuitSequence{
		IsOpen:   true,
		LowRank:  c.Rank,
		HighRank: c.Rank,
	}

	if len(g.Players[pos].Hand) == 0 {
		g.ReussiteBoard.Finishers = append(g.ReussiteBoard.Finishers, pos)
		if len(g.ReussiteBoard.Finishers) == 2 {
			if err := g.finalizeReussiteDealScore(); err != nil {
				return err
			}
			g.Status = DealFinished
			return nil
		}
	}

	g.CurrentTurn = g.nextActiveReussitePlayer(pos)
	return nil
}

// PlayReussiteCard executes a subsequent card play in Réussite.
func (g *Game) PlayReussiteCard(pos player.Position, c card.Card) error {
	if g == nil {
		return ErrNilGame
	}
	if g.Status != Playing {
		return ErrInvalidStatus
	}
	if g.CurrentContract != contract.Reussite {
		return ErrInvalidContractForReussite
	}
	if !pos.IsValid() {
		return ErrInvalidAnnouncer
	}
	if pos != g.CurrentTurn {
		return ErrNotPlayerTurn
	}
	if g.isPlayerFinished(pos) {
		return ErrPlayerAlreadyFinished
	}
	if !g.ReussiteBoard.IsOpened {
		return ErrReussiteNotOpened
	}
	if !g.Players[pos].Hand.Contains(c) {
		return ErrCardNotInHand
	}
	if !g.ReussiteBoard.IsLegalPlay(c) {
		return ErrIllegalReussitePlay
	}

	newHand, ok := g.Players[pos].Hand.RemoveCard(c)
	if !ok {
		return ErrCardNotInHand
	}
	g.Players[pos].Hand = newHand

	seq := g.ReussiteBoard.Suits[c.Suit]
	if !seq.IsOpen {
		g.ReussiteBoard.Suits[c.Suit] = ReussiteSuitSequence{
			IsOpen:   true,
			LowRank:  c.Rank,
			HighRank: c.Rank,
		}
	} else if c.Rank == seq.HighRank+1 {
		g.ReussiteBoard.Suits[c.Suit].HighRank = c.Rank
	} else if c.Rank == seq.LowRank-1 {
		g.ReussiteBoard.Suits[c.Suit].LowRank = c.Rank
	}

	if len(g.Players[pos].Hand) == 0 {
		g.ReussiteBoard.Finishers = append(g.ReussiteBoard.Finishers, pos)
		if len(g.ReussiteBoard.Finishers) == 2 {
			if err := g.finalizeReussiteDealScore(); err != nil {
				return err
			}
			g.Status = DealFinished
			return nil
		}
		// Player has finished shedding cards and exits active turn rotation.
		g.CurrentTurn = g.nextActiveReussitePlayer(pos)
		return nil
	}

	// Ace Replay Rule: If c.Rank == card.As, the player is awarded an immediate consecutive turn.
	if c.Rank == card.As {
		return nil
	}

	g.CurrentTurn = g.nextActiveReussitePlayer(pos)
	return nil
}

// PassReussite passes the player's turn if they hold zero legally playable cards.
func (g *Game) PassReussite(pos player.Position) error {
	if g == nil {
		return ErrNilGame
	}
	if g.Status != Playing {
		return ErrInvalidStatus
	}
	if g.CurrentContract != contract.Reussite {
		return ErrInvalidContractForReussite
	}
	if !pos.IsValid() {
		return ErrInvalidAnnouncer
	}
	if pos != g.CurrentTurn {
		return ErrNotPlayerTurn
	}
	if g.isPlayerFinished(pos) {
		return ErrPlayerAlreadyFinished
	}
	if !g.ReussiteBoard.IsOpened {
		return ErrReussiteNotOpened
	}
	if g.HasLegalReussitePlay(pos) {
		return ErrMandatoryPlay
	}

	g.CurrentTurn = g.nextActiveReussitePlayer(pos)
	return nil
}

// HasLegalReussitePlay returns true if the player holds at least one legal card.
func (g *Game) HasLegalReussitePlay(pos player.Position) bool {
	if !pos.IsValid() || g.isPlayerFinished(pos) {
		return false
	}
	hand := g.Players[pos].Hand
	if !g.ReussiteBoard.IsOpened {
		if pos == g.Announcer {
			for _, c := range hand {
				if c.Rank != card.As && c.Rank != card.Sept {
					return true
				}
			}
		}
		return false
	}
	for _, c := range hand {
		if g.ReussiteBoard.IsLegalPlay(c) {
			return true
		}
	}
	return false
}

// CanPlayReussiteCard returns whether a specific card is currently legal to play for pos.
func (g *Game) CanPlayReussiteCard(pos player.Position, c card.Card) bool {
	if g == nil || g.Status != Playing || g.CurrentContract != contract.Reussite {
		return false
	}
	if pos != g.CurrentTurn || g.isPlayerFinished(pos) {
		return false
	}
	if !g.Players[pos].Hand.Contains(c) {
		return false
	}
	if !g.ReussiteBoard.IsOpened {
		if pos == g.Announcer && c.Rank != card.As && c.Rank != card.Sept {
			return true
		}
		return false
	}
	return g.ReussiteBoard.IsLegalPlay(c)
}

func (g *Game) isPlayerFinished(pos player.Position) bool {
	for _, f := range g.ReussiteBoard.Finishers {
		if f == pos {
			return true
		}
	}
	return false
}

func (g *Game) nextActiveReussitePlayer(from player.Position) player.Position {
	next := player.NextPosition(from)
	for i := 0; i < 4; i++ {
		if !g.isPlayerFinished(next) {
			return next
		}
		next = player.NextPosition(next)
	}
	return next
}

func (g *Game) finalizeReussiteDealScore() error {
	if len(g.ReussiteBoard.Finishers) < 2 {
		return errors.New("reussite requires 2 finishers to score")
	}
	ranks := map[player.Position]int{
		g.ReussiteBoard.Finishers[0]: 1,
		g.ReussiteBoard.Finishers[1]: 2,
	}
	scoreRes, err := scoring.CalculateScore(contract.Reussite, ranks)
	if err != nil {
		return fmt.Errorf("calculate reussite deal score: %w", err)
	}

	for i := range g.Players {
		pos := g.Players[i].Position
		g.Players[i].Score += scoreRes[pos]
	}

	return nil
}
