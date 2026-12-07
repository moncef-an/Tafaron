package game

import (
	"errors"
	"testing"

	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/deck"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

func TestNewGame_InitializesInnerMapsForEveryPosition(t *testing.T) {
	g := NewGame([4]player.Player{})

	for _, pos := range allPositions {
		inner, ok := g.PlayedContracts[pos]
		if !ok || inner == nil {
			t.Fatalf("PlayedContracts[%v] must be initialized, got %v", pos, inner)
		}
	}
}

func TestGame_PlayedContracts_AreIsolatedPerAnnouncer(t *testing.T) {
	g := NewGame([4]player.Player{})

	c := contract.Contract(1)

	// Must not panic: inner maps are initialized by NewGame.
	g.PlayedContracts[player.North][c] = true

	if !g.PlayedContracts[player.North][c] {
		t.Fatalf("contract %v should be recorded for North", c)
	}

	for _, pos := range []player.Position{player.East, player.South, player.West} {
		if g.PlayedContracts[pos][c] {
			t.Errorf("contract %v leaked to %v; announcers must be independent", c, pos)
		}
		if len(g.PlayedContracts[pos]) != 0 {
			t.Errorf("PlayedContracts[%v] should be empty, got %v", pos, g.PlayedContracts[pos])
		}
	}
}

func TestGame_IsValid_NilGame(t *testing.T) {
	var g *Game
	if g.IsValid() {
		t.Error("Expected nil game to be invalid")
	}
}

func TestGame_IsValid_ValidGame(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}

	g := NewGame(players)
	g.Status = Waiting
	g.Announcer = player.North

	if !g.IsValid() {
		t.Error("Expected game to be valid, but got invalid")
	}
}

func TestGame_IsValid_InvalidStatus(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}

	g := NewGame(players)
	g.Status = GameStatus(99)
	g.Announcer = player.North

	if g.IsValid() {
		t.Error("Expected game with invalid status to be invalid")
	}
}

func TestNewGame_InitializesStatusToWaiting(t *testing.T) {
	g := NewGame([4]player.Player{})
	if g.Status != Waiting {
		t.Fatalf("expected Status to be Waiting, got %v", g.Status)
	}
}

func TestGame_IsValid_PlayingStatus_InvalidContract(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}

	g := NewGame(players)
	g.Status = Playing
	g.Announcer = player.North
	g.CurrentContract = contract.Contract(0)

	if g.IsValid() {
		t.Error("Expected game in Playing status with invalid contract to be invalid")
	}
}

func TestGame_IsValid_PlayingStatus_ValidContract(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}

	g := NewGame(players)
	g.Status = Playing
	g.Announcer = player.North
	g.CurrentContract = contract.RoiDeCoeur

	if !g.IsValid() {
		t.Error("Expected game in Playing status with valid contract (RoiDeCoeur) to be valid")
	}
}

func TestGame_IsValid_PlayerPositionMismatch(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}

	g := NewGame(players)
	g.Status = Waiting
	g.Announcer = player.North

	// Modify a player's Position field so that it mismatches their array slot index
	g.Players[1].Position = player.West

	if g.IsValid() {
		t.Error("Expected game with player position mismatch to be invalid")
	}
}

func TestGame_RemainingContracts_NoneDeclared(t *testing.T) {
	g := NewGame([4]player.Player{})
	remaining := g.RemainingContracts(player.North)
	if len(remaining) != 6 {
		t.Errorf("Expected 6 remaining contracts, got %d", len(remaining))
	}
}

func TestGame_RemainingContracts_OneDeclared(t *testing.T) {
	g := NewGame([4]player.Player{})
	g.PlayedContracts[player.North][contract.RoiDeCoeur] = true

	remaining := g.RemainingContracts(player.North)
	if len(remaining) != 5 {
		t.Errorf("Expected 5 remaining contracts, got %d", len(remaining))
	}
	for _, c := range remaining {
		if c == contract.RoiDeCoeur {
			t.Errorf("Expected RoiDeCoeur to be excluded from remaining contracts")
		}
	}
}

