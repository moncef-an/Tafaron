package room

import (
	"errors"
	"fmt"
	"sync"

	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/deck"
	"github.com/moncef-an/Tafaron/internal/game/game"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

var (
	ErrRoomClosed = errors.New("room actor is closed")
)

// ActionType identifies the action to execute in the room.
type ActionType int

const (
	ActionSelectContract ActionType = iota + 1
	ActionDealCards
	ActionPlayCard
	ActionPlayReussiteOpening
	ActionPlayReussiteCard
	ActionPassReussite
	ActionGetSnapshot
	ActionGetLegalPlays
)

// Action represents an encapsulated command sent to the Room actor.
type Action struct {
	Type     ActionType
	Position player.Position
	Contract contract.Contract
	Card     card.Card
	Deck     deck.Deck
	Reply    chan ActionResult
}

// ActionResult encapsulates the response from the actor loop.
type ActionResult struct {
	Err        error
	Snapshot   GameSnapshot
	LegalPlays []card.Card
}

// GameSnapshot provides an immutable read-only view of the current game state.
type GameSnapshot struct {
	ID              string
	Status          game.GameStatus
	CurrentTurn     player.Position
	Announcer       player.Position
	CurrentContract contract.Contract
	Scores          [4]int
	TricksCompleted int
	ReussiteOpened  bool
	ReussiteBase    card.Rank
	Finishers       []player.Position
	HandSizes       [4]int
}

// Room manages a single Game instance through an actor channel event loop.
type Room struct {
	id         string
	game       *game.Game
	actionChan chan Action
	stopChan   chan struct{}
	closed     bool
	mu         sync.Mutex
	wg         sync.WaitGroup
}

// NewRoom constructs a Room actor and starts its dedicated event loop.
func NewRoom(id string, players [4]player.Player) *Room {
	r := &Room{
		id:         id,
		game:       game.NewGame(players),
		actionChan: make(chan Action, 512),
		stopChan:   make(chan struct{}),
	}
	r.wg.Add(1)
	go r.loop()
	return r
}

// Close gracefully terminates the room event loop.
func (r *Room) Close() {
	r.mu.Lock()
	if r.closed {
		r.mu.Unlock()
		return
	}
	r.closed = true
	close(r.stopChan)
	r.mu.Unlock()
	r.wg.Wait()
}

// ID returns the room identifier.
func (r *Room) ID() string {
	return r.id
}

func (r *Room) sendAction(act Action) (ActionResult, error) {
	r.mu.Lock()
	if r.closed {
		r.mu.Unlock()
		return ActionResult{}, ErrRoomClosed
	}
	r.mu.Unlock()

	act.Reply = make(chan ActionResult, 1)
	select {
	case <-r.stopChan:
		return ActionResult{}, ErrRoomClosed
	case r.actionChan <- act:
	}

	select {
	case <-r.stopChan:
		return ActionResult{}, ErrRoomClosed
	case res := <-act.Reply:
		return res, nil
	}
}

// SelectContract queues a contract declaration.
func (r *Room) SelectContract(pos player.Position, c contract.Contract) error {
	res, err := r.sendAction(Action{
		Type:     ActionSelectContract,
		Position: pos,
		Contract: c,
	})
	if err != nil {
		return err
	}
	return res.Err
}

// DealCards queues a card deal.
func (r *Room) DealCards(d deck.Deck) error {
	res, err := r.sendAction(Action{
		Type: ActionDealCards,
		Deck: d,
	})
	if err != nil {
		return err
	}
	return res.Err
}

// PlayCard queues a card play for trick-taking contracts.
func (r *Room) PlayCard(pos player.Position, c card.Card) error {
	res, err := r.sendAction(Action{
		Type:     ActionPlayCard,
		Position: pos,
		Card:     c,
	})
	if err != nil {
		return err
	}
	return res.Err
}

// PlayReussiteOpening queues the opening play in Réussite.
func (r *Room) PlayReussiteOpening(pos player.Position, c card.Card) error {
	res, err := r.sendAction(Action{
		Type:     ActionPlayReussiteOpening,
		Position: pos,
		Card:     c,
	})
	if err != nil {
		return err
	}
	return res.Err
}

// PlayReussiteCard queues a subsequent card play in Réussite.
func (r *Room) PlayReussiteCard(pos player.Position, c card.Card) error {
	res, err := r.sendAction(Action{
		Type:     ActionPlayReussiteCard,
		Position: pos,
		Card:     c,
	})
	if err != nil {
		return err
	}
	return res.Err
}

// PassReussite queues a pass action in Réussite.
func (r *Room) PassReussite(pos player.Position) error {
	res, err := r.sendAction(Action{
		Type:     ActionPassReussite,
		Position: pos,
	})
	if err != nil {
		return err
	}
	return res.Err
}

// GetSnapshot retrieves an immutable snapshot of the room state.
func (r *Room) GetSnapshot() (GameSnapshot, error) {
	res, err := r.sendAction(Action{
		Type: ActionGetSnapshot,
	})
	if err != nil {
		return GameSnapshot{}, err
	}
	return res.Snapshot, res.Err
}

// GetLegalPlays retrieves currently playable cards for pos.
func (r *Room) GetLegalPlays(pos player.Position) ([]card.Card, error) {
	res, err := r.sendAction(Action{
		Type:     ActionGetLegalPlays,
		Position: pos,
	})
	if err != nil {
		return nil, err
	}
	return res.LegalPlays, res.Err
}

// loop is the single-threaded event loop executing all state mutations.
func (r *Room) loop() {
	defer r.wg.Done()

	for {
		select {
		case <-r.stopChan:
			return
		case act := <-r.actionChan:
			r.handleAction(act)
		}
	}
}

func (r *Room) handleAction(act Action) {
	var res ActionResult

	switch act.Type {
	case ActionSelectContract:
		if act.Position != r.game.Announcer {
			res.Err = game.ErrInvalidAnnouncer
		} else {
			res.Err = r.game.SelectContract(act.Contract)
		}

	case ActionDealCards:
		res.Err = r.game.DealCards(act.Deck)

	case ActionPlayCard:
		res.Err = r.game.PlayCard(act.Position, act.Card)

	case ActionPlayReussiteOpening:
		res.Err = r.game.PlayReussiteOpening(act.Position, act.Card)

	case ActionPlayReussiteCard:
		res.Err = r.game.PlayReussiteCard(act.Position, act.Card)

	case ActionPassReussite:
		res.Err = r.game.PassReussite(act.Position)

	case ActionGetSnapshot:
		res.Snapshot = r.makeSnapshot()

	case ActionGetLegalPlays:
		res.LegalPlays = r.game.GetLegalPlays(act.Position)

	default:
		res.Err = fmt.Errorf("unhandled room action type: %v", act.Type)
	}

	act.Reply <- res
}

func (r *Room) makeSnapshot() GameSnapshot {
	var scores [4]int
	var handSizes [4]int
	for i := 0; i < 4; i++ {
		scores[i] = r.game.Players[i].Score
		handSizes[i] = len(r.game.Players[i].Hand)
	}

	finishers := make([]player.Position, len(r.game.ReussiteBoard.Finishers))
	copy(finishers, r.game.ReussiteBoard.Finishers)

	return GameSnapshot{
		ID:              r.id,
		Status:          r.game.Status,
		CurrentTurn:     r.game.CurrentTurn,
		Announcer:       r.game.Announcer,
		CurrentContract: r.game.CurrentContract,
		Scores:          scores,
		TricksCompleted: r.game.TricksCompleted,
		ReussiteOpened:  r.game.ReussiteBoard.IsOpened,
		ReussiteBase:    r.game.ReussiteBoard.BaseRank,
		Finishers:       finishers,
		HandSizes:       handSizes,
	}
}
