package game

import (
	"errors"
	"fmt"

	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/deck"
	"github.com/moncef-an/Tafaron/internal/game/player"
	"github.com/moncef-an/Tafaron/internal/game/scoring"
)

var (
	ErrNilGame          = errors.New("game is nil")
	ErrInvalidStatus    = errors.New("game status must be Waiting to select a contract")
	ErrInvalidAnnouncer = errors.New("invalid announcer position")
	ErrInvalidContract  = errors.New("contract is invalid")
	ErrContractPlayed   = errors.New("contract has already been played by this announcer")
	ErrDealAlreadyDealt = errors.New("cards already dealt for current deal")
	ErrInvalidDeck      = errors.New("deck must contain 32 cards")
	ErrGameFinished     = errors.New("game is already finished")
)

type Game struct {
	Players   [4]player.Player
	Announcer player.Position

	// CurrentTurn is the position of the player whose turn it is to act.
	CurrentTurn player.Position

	// CurrentContract is the contract currently being played.
	CurrentContract contract.Contract

	// Status is the state of the match.
	Status GameStatus

	// PlayedContracts tracks, independently for each player position,
	// which contracts that player has already announced.
	PlayedContracts map[player.Position]map[contract.Contract]bool

	// CurrentTrick tracks the 4-card sequence in progress.
	CurrentTrick Trick

	// TricksCompleted tracks the number of tricks completed in the current deal (0..8).
	TricksCompleted int

	// HeartsBroken tracks whether a Heart has already been played in the current deal.
	HeartsBroken bool

	// DealStats accumulates scoring metrics across tricks.
	DealStats DealStats

	// ReussiteBoard tracks the domino layout and finishers for Réussite.
	ReussiteBoard ReussiteBoard
}

// allPositions lists the four seats of the table.
var allPositions = [4]player.Position{
	player.North,
	player.East,
	player.South,
	player.West,
}

// NewGame returns a Game whose PlayedContracts map is fully initialized:
// every player position gets its own empty inner map, so writing to
// g.PlayedContracts[pos][c] never panics with "assignment to entry in nil map".
func NewGame(players [4]player.Player) *Game {
	played := make(map[player.Position]map[contract.Contract]bool, len(allPositions))
	for _, pos := range allPositions {
		played[pos] = make(map[contract.Contract]bool)
	}

	return &Game{
		Players:         players,
		Status:          Waiting,
		PlayedContracts: played,
		DealStats:       NewDealStats(),
		ReussiteBoard:   NewReussiteBoard(),
	}
}

func (g *Game) IsValid() bool {
	if g == nil {
		return false
	}
	if !g.Status.IsValid() {
		return false
	}
	if !g.Announcer.IsValid() {
		return false
	}
	for i, p := range g.Players {
		if p.Position != allPositions[i] {
			return false
		}
	}
	if g.Status == Playing && !g.CurrentContract.IsValid() {
		return false
	}
	return true
}

func (g *Game) RemainingContracts(pos player.Position) []contract.Contract {
	if g == nil || !pos.IsValid() {
		return nil
	}

	allContracts := []contract.Contract{
		contract.RoiDeCoeur,
		contract.LesPlis,
		contract.LesDames,
		contract.LesCoeurs,
		contract.Reussite,
		contract.Salade,
	}

	playedMap := g.PlayedContracts[pos]
	var remaining []contract.Contract

	for _, c := range allContracts {
		if playedMap == nil || !playedMap[c] {
			remaining = append(remaining, c)
		}
	}

	return remaining
}

func (g *Game) SelectContract(c contract.Contract) error {
	if g == nil {
		return ErrNilGame
	}
	if g.Status != Waiting {
		return ErrInvalidStatus
	}
	if !g.Announcer.IsValid() {
		return ErrInvalidAnnouncer
	}
	if !c.IsValid() {
		return ErrInvalidContract
	}
	if g.PlayedContracts != nil && g.PlayedContracts[g.Announcer][c] {
		return ErrContractPlayed
	}

	if g.PlayedContracts == nil {
		g.PlayedContracts = make(map[player.Position]map[contract.Contract]bool)
	}
	if g.PlayedContracts[g.Announcer] == nil {
		g.PlayedContracts[g.Announcer] = make(map[contract.Contract]bool)
	}
	g.PlayedContracts[g.Announcer][c] = true
	g.CurrentContract = c
	g.Status = Playing
	g.CurrentTurn = g.Announcer
	g.CurrentTrick = Trick{}
	g.TricksCompleted = 0
	g.HeartsBroken = false
	g.DealStats = NewDealStats()
	g.ReussiteBoard = NewReussiteBoard()

	return nil
}