func TestGame_RemainingContracts_ThreeDeclared(t *testing.T) {
	g := NewGame([4]player.Player{})
	g.PlayedContracts[player.North][contract.RoiDeCoeur] = true
	g.PlayedContracts[player.North][contract.LesPlis] = true
	g.PlayedContracts[player.North][contract.LesDames] = true

	remaining := g.RemainingContracts(player.North)
	if len(remaining) != 3 {
		t.Errorf("Expected 3 remaining contracts, got %d", len(remaining))
	}
}

func TestGame_RemainingContracts_AllDeclared(t *testing.T) {
	g := NewGame([4]player.Player{})
	contracts := []contract.Contract{
		contract.RoiDeCoeur,
		contract.LesPlis,
		contract.LesDames,
		contract.LesCoeurs,
		contract.Reussite,
		contract.Salade,
	}
	for _, c := range contracts {
		g.PlayedContracts[player.North][c] = true
	}

	remaining := g.RemainingContracts(player.North)
	if len(remaining) != 0 {
		t.Errorf("Expected 0 remaining contracts, got %d", len(remaining))
	}
}

func TestGame_RemainingContracts_IndependentPerPosition(t *testing.T) {
	g := NewGame([4]player.Player{})
	g.PlayedContracts[player.North][contract.RoiDeCoeur] = true

	remainingEast := g.RemainingContracts(player.East)
	if len(remainingEast) != 6 {
		t.Errorf("Expected 6 remaining contracts for East, got %d", len(remainingEast))
	}
}

func TestGame_RemainingContracts_InvalidPosition(t *testing.T) {
	g := NewGame([4]player.Player{})
	invalidPos := player.Position(99)

	defer func() {
		if r := recover(); r != nil {
			t.Errorf("RemainingContracts panicked on invalid position: %v", r)
		}
	}()

	remaining := g.RemainingContracts(invalidPos)
	if len(remaining) != 0 {
		t.Errorf("Expected empty contracts for invalid position, got %d", len(remaining))
	}
}

func TestGame_SelectContract_NilGame(t *testing.T) {
	var g *Game
	err := g.SelectContract(contract.RoiDeCoeur)
	if err == nil {
		t.Error("Expected error for nil game, got nil")
	}
}

func TestGame_SelectContract_InvalidStatusPlaying(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}
	g := NewGame(players)
	g.Status = Playing
	g.Announcer = player.North

	err := g.SelectContract(contract.RoiDeCoeur)
	if err == nil {
		t.Error("Expected error when selecting contract in Playing status, got nil")
	}
}

func TestGame_SelectContract_InvalidStatusFinished(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}
	g := NewGame(players)
	g.Status = Finished
	g.Announcer = player.North

	err := g.SelectContract(contract.RoiDeCoeur)
	if err == nil {
		t.Error("Expected error when selecting contract in Finished status, got nil")
	}
}

func TestGame_SelectContract_InvalidContract(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}
	g := NewGame(players)
	g.Status = Waiting
	g.Announcer = player.North

	invalidContract := contract.Contract(99)
	err := g.SelectContract(invalidContract)
	if err == nil {
		t.Error("Expected error for invalid contract, got nil")
	}
}

func TestGame_SelectContract_AlreadyPlayed(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}
	g := NewGame(players)
	g.Status = Waiting
	g.Announcer = player.North
	g.PlayedContracts[player.North][contract.RoiDeCoeur] = true

	err := g.SelectContract(contract.RoiDeCoeur)
	if err == nil {
		t.Error("Expected error when selecting an already played contract, got nil")
	}
}

func TestGame_SelectContract_SuccessAndAtomicity(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}
	g := NewGame(players)
	g.Status = Waiting
	g.Announcer = player.North

	err := g.SelectContract(contract.Contract(99))
	if err == nil {
		t.Fatal("Expected error for invalid contract")
	}
	if g.Status != Waiting {
		t.Errorf("Expected status to remain Waiting after failed selection, got %v", g.Status)
	}
	if g.CurrentContract != 0 {
		t.Errorf("Expected CurrentContract to remain empty/zero, got %v", g.CurrentContract)
	}
	if g.PlayedContracts[player.North][contract.RoiDeCoeur] {
		t.Error("Expected PlayedContracts not to record anything on failure")
	}

	err = g.SelectContract(contract.RoiDeCoeur)
	if err != nil {
		t.Fatalf("Expected successful contract selection, got error: %v", err)
	}

	if g.Status != Playing {
		t.Errorf("Expected Status to become Playing, got %v", g.Status)
	}
	if g.CurrentContract != contract.RoiDeCoeur {
		t.Errorf("Expected CurrentContract to be RoiDeCoeur, got %v", g.CurrentContract)
	}
	if !g.PlayedContracts[player.North][contract.RoiDeCoeur] {
		t.Error("Expected contract to be recorded in PlayedContracts for North")
	}
}

