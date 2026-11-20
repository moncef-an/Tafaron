package game

import (
	"errors"
	"testing"

	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

func setupReussiteGame() *Game {
	players := [4]player.Player{
		{Position: player.North, Name: "North"},
		{Position: player.East, Name: "East"},
		{Position: player.South, Name: "South"},
		{Position: player.West, Name: "West"},
	}
	g := NewGame(players)
	g.Announcer = player.North
	_ = g.SelectContract(contract.Reussite)
	return g
}

func TestReussite_OpeningMove_AnnouncerRestriction(t *testing.T) {
	g := setupReussiteGame()
	c := card.Card{Suit: card.Coeur, Rank: card.Valet}
	g.Players[player.East].Hand = []card.Card{c}

	err := g.PlayReussiteOpening(player.East, c)
	if !errors.Is(err, ErrOnlyAnnouncerMayOpen) {
		t.Fatalf("expected ErrOnlyAnnouncerMayOpen when non-announcer opens, got %v", err)
	}
}

func TestReussite_OpeningMove_ForbiddenRanks(t *testing.T) {
	g := setupReussiteGame()

	tests := []struct {
		name string
		card card.Card
	}{
		{"Forbidden As (Ace)", card.Card{Suit: card.Coeur, Rank: card.As}},
		{"Forbidden Sept (Seven)", card.Card{Suit: card.Pique, Rank: card.Sept}},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			g.Players[player.North].Hand = []card.Card{tt.card}
			err := g.PlayReussiteOpening(player.North, tt.card)
			if !errors.Is(err, ErrForbiddenReussiteOpening) {
				t.Fatalf("expected ErrForbiddenReussiteOpening for %v, got %v", tt.card, err)
			}
		})
	}
}

func TestReussite_OpeningMove_CardNotInHand(t *testing.T) {
	g := setupReussiteGame()
	g.Players[player.North].Hand = []card.Card{
		{Suit: card.Coeur, Rank: card.Dix},
	}
	c := card.Card{Suit: card.Coeur, Rank: card.Valet}

	err := g.PlayReussiteOpening(player.North, c)
	if !errors.Is(err, ErrCardNotInHand) {
		t.Fatalf("expected ErrCardNotInHand, got %v", err)
	}
}

func TestReussite_OpeningMove_Success(t *testing.T) {
	g := setupReussiteGame()
	openingCard := card.Card{Suit: card.Carreau, Rank: card.Dix}
	g.Players[player.North].Hand = []card.Card{
		openingCard,
		{Suit: card.Coeur, Rank: card.As},
	}

	err := g.PlayReussiteOpening(player.North, openingCard)
	if err != nil {
		t.Fatalf("unexpected error on opening move: %v", err)
	}

	if !g.ReussiteBoard.IsOpened {
		t.Error("expected ReussiteBoard.IsOpened to be true")
	}
	if g.ReussiteBoard.BaseRank != card.Dix {
		t.Errorf("expected BaseRank = Dix, got %v", g.ReussiteBoard.BaseRank)
	}
	seq := g.ReussiteBoard.Suits[card.Carreau]
	if !seq.IsOpen || seq.LowRank != card.Dix || seq.HighRank != card.Dix {
		t.Errorf("expected Carreau sequence to be [Dix, Dix], got %+v", seq)
	}
	for s := card.Trefle; s <= card.Pique; s++ {
		if s == card.Carreau {
			continue
		}
		if g.ReussiteBoard.Suits[s].IsOpen {
			t.Errorf("suit %v should not be open yet", s)
		}
	}
	if g.CurrentTurn != player.East {
		t.Errorf("expected CurrentTurn to advance to East, got %v", g.CurrentTurn)
	}
	if len(g.Players[player.North].Hand) != 1 {
		t.Errorf("expected hand size 1, got %d", len(g.Players[player.North].Hand))
	}

	// Cannot open again
	err = g.PlayReussiteOpening(player.North, card.Card{Suit: card.Coeur, Rank: card.Valet})
	if !errors.Is(err, ErrReussiteAlreadyOpened) {
		t.Fatalf("expected ErrReussiteAlreadyOpened, got %v", err)
	}
}