// DealCards distributes 8 cards to each player's hand.
// If d is nil or empty, a fresh 32-card deck is created and shuffled.
// If a non-empty deck is provided, it must contain exactly 32 cards.
// If cards have already been dealt for this deal, ErrDealAlreadyDealt is returned.
// When called in Playing status, CurrentTurn is initialized to the Announcer.
func (g *Game) DealCards(d deck.Deck) error {
	if g == nil {
		return ErrNilGame
	}
	if g.Status == Finished {
		return ErrGameFinished
	}
	for _, p := range g.Players {
		if len(p.Hand) > 0 {
			return ErrDealAlreadyDealt
		}
	}

	if len(d) == 0 {
		d = deck.NewDeck()
		d.Shuffle()
	} else if len(d) != 32 {
		return ErrInvalidDeck
	}

	hands, err := d.Deal()
	if err != nil {
		return err
	}

	for i := 0; i < len(g.Players); i++ {
		g.Players[i].Hand = hands[i]
	}

	if g.Status == Playing {
		g.CurrentTurn = g.Announcer
	}

	return nil
}

// GetLegalPlays returns all cards from the hand of the player at pos that can legally be played.
func (g *Game) GetLegalPlays(pos player.Position) []card.Card {
	if g == nil || g.Status != Playing || !pos.IsValid() || pos != g.CurrentTurn {
		return nil
	}
	hand := g.Players[pos].Hand
	if len(hand) == 0 {
		return nil
	}

	if g.CurrentContract == contract.Reussite {
		var legal []card.Card
		if !g.ReussiteBoard.IsOpened {
			if pos == g.Announcer {
				for _, c := range hand {
					if c.Rank != card.As && c.Rank != card.Sept {
						legal = append(legal, c)
					}
				}
			}
			return legal
		}
		for _, c := range hand {
			if g.ReussiteBoard.IsLegalPlay(c) {
				legal = append(legal, c)
			}
		}
		return legal
	}

	// Trick-taking contracts
	var legal []card.Card
	if g.CurrentTrick.CardsCount == 0 {
		heartRestricted := !g.canLeadHeart(hand)
		for _, c := range hand {
			if heartRestricted && c.Suit == card.Coeur {
				continue
			}
			legal = append(legal, c)
		}
		return legal
	}

	// Following card in trick
	leadSuit := g.CurrentTrick.LeadSuit
	if hand.HasSuit(leadSuit) {
		for _, c := range hand {
			if c.Suit == leadSuit {
				legal = append(legal, c)
			}
		}
	} else {
		legal = append(legal, hand...)
	}

	return legal
}

// PlayCard executes a card play for player pos in trick-taking contracts.
func (g *Game) PlayCard(pos player.Position, c card.Card) error {
	if g == nil {
		return ErrNilGame
	}
	if g.Status != Playing {
		return ErrInvalidStatus
	}
	if g.CurrentContract == contract.Reussite {
		return ErrInvalidContractForTrick
	}
	if !pos.IsValid() {
		return ErrInvalidAnnouncer
	}
	if pos != g.CurrentTurn {
		return ErrNotPlayerTurn
	}

	playerIdx := int(pos)
	hand := g.Players[playerIdx].Hand
	if !hand.Contains(c) {
		return ErrCardNotInHand
	}

	// Lead Card (Trick Card 0)
	if g.CurrentTrick.CardsCount == 0 {
		if c.Suit == card.Coeur && !g.canLeadHeart(hand) {
			return ErrHeartLeadForbidden
		}
		g.CurrentTrick.Leader = pos
		g.CurrentTrick.LeadSuit = c.Suit
	} else {
		// Following Cards (Trick Cards 1, 2, 3)
		if c.Suit != g.CurrentTrick.LeadSuit && hand.HasSuit(g.CurrentTrick.LeadSuit) {
			return ErrMustFollowSuit
		}
	}

	// Remove card from player hand
	newHand, ok := hand.RemoveCard(c)
	if !ok {
		return ErrCardNotInHand
	}
	g.Players[playerIdx].Hand = newHand

	// Append to CurrentTrick
	if c.Suit == card.Coeur {
		g.HeartsBroken = true
	}
	g.CurrentTrick.Cards[g.CurrentTrick.CardsCount] = PlayedCard{
		Position: pos,
		Card:     c,
	}
	g.CurrentTrick.CardsCount++

	// Incomplete trick: advance turn counter-clockwise
	if g.CurrentTrick.CardsCount < 4 {
		g.CurrentTurn = player.NextPosition(pos)
		return nil
	}

	// Trick Resolution (When CardsCount == 4)
	winner := g.resolveTrickWinner()
	g.updateDealStatsForTrick(winner)

	g.CurrentTrick = Trick{}
	g.CurrentTurn = winner
	g.TricksCompleted++

	// Deal Scoring: end immediately in RoiDeCoeur once R♥ is taken,
	// or after all 8 tricks in other trick-taking contracts.
	kingTakenInRoiDeCoeur := g.CurrentContract == contract.RoiDeCoeur &&
		g.DealStats.KingOfHeartsTaker[winner] > 0
	if g.TricksCompleted == 8 || kingTakenInRoiDeCoeur {
		if err := g.finalizeTrickDealScore(); err != nil {
			return err
		}
		g.Status = DealFinished
	}

	return nil
}