func TestGame_SelectContract_InvalidAnnouncer(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}
	g := NewGame(players)
	g.Status = Waiting
	g.Announcer = player.Position(99)

	err := g.SelectContract(contract.RoiDeCoeur)
	if err == nil {
		t.Fatal("Expected error for invalid announcer position, got nil")
	}
	if !errors.Is(err, ErrInvalidAnnouncer) {
		t.Errorf("Expected ErrInvalidAnnouncer, got %v", err)
	}
	if g.Status != Waiting {
		t.Errorf("Expected status to remain Waiting, got %v", g.Status)
	}
	if g.CurrentContract != 0 {
		t.Errorf("Expected CurrentContract to remain empty/zero, got %v", g.CurrentContract)
	}
	for _, pos := range allPositions {
		if len(g.PlayedContracts[pos]) != 0 {
			t.Errorf("Expected PlayedContracts for %v to remain empty, got %v", pos, g.PlayedContracts[pos])
		}
	}
}

func TestGame_SelectContract_AnnouncerIndependence(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "Player 1"},
		{Position: player.East, Name: "Player 2"},
		{Position: player.South, Name: "Player 3"},
		{Position: player.West, Name: "Player 4"},
	}
	g := NewGame(players)
	g.Status = Waiting
	g.Announcer = player.North

	// Mark contract as played for East only
	g.PlayedContracts[player.East][contract.RoiDeCoeur] = true

	// North should still be able to select that same contract
	err := g.SelectContract(contract.RoiDeCoeur)
	if err != nil {
		t.Fatalf("Expected North to successfully select contract played by East, got error: %v", err)
	}
	if g.Status != Playing {
		t.Errorf("Expected Status to become Playing, got %v", g.Status)
	}
	if g.CurrentContract != contract.RoiDeCoeur {
		t.Errorf("Expected CurrentContract to be RoiDeCoeur, got %v", g.CurrentContract)
	}
	if !g.PlayedContracts[player.North][contract.RoiDeCoeur] {
		t.Error("Expected contract to be recorded in PlayedContracts for North")
	}
	if !g.PlayedContracts[player.East][contract.RoiDeCoeur] {
		t.Error("Expected contract to remain recorded in PlayedContracts for East")
	}
}

func TestDealCards_DefaultShuffledDeck(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "P1"},
		{Position: player.East, Name: "P2"},
		{Position: player.South, Name: "P3"},
		{Position: player.West, Name: "P4"},
	}
	g := NewGame(players)
	g.Announcer = player.North

	err := g.DealCards(nil)
	if err != nil {
		t.Fatalf("unexpected error from DealCards(nil): %v", err)
	}

	seen := make(map[card.Card]bool)
	totalCards := 0
	for i, p := range g.Players {
		if len(p.Hand) != 8 {
			t.Errorf("expected player %d to have 8 cards, got %d", i, len(p.Hand))
		}
		for _, c := range p.Hand {
			if seen[c] {
				t.Errorf("duplicate card found across hands: %v", c)
			}
			seen[c] = true
			totalCards++
		}
	}

	if totalCards != 32 {
		t.Errorf("expected 32 cards dealt in total, got %d", totalCards)
	}
}

func TestDealCards_DeterministicDeck(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "P1"},
		{Position: player.East, Name: "P2"},
		{Position: player.South, Name: "P3"},
		{Position: player.West, Name: "P4"},
	}
	g := NewGame(players)
	g.Announcer = player.North

	d := deck.NewDeck()
	err := g.DealCards(d)
	if err != nil {
		t.Fatalf("unexpected error from DealCards(d): %v", err)
	}

	// Hand 0 should contain the first 8 cards of d
	for j := 0; j < 8; j++ {
		if g.Players[0].Hand[j] != d[j] {
			t.Errorf("hand 0 card %d = %v, want %v", j, g.Players[0].Hand[j], d[j])
		}
	}
}