func TestReussite_PlayCard_RequiresOpenedBoard(t *testing.T) {
	g := setupReussiteGame()
	c := card.Card{Suit: card.Coeur, Rank: card.Dix}
	g.Players[player.North].Hand = []card.Card{c}

	err := g.PlayReussiteCard(player.North, c)
	if !errors.Is(err, ErrReussiteNotOpened) {
		t.Fatalf("expected ErrReussiteNotOpened, got %v", err)
	}
}

func TestReussite_SubsequentPlay_NewSuitBase(t *testing.T) {
	g := setupReussiteGame()
	// North opens with Dix of Carreau
	openingCard := card.Card{Suit: card.Carreau, Rank: card.Dix}
	g.Players[player.North].Hand = []card.Card{openingCard}
	_ = g.PlayReussiteOpening(player.North, openingCard)

	// East plays Dix of Coeur (matches BaseRank)
	eastCard := card.Card{Suit: card.Coeur, Rank: card.Dix}
	g.Players[player.East].Hand = []card.Card{eastCard, {Suit: card.Pique, Rank: card.Sept}}

	err := g.PlayReussiteCard(player.East, eastCard)
	if err != nil {
		t.Fatalf("unexpected error playing new suit base: %v", err)
	}

	coeurSeq := g.ReussiteBoard.Suits[card.Coeur]
	if !coeurSeq.IsOpen || coeurSeq.LowRank != card.Dix || coeurSeq.HighRank != card.Dix {
		t.Errorf("expected Coeur sequence to be open at [Dix, Dix], got %+v", coeurSeq)
	}
	if g.CurrentTurn != player.South {
		t.Errorf("expected CurrentTurn to be South, got %v", g.CurrentTurn)
	}

	// South tries to play Valet of Trefle (unopened suit, not BaseRank)
	southInvalid := card.Card{Suit: card.Trefle, Rank: card.Valet}
	g.Players[player.South].Hand = []card.Card{southInvalid}
	err = g.PlayReussiteCard(player.South, southInvalid)
	if !errors.Is(err, ErrIllegalReussitePlay) {
		t.Fatalf("expected ErrIllegalReussitePlay for unopened suit with wrong rank, got %v", err)
	}
}

func TestReussite_SubsequentPlay_SequenceExtension(t *testing.T) {
	g := setupReussiteGame()
	// North opens with Dix of Carreau (BaseRank = Dix / 4)
	openingCard := card.Card{Suit: card.Carreau, Rank: card.Dix}
	g.Players[player.North].Hand = []card.Card{openingCard}
	err := g.PlayReussiteOpening(player.North, openingCard)
	if err != nil {
		t.Fatalf("unexpected error on opening: %v", err)
	}

	// East extends up with Valet of Carreau (Rank = 5)
	valetCarreau := card.Card{Suit: card.Carreau, Rank: card.Valet}
	g.Players[player.East].Hand = []card.Card{valetCarreau, {Suit: card.Pique, Rank: card.Sept}}
	err = g.PlayReussiteCard(player.East, valetCarreau)
	if err != nil {
		t.Fatalf("unexpected error extending up: %v", err)
	}
	if g.ReussiteBoard.Suits[card.Carreau].HighRank != card.Valet {
		t.Errorf("expected Carreau HighRank to be Valet, got %v", g.ReussiteBoard.Suits[card.Carreau].HighRank)
	}

	// South extends down with Neuf of Carreau (Rank = 3)
	neufCarreau := card.Card{Suit: card.Carreau, Rank: card.Neuf}
	g.Players[player.South].Hand = []card.Card{neufCarreau, {Suit: card.Pique, Rank: card.Sept}}
	err = g.PlayReussiteCard(player.South, neufCarreau)
	if err != nil {
		t.Fatalf("unexpected error extending down: %v", err)
	}
	if g.ReussiteBoard.Suits[card.Carreau].LowRank != card.Neuf {
		t.Errorf("expected Carreau LowRank to be Neuf, got %v", g.ReussiteBoard.Suits[card.Carreau].LowRank)
	}

	// West attempts illegal jump: Roi of Carreau (Rank = 7, but HighRank is 5)
	roiCarreau := card.Card{Suit: card.Carreau, Rank: card.Roi}
	g.Players[player.West].Hand = []card.Card{roiCarreau}
	err = g.PlayReussiteCard(player.West, roiCarreau)
	if !errors.Is(err, ErrIllegalReussitePlay) {
		t.Fatalf("expected ErrIllegalReussitePlay for skipped rank, got %v", err)
	}
}