func (g *Game) canLeadHeart(hand deck.Hand) bool {
	if !isHeartLeadRestricted(g.CurrentContract) {
		return true
	}
	if g.HeartsBroken || hand.HasOnlySuit(card.Coeur) {
		return true
	}
	for _, count := range g.DealStats.HeartsWon {
		if count > 0 {
			return true
		}
	}
	return false
}

func isHeartLeadRestricted(c contract.Contract) bool {
	return c == contract.RoiDeCoeur || c == contract.LesCoeurs || c == contract.Salade
}

func (g *Game) resolveTrickWinner() player.Position {
	leadSuit := g.CurrentTrick.LeadSuit
	winner := g.CurrentTrick.Cards[0].Position
	bestRank := g.CurrentTrick.Cards[0].Card.Rank

	for i := 1; i < 4; i++ {
		pc := g.CurrentTrick.Cards[i]
		if pc.Card.Suit == leadSuit && pc.Card.Rank > bestRank {
			bestRank = pc.Card.Rank
			winner = pc.Position
		}
	}

	return winner
}

func (g *Game) updateDealStatsForTrick(winner player.Position) {
	g.DealStats.TricksWon[winner]++
	for _, pc := range g.CurrentTrick.Cards {
		if pc.Card.Suit == card.Coeur {
			g.HeartsBroken = true
			g.DealStats.HeartsWon[winner]++
			if pc.Card.Rank == card.Roi {
				g.DealStats.KingOfHeartsTaker[winner]++
			}
		}
		if pc.Card.Rank == card.Dame {
			g.DealStats.QueensWon[winner]++
		}
	}
}

func (g *Game) finalizeTrickDealScore() error {
	var scoreRes scoring.ScoreRes
	var err error

	if g.CurrentContract == contract.Salade {
		saladeStats := scoring.SaladeStats{
			Tricks:       g.DealStats.TricksWon,
			KingOfHearts: g.DealStats.KingOfHeartsTaker,
			Queens:       g.DealStats.QueensWon,
			Hearts:       g.DealStats.HeartsWon,
		}
		scoreRes, err = scoring.CalculateSaladeScore(saladeStats)
	} else {
		var stats map[player.Position]int
		switch g.CurrentContract {
		case contract.RoiDeCoeur:
			stats = g.DealStats.KingOfHeartsTaker
		case contract.LesPlis:
			stats = g.DealStats.TricksWon
		case contract.LesDames:
			stats = g.DealStats.QueensWon
		case contract.LesCoeurs:
			stats = g.DealStats.HeartsWon
		default:
			return fmt.Errorf("unsupported contract for trick scoring: %v", g.CurrentContract)
		}
		scoreRes, err = scoring.CalculateScore(g.CurrentContract, stats)
	}

	if err != nil {
		return fmt.Errorf("calculate deal score: %w", err)
	}

	for i := range g.Players {
		pos := g.Players[i].Position
		g.Players[i].Score += scoreRes[pos]
	}

	return nil
}

// DetermineFirstAnnouncer determines the starting announcer for a match
// based on the King of Hearts rule:
// The player dealt the King of Hearts is the shuffler (last announcer),
// and the first announcer is the player immediately following the shuffler
// in turn order (player.NextPosition(shuffler)).
func DetermineFirstAnnouncer(hands [4]deck.Hand) (player.Position, error) {
	kingOfHearts := card.Card{Suit: card.Coeur, Rank: card.Roi}
	foundCount := 0
	var shuffler player.Position

	for i, h := range hands {
		if len(h) != 8 {
			return player.North, errors.New("each player hand must contain exactly 8 cards")
		}
		for _, c := range h {
			if c == kingOfHearts {
				foundCount++
				shuffler = allPositions[i]
			}
		}
	}

	if foundCount != 1 {
		return player.North, errors.New("hands must contain exactly one King of Hearts")
	}

	return player.NextPosition(shuffler), nil
}