func TestDealCards_SliceIndependence(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "P1"},
		{Position: player.East, Name: "P2"},
		{Position: player.South, Name: "P3"},
		{Position: player.West, Name: "P4"},
	}
	g := NewGame(players)
	g.Announcer = player.North

	d := deck.NewDeck()
	err := g.DealCards(d)
	if err != nil {
		t.Fatalf("unexpected error from DealCards(d): %v", err)
	}

	// Mutate player 0's hand
	origCard := g.Players[0].Hand[0]
	g.Players[0].Hand[0] = card.Card{Suit: card.Suit(99), Rank: card.Rank(99)}

	// Ensure source deck is untouched
	if d[0] != origCard {
		t.Errorf("source deck was mutated, slice aliased")
	}
	// Ensure other players are untouched
	if g.Players[1].Hand[0] == g.Players[0].Hand[0] {
		t.Errorf("player 1 hand was affected by player 0 mutation")
	}
}

func TestDealCards_CurrentTurnInitialization(t *testing.T) {
	// Case A: DealCards in Waiting, then SelectContract
	players := [4]player.Player{
		{Position: player.North, Name: "P1"},
		{Position: player.East, Name: "P2"},
		{Position: player.South, Name: "P3"},
		{Position: player.West, Name: "P4"},
	}
	g := NewGame(players)
	g.Announcer = player.East

	if err := g.DealCards(nil); err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if err := g.SelectContract(contract.RoiDeCoeur); err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if g.CurrentTurn != player.East {
		t.Errorf("expected CurrentTurn = East, got %v", g.CurrentTurn)
	}

	// Case B: SelectContract first, then DealCards
	g2 := NewGame(players)
	g2.Announcer = player.South
	if err := g2.SelectContract(contract.RoiDeCoeur); err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if err := g2.DealCards(nil); err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if g2.CurrentTurn != player.South {
		t.Errorf("expected CurrentTurn = South, got %v", g2.CurrentTurn)
	}
}

func TestDealCards_Errors(t *testing.T) {
	var nilGame *Game
	if err := nilGame.DealCards(nil); !errors.Is(err, ErrNilGame) {
		t.Errorf("expected ErrNilGame, got %v", err)
	}

	players := [4]player.Player{
		{Position: player.North, Name: "P1"},
		{Position: player.East, Name: "P2"},
		{Position: player.South, Name: "P3"},
		{Position: player.West, Name: "P4"},
	}
	g := NewGame(players)
	g.Status = Finished
	if err := g.DealCards(nil); !errors.Is(err, ErrGameFinished) {
		t.Errorf("expected ErrGameFinished, got %v", err)
	}

	g2 := NewGame(players)
	invalidDeck := deck.Deck{card.Card{Suit: card.Coeur, Rank: card.Roi}}
	if err := g2.DealCards(invalidDeck); !errors.Is(err, ErrInvalidDeck) {
		t.Errorf("expected ErrInvalidDeck, got %v", err)
	}

	g3 := NewGame(players)
	if err := g3.DealCards(nil); err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	// Dealing again without resetting must fail
	if err := g3.DealCards(nil); !errors.Is(err, ErrDealAlreadyDealt) {
		t.Errorf("expected ErrDealAlreadyDealt, got %v", err)
	}
}