func TestReussite_AceReplayRule(t *testing.T) {
	g := setupReussiteGame()
	// Setup board with Carreau extended up to Roi (Rank 7)
	g.ReussiteBoard.IsOpened = true
	g.ReussiteBoard.BaseRank = card.Valet
	g.ReussiteBoard.Suits[card.Carreau] = ReussiteSuitSequence{
		IsOpen:   true,
		LowRank:  card.Valet,
		HighRank: card.Roi,
	}
	g.CurrentTurn = player.East

	aceCarreau := card.Card{Suit: card.Carreau, Rank: card.As}
	followCard := card.Card{Suit: card.Trefle, Rank: card.Valet}
	unplayableCard := card.Card{Suit: card.Pique, Rank: card.Sept}

	g.Players[player.East].Hand = []card.Card{aceCarreau, followCard, unplayableCard}

	// East plays Ace of Carreau
	err := g.PlayReussiteCard(player.East, aceCarreau)
	if err != nil {
		t.Fatalf("unexpected error playing Ace: %v", err)
	}

	// CurrentTurn should NOT advance (Ace Replay Rule)
	if g.CurrentTurn != player.East {
		t.Fatalf("expected CurrentTurn to remain East after playing Ace, got %v", g.CurrentTurn)
	}

	// East plays followCard on their bonus turn
	err = g.PlayReussiteCard(player.East, followCard)
	if err != nil {
		t.Fatalf("unexpected error playing on bonus turn: %v", err)
	}

	// After playing non-Ace, turn advances to South
	if g.CurrentTurn != player.South {
		t.Fatalf("expected CurrentTurn to advance to South, got %v", g.CurrentTurn)
	}
}

func TestReussite_AceReplayRule_PassOnBonusTurn(t *testing.T) {
	g := setupReussiteGame()
	g.ReussiteBoard.IsOpened = true
	g.ReussiteBoard.BaseRank = card.Valet
	g.ReussiteBoard.Suits[card.Carreau] = ReussiteSuitSequence{
		IsOpen:   true,
		LowRank:  card.Valet,
		HighRank: card.Roi,
	}
	g.CurrentTurn = player.East

	aceCarreau := card.Card{Suit: card.Carreau, Rank: card.As}
	unplayableCard := card.Card{Suit: card.Pique, Rank: card.Sept}
	g.Players[player.East].Hand = []card.Card{aceCarreau, unplayableCard}

	// East plays Ace
	_ = g.PlayReussiteCard(player.East, aceCarreau)
	if g.CurrentTurn != player.East {
		t.Fatalf("expected East to retain turn, got %v", g.CurrentTurn)
	}

	// East has only unplayableCard -> can pass
	err := g.PassReussite(player.East)
	if err != nil {
		t.Fatalf("unexpected error passing on bonus turn: %v", err)
	}

	if g.CurrentTurn != player.South {
		t.Fatalf("expected CurrentTurn to advance to South after passing, got %v", g.CurrentTurn)
	}
}

func TestReussite_MandatoryPlay(t *testing.T) {
	g := setupReussiteGame()
	g.ReussiteBoard.IsOpened = true
	g.ReussiteBoard.BaseRank = card.Valet
	g.ReussiteBoard.Suits[card.Carreau] = ReussiteSuitSequence{
		IsOpen:   true,
		LowRank:  card.Valet,
		HighRank: card.Valet,
	}
	g.CurrentTurn = player.East

	// East holds a legal card (Dame of Carreau) and an unplayable card
	g.Players[player.East].Hand = []card.Card{
		{Suit: card.Carreau, Rank: card.Dame}, // Legal: HighRank + 1
		{Suit: card.Pique, Rank: card.Sept},
	}

	err := g.PassReussite(player.East)
	if !errors.Is(err, ErrMandatoryPlay) {
		t.Fatalf("expected ErrMandatoryPlay when holding legal cards, got %v", err)
	}

	// East holds only unplayable cards
	g.Players[player.East].Hand = []card.Card{
		{Suit: card.Pique, Rank: card.Sept},
	}
	err = g.PassReussite(player.East)
	if err != nil {
		t.Fatalf("expected successful pass with zero legal cards, got %v", err)
	}
	if g.CurrentTurn != player.South {
		t.Errorf("expected CurrentTurn to advance to South, got %v", g.CurrentTurn)
	}
}