func TestDetermineFirstAnnouncer(t *testing.T) {
	d := deck.NewDeck()
	hands, err := d.Deal()
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}

	// Find which hand initially holds the King of Hearts in standard deck order
	kingOfHearts := card.Card{Suit: card.Coeur, Rank: card.Roi}
	initialHolder := -1
	for i, h := range hands {
		if h.Contains(kingOfHearts) {
			initialHolder = i
			break
		}
	}
	if initialHolder == -1 {
		t.Fatal("King of Hearts not found in standard deck deal")
	}

	firstAnnouncer, err := DetermineFirstAnnouncer(hands)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	expectedAnnouncer := player.NextPosition(allPositions[initialHolder])
	if firstAnnouncer != expectedAnnouncer {
		t.Errorf("expected announcer %v, got %v", expectedAnnouncer, firstAnnouncer)
	}

	// Test all 4 positions systematically
	for _, pos := range allPositions {
		var customHands [4]deck.Hand
		cardCounter := 0
		for i := 0; i < 4; i++ {
			customHands[i] = make(deck.Hand, 8)
			for j := 0; j < 8; j++ {
				c := d[cardCounter]
				cardCounter++
				if c == kingOfHearts {
					c = d[31]
				}
				customHands[i][j] = c
			}
		}
		// Place King of Hearts in the hand corresponding to pos
		customHands[int(pos)][0] = kingOfHearts

		announcer, err := DetermineFirstAnnouncer(customHands)
		if err != nil {
			t.Fatalf("pos %v: unexpected error: %v", pos, err)
		}
		expected := player.NextPosition(pos)
		if announcer != expected {
			t.Errorf("for King of Hearts at %v: expected announcer %v, got %v", pos, expected, announcer)
		}
	}

	// Test error when King of Hearts is missing
	var noKingHands [4]deck.Hand
	for i := 0; i < 4; i++ {
		noKingHands[i] = make(deck.Hand, 8)
		for j := 0; j < 8; j++ {
			noKingHands[i][j] = card.Card{Suit: card.Trefle, Rank: card.Sept}
		}
	}
	_, err = DetermineFirstAnnouncer(noKingHands)
	if err == nil {
		t.Error("expected error when King of Hearts is missing, got nil")
	}

	// Test error when duplicate King of Hearts
	dupKingHands := noKingHands
	dupKingHands[0][0] = kingOfHearts
	dupKingHands[1][0] = kingOfHearts
	_, err = DetermineFirstAnnouncer(dupKingHands)
	if err == nil {
		t.Error("expected error when King of Hearts is duplicated, got nil")
	}

	// Test error when hand size is invalid (!= 8)
	shortHands := [4]deck.Hand{
		{kingOfHearts},
		noKingHands[1],
		noKingHands[2],
		noKingHands[3],
	}
	_, err = DetermineFirstAnnouncer(shortHands)
	if err == nil {
		t.Error("expected error when hands have invalid lengths, got nil")
	}
}

func TestGame_GetLegalPlays(t *testing.T) {
	players := [4]player.Player{
		{Position: player.North, Name: "North"},
		{Position: player.East, Name: "East"},
		{Position: player.South, Name: "South"},
		{Position: player.West, Name: "West"},
	}
	g := NewGame(players)
	g.Announcer = player.North
	_ = g.SelectContract(contract.RoiDeCoeur)

	// Leading any card (including Hearts) is allowed across RoiDeCoeur, LesCoeurs, Salade even with mixed hand
	for _, c := range []contract.Contract{contract.RoiDeCoeur, contract.LesCoeurs, contract.Salade} {
		g.Status = Waiting
		g.CurrentContract = 0
		g.PlayedContracts[player.North][c] = false
		if err := g.SelectContract(c); err != nil {
			t.Fatalf("SelectContract(%v) failed: %v", c, err)
		}
		g.Players[player.North].Hand = []card.Card{
			{Suit: card.Coeur, Rank: card.Roi},
			{Suit: card.Pique, Rank: card.As},
		}
		plays := g.GetLegalPlays(player.North)
		if len(plays) != 2 {
			t.Fatalf("%v: expected all 2 cards (including Heart) playable on lead, got %v", c, plays)
		}
	}

	// Must follow suit when following
	g.CurrentTrick = Trick{
		Leader:     player.North,
		LeadSuit:   card.Carreau,
		CardsCount: 1,
	}
	g.CurrentTurn = player.East
	g.Players[player.East].Hand = []card.Card{
		{Suit: card.Carreau, Rank: card.Sept},
		{Suit: card.Pique, Rank: card.As},
	}
	plays := g.GetLegalPlays(player.East)
	if len(plays) != 1 || plays[0].Suit != card.Carreau {
		t.Fatalf("expected only Carreau playable when following Carreau, got %v", plays)
	}

	// Void in lead suit: can play any card
	g.Players[player.East].Hand = []card.Card{
		{Suit: card.Coeur, Rank: card.Roi},
		{Suit: card.Pique, Rank: card.As},
	}
	plays = g.GetLegalPlays(player.East)
	if len(plays) != 2 {
		t.Fatalf("expected all cards playable when void, got %v", plays)
	}
}