func TestReussite_DealTerminationAndScoring(t *testing.T) {
	g := setupReussiteGame()
	g.ReussiteBoard.IsOpened = true
	g.ReussiteBoard.BaseRank = card.Dix
	g.ReussiteBoard.Suits[card.Coeur] = ReussiteSuitSequence{
		IsOpen:   true,
		LowRank:  card.Dix,
		HighRank: card.Roi,
	}
	g.CurrentTurn = player.North

	// North holds 1 card: Ace of Coeur
	g.Players[player.North].Hand = []card.Card{
		{Suit: card.Coeur, Rank: card.As},
	}
	// East holds 1 card: Neuf of Coeur (LowRank - 1)
	g.Players[player.East].Hand = []card.Card{
		{Suit: card.Coeur, Rank: card.Neuf},
	}
	// South and West hold unplayable cards
	g.Players[player.South].Hand = []card.Card{{Suit: card.Pique, Rank: card.Sept}}
	g.Players[player.West].Hand = []card.Card{{Suit: card.Pique, Rank: card.Sept}}

	// North plays their last card (1st finisher)
	err := g.PlayReussiteCard(player.North, card.Card{Suit: card.Coeur, Rank: card.As})
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}

	if len(g.ReussiteBoard.Finishers) != 1 || g.ReussiteBoard.Finishers[0] != player.North {
		t.Fatalf("expected North to be 1st finisher, got %v", g.ReussiteBoard.Finishers)
	}
	// North finished, so turn must advance to East even though last card was an Ace
	if g.CurrentTurn != player.East {
		t.Fatalf("expected turn to advance to East, got %v", g.CurrentTurn)
	}
	if g.Status != Playing {
		t.Fatalf("game should still be Playing after 1 finisher, got %v", g.Status)
	}

	// East plays their last card (2nd finisher)
	err = g.PlayReussiteCard(player.East, card.Card{Suit: card.Coeur, Rank: card.Neuf})
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}

	if len(g.ReussiteBoard.Finishers) != 2 || g.ReussiteBoard.Finishers[1] != player.East {
		t.Fatalf("expected East to be 2nd finisher, got %v", g.ReussiteBoard.Finishers)
	}

	// Deal ends immediately upon 2nd finisher
	if g.Status != DealFinished {
		t.Fatalf("expected DealFinished status, got %v", g.Status)
	}

	// Verify scoring: 1st = +200, 2nd = +120, others = 0. Total = +320
	if g.Players[player.North].Score != 200 {
		t.Errorf("expected North score 200, got %d", g.Players[player.North].Score)
	}
	if g.Players[player.East].Score != 120 {
		t.Errorf("expected East score 120, got %d", g.Players[player.East].Score)
	}
	if g.Players[player.South].Score != 0 {
		t.Errorf("expected South score 0, got %d", g.Players[player.South].Score)
	}
	if g.Players[player.West].Score != 0 {
		t.Errorf("expected West score 0, got %d", g.Players[player.West].Score)
	}

	total := g.Players[player.North].Score + g.Players[player.East].Score +
		g.Players[player.South].Score + g.Players[player.West].Score
	if total != 320 {
		t.Errorf("expected total deal score 320, got %d", total)
	}
}

func TestReussite_TurnRotationSkipsFinishedPlayers(t *testing.T) {
	g := setupReussiteGame()
	g.ReussiteBoard.IsOpened = true
	g.ReussiteBoard.BaseRank = card.Dix
	g.ReussiteBoard.Suits[card.Coeur] = ReussiteSuitSequence{
		IsOpen:   true,
		LowRank:  card.Dix,
		HighRank: card.Dix,
	}

	// Simulate North already finished
	g.ReussiteBoard.Finishers = []player.Position{player.North}
	g.Players[player.North].Hand = []card.Card{}

	// CurrentTurn is West, and West passes
	g.CurrentTurn = player.West
	g.Players[player.West].Hand = []card.Card{{Suit: card.Pique, Rank: card.Sept}}

	err := g.PassReussite(player.West)
	if err != nil {
		t.Fatalf("unexpected error on West pass: %v", err)
	}

	// Next turn should skip North and go directly to East
	if g.CurrentTurn != player.East {
		t.Fatalf("expected CurrentTurn to skip North and land on East, got %v", g.CurrentTurn)
	}
}
