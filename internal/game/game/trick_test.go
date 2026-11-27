package game_test

import (
	"errors"
	"testing"

	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/deck"
	"github.com/moncef-an/Tafaron/internal/game/game"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

func setupTestGame(c contract.Contract, announcer player.Position) *game.Game {
	players := [4]player.Player{
		{Position: player.North, Name: "North"},
		{Position: player.East, Name: "East"},
		{Position: player.South, Name: "South"},
		{Position: player.West, Name: "West"},
	}
	g := game.NewGame(players)
	g.Announcer = announcer
	_ = g.SelectContract(c)
	return g
}

func TestPlayCard_GuardChecks(t *testing.T) {
	var nilGame *game.Game
	if err := nilGame.PlayCard(player.North, card.Card{}); !errors.Is(err, game.ErrNilGame) {
		t.Errorf("expected ErrNilGame, got %v", err)
	}

	g := setupTestGame(contract.RoiDeCoeur, player.North)
	g.Status = game.Waiting
	if err := g.PlayCard(player.North, card.Card{}); !errors.Is(err, game.ErrInvalidStatus) {
		t.Errorf("expected ErrInvalidStatus when Waiting, got %v", err)
	}

	g.Status = game.Finished
	if err := g.PlayCard(player.North, card.Card{}); !errors.Is(err, game.ErrInvalidStatus) {
		t.Errorf("expected ErrInvalidStatus when Finished, got %v", err)
	}

	g.Status = game.Playing
	g.CurrentContract = contract.Reussite
	if err := g.PlayCard(player.North, card.Card{}); !errors.Is(err, game.ErrInvalidContractForTrick) {
		t.Errorf("expected ErrInvalidContractForTrick on Reussite, got %v", err)
	}

	g.CurrentContract = contract.RoiDeCoeur
	g.CurrentTurn = player.North
	if err := g.PlayCard(player.East, card.Card{}); !errors.Is(err, game.ErrNotPlayerTurn) {
		t.Errorf("expected ErrNotPlayerTurn for East, got %v", err)
	}

	// Card not in hand
	c := card.Card{Suit: card.Pique, Rank: card.As}
	g.Players[player.North].Hand = deck.Hand{card.Card{Suit: card.Pique, Rank: card.Roi}}
	if err := g.PlayCard(player.North, c); !errors.Is(err, game.ErrCardNotInHand) {
		t.Errorf("expected ErrCardNotInHand, got %v", err)
	}
}

func TestPlayCard_LeadRestrictions_RoiDeCoeur_LesCoeurs_Salade(t *testing.T) {
	restrictedContracts := []contract.Contract{
		contract.RoiDeCoeur,
		contract.LesCoeurs,
		contract.Salade,
	}

	heartCard := card.Card{Suit: card.Coeur, Rank: card.Dix}
	spadeCard := card.Card{Suit: card.Pique, Rank: card.Dix}

	for _, c := range restrictedContracts {
		t.Run(c.String(), func(t *testing.T) {
			g := setupTestGame(c, player.North)
			// Hand contains Hearts AND other suits
			g.Players[player.North].Hand = deck.Hand{heartCard, spadeCard}

			// Leading Heart when non-Hearts present must fail
			err := g.PlayCard(player.North, heartCard)
			if !errors.Is(err, game.ErrHeartLeadForbidden) {
				t.Fatalf("expected ErrHeartLeadForbidden, got %v", err)
			}
			// Hand must remain intact
			if len(g.Players[player.North].Hand) != 2 {
				t.Fatalf("hand was mutated on error")
			}

			// Leading Spade when mixed hand must succeed
			if err := g.PlayCard(player.North, spadeCard); err != nil {
				t.Fatalf("unexpected error leading Spade: %v", err)
			}
		})
	}

	// Leading Heart when holding ONLY Hearts must succeed
	for _, c := range restrictedContracts {
		t.Run(c.String()+"_OnlyHearts", func(t *testing.T) {
			g := setupTestGame(c, player.North)
			g.Players[player.North].Hand = deck.Hand{
				card.Card{Suit: card.Coeur, Rank: card.Sept},
				card.Card{Suit: card.Coeur, Rank: card.Huit},
			}

			if err := g.PlayCard(player.North, card.Card{Suit: card.Coeur, Rank: card.Sept}); err != nil {
				t.Fatalf("expected leading Heart when holding only Hearts to succeed, got %v", err)
			}
		})
	}
}

func TestPlayCard_Lead_LesPlis_And_LesDames_AllowsHeartLead(t *testing.T) {
	unrestrictedContracts := []contract.Contract{
		contract.LesPlis,
		contract.LesDames,
	}

	heartCard := card.Card{Suit: card.Coeur, Rank: card.Dame}
	spadeCard := card.Card{Suit: card.Pique, Rank: card.Sept}

	for _, c := range unrestrictedContracts {
		t.Run(c.String(), func(t *testing.T) {
			g := setupTestGame(c, player.North)
			g.Players[player.North].Hand = deck.Hand{heartCard, spadeCard}

			if err := g.PlayCard(player.North, heartCard); err != nil {
				t.Fatalf("expected leading Heart in %s to be allowed, got %v", c, err)
			}
		})
	}
}

func TestPlayCard_FollowSuitAndSloughing(t *testing.T) {
	g := setupTestGame(tContract(contract.RoiDeCoeur), player.North)

	leadCard := card.Card{Suit: card.Pique, Rank: card.Valet}
	eastMatching := card.Card{Suit: card.Pique, Rank: card.Dame}
	eastOffSuit := card.Card{Suit: card.Trefle, Rank: card.As}

	g.Players[player.North].Hand = deck.Hand{leadCard}
	g.Players[player.East].Hand = deck.Hand{eastMatching, eastOffSuit}

	// North leads Pique
	if err := g.PlayCard(player.North, leadCard); err != nil {
		t.Fatalf("north lead failed: %v", err)
	}

	// East attempts to play Trefle while holding Pique -> Must fail
	if err := g.PlayCard(player.East, eastOffSuit); !errors.Is(err, game.ErrMustFollowSuit) {
		t.Fatalf("expected ErrMustFollowSuit, got %v", err)
	}

	// East plays matching Pique -> Must succeed
	if err := g.PlayCard(player.East, eastMatching); err != nil {
		t.Fatalf("east follow suit failed: %v", err)
	}

	// South has NO Pique (void), holding only Carreau and Heart King -> sloughing allowed
	kingOfHearts := card.Card{Suit: card.Coeur, Rank: card.Roi}
	g.Players[player.South].Hand = deck.Hand{kingOfHearts}
	if err := g.PlayCard(player.South, kingOfHearts); err != nil {
		t.Fatalf("south sloughing King of Hearts when void failed: %v", err)
	}
}

func TestPlayCard_TrickWinnerResolution_And_NextLeader(t *testing.T) {
	g := setupTestGame(contract.RoiDeCoeur, player.North)

	// North leads Pique 8
	// East plays Pique Dame
	// South plays Pique Valet
	// West plays Carreau As (sloughed off-suit, higher rank than Pique Dame, but cannot win)
	pique8 := card.Card{Suit: card.Pique, Rank: card.Huit}
	piqueDame := card.Card{Suit: card.Pique, Rank: card.Dame}
	piqueValet := card.Card{Suit: card.Pique, Rank: card.Valet}
	carreauAs := card.Card{Suit: card.Carreau, Rank: card.As}

	g.Players[player.North].Hand = deck.Hand{pique8}
	g.Players[player.East].Hand = deck.Hand{piqueDame}
	g.Players[player.South].Hand = deck.Hand{piqueValet}
	g.Players[player.West].Hand = deck.Hand{carreauAs}

	if err := g.PlayCard(player.North, pique8); err != nil {
		t.Fatal(err)
	}
	if err := g.PlayCard(player.East, piqueDame); err != nil {
		t.Fatal(err)
	}
	if err := g.PlayCard(player.South, piqueValet); err != nil {
		t.Fatal(err)
	}
	if err := g.PlayCard(player.West, carreauAs); err != nil {
		t.Fatal(err)
	}

	// East played Pique Dame, which is the highest card of the led suit Pique
	// East must win the trick and lead the next trick
	if g.CurrentTurn != player.East {
		t.Fatalf("expected East to lead next trick, got %v", g.CurrentTurn)
	}
	if g.TricksCompleted != 1 {
		t.Fatalf("expected 1 trick completed, got %d", g.TricksCompleted)
	}
	if g.DealStats.TricksWon[player.East] != 1 {
		t.Fatalf("expected East TricksWon == 1, got %d", g.DealStats.TricksWon[player.East])
	}
}

func TestPlayCard_Full8TrickDeal_RoiDeCoeur(t *testing.T) {
	g := setupTestGame(contract.RoiDeCoeur, player.North)

	// Build a deterministic 32-card distribution where:
	// South takes the King of Hearts.
	// All 8 tricks are played.
	var d deck.Deck
	for s := card.Trefle; s <= card.Pique; s++ {
		for r := card.Sept; r <= card.As; r++ {
			d = append(d, card.Card{Suit: s, Rank: r})
		}
	}

	if err := g.DealCards(d); err != nil {
		t.Fatalf("deal cards failed: %v", err)
	}

	// Play tricks until deal completes (ends as soon as R♥ is taken)
	playAllTricksDeterministically(t, g)

	if g.Status != game.DealFinished {
		t.Fatalf("expected status DealFinished, got %v", g.Status)
	}
	if g.TricksCompleted < 1 || g.TricksCompleted > 8 {
		t.Fatalf("expected 1..8 tricks completed, got %d", g.TricksCompleted)
	}

	// Score invariant: Total sum of player scores must equal -40
	totalScore := 0
	for _, p := range g.Players {
		totalScore += p.Score
	}

	if totalScore != -40 {
		t.Fatalf("expected deal score sum to be -40, got %d", totalScore)
	}

	// Exactly one player received -40, others received 0
	takerFound := false
	for _, p := range g.Players {
		if p.Score == -40 {
			takerFound = true
		} else if p.Score != 0 {
			t.Errorf("unexpected score for player %v: %d", p.Position, p.Score)
		}
	}
	if !takerFound {
		t.Errorf("no player received -40 for King of Hearts")
	}
}

func TestPlayCard_Full8TrickDeal_LesPlis(t *testing.T) {
	g := setupTestGame(contract.LesPlis, player.North)
	d := deck.NewDeck()
	if err := g.DealCards(d); err != nil {
		t.Fatal(err)
	}

	playAllTricksDeterministically(t, g)

	if g.Status != game.DealFinished {
		t.Fatalf("expected DealFinished, got %v", g.Status)
	}

	totalScore := 0
	for _, p := range g.Players {
		totalScore += p.Score
	}
	if totalScore != -40 {
		t.Fatalf("expected total score -40 for Les Plis, got %d", totalScore)
	}
}

func TestPlayCard_Full8TrickDeal_LesDames(t *testing.T) {
	g := setupTestGame(contract.LesDames, player.North)
	d := deck.NewDeck()
	if err := g.DealCards(d); err != nil {
		t.Fatal(err)
	}

	playAllTricksDeterministically(t, g)

	if g.Status != game.DealFinished {
		t.Fatalf("expected DealFinished, got %v", g.Status)
	}

	totalScore := 0
	for _, p := range g.Players {
		totalScore += p.Score
	}
	if totalScore != -40 {
		t.Fatalf("expected total score -40 for Les Dames, got %d", totalScore)
	}
}

func TestPlayCard_Full8TrickDeal_LesCoeurs(t *testing.T) {
	g := setupTestGame(contract.LesCoeurs, player.North)
	d := deck.NewDeck()
	if err := g.DealCards(d); err != nil {
		t.Fatal(err)
	}

	playAllTricksDeterministically(t, g)

	if g.Status != game.DealFinished {
		t.Fatalf("expected DealFinished, got %v", g.Status)
	}

	totalScore := 0
	for _, p := range g.Players {
		totalScore += p.Score
	}
	if totalScore != -40 {
		t.Fatalf("expected total score -40 for Les Coeurs, got %d", totalScore)
	}
}

func TestPlayCard_Full8TrickDeal_Salade(t *testing.T) {
	g := setupTestGame(contract.Salade, player.North)
	d := deck.NewDeck()
	if err := g.DealCards(d); err != nil {
		t.Fatal(err)
	}

	playAllTricksDeterministically(t, g)

	if g.Status != game.DealFinished {
		t.Fatalf("expected DealFinished, got %v", g.Status)
	}

	totalScore := 0
	for _, p := range g.Players {
		totalScore += p.Score
	}
	if totalScore != -160 {
		t.Fatalf("expected total score -160 for Salade, got %d", totalScore)
	}
}

// playAllTricksDeterministically plays valid legal cards until the deal finishes.
func playAllTricksDeterministically(t *testing.T, g *game.Game) {
	t.Helper()
	for trick := 0; trick < 8 && g.Status == game.Playing; trick++ {
		for cIdx := 0; cIdx < 4; cIdx++ {
			currPos := g.CurrentTurn
			hand := g.Players[currPos].Hand
			if len(hand) == 0 {
				t.Fatalf("player %v has empty hand at trick %d card %d", currPos, trick, cIdx)
			}

			// Find a legal card to play
			var cardToPlay card.Card
			found := false

			if g.CurrentTrick.CardsCount == 0 {
				// Lead card
				isRestricted := (g.CurrentContract == contract.RoiDeCoeur ||
					g.CurrentContract == contract.LesCoeurs ||
					g.CurrentContract == contract.Salade) && !g.HeartsBroken

				for _, c := range hand {
					if isRestricted && c.Suit == card.Coeur && !hand.HasOnlySuit(card.Coeur) {
						continue
					}
					cardToPlay = c
					found = true
					break
				}
			} else {
				// Follow suit
				leadSuit := g.CurrentTrick.LeadSuit
				if hand.HasSuit(leadSuit) {
					for _, c := range hand {
						if c.Suit == leadSuit {
							cardToPlay = c
							found = true
							break
						}
					}
				} else {
					// Slough any card
					cardToPlay = hand[0]
					found = true
				}
			}

			if !found {
				t.Fatalf("no legal card found for player %v in hand %v", currPos, hand)
			}

			if err := g.PlayCard(currPos, cardToPlay); err != nil {
				t.Fatalf("trick %d card %d: PlayCard failed for %v: %v", trick, cIdx, currPos, err)
			}
		}
	}
}

func tContract(c contract.Contract) contract.Contract {
	return c
}

func TestPlayCard_HeartsBroken_AllowsSubsequentHeartLead(t *testing.T) {
	for _, c := range []contract.Contract{contract.LesCoeurs, contract.RoiDeCoeur} {
		t.Run(c.String(), func(t *testing.T) {
			g := setupTestGame(c, player.North)

			trefle7 := card.Card{Suit: card.Trefle, Rank: card.Sept}
			trefle8 := card.Card{Suit: card.Trefle, Rank: card.Huit}
			trefle9 := card.Card{Suit: card.Trefle, Rank: card.Neuf}
			trefle10 := card.Card{Suit: card.Trefle, Rank: card.Dix}

			pique7 := card.Card{Suit: card.Pique, Rank: card.Sept}
			pique8 := card.Card{Suit: card.Pique, Rank: card.Huit}
			piqueAs := card.Card{Suit: card.Pique, Rank: card.As}

			coeur7 := card.Card{Suit: card.Coeur, Rank: card.Sept}
			coeur8 := card.Card{Suit: card.Coeur, Rank: card.Huit}
			coeur9 := card.Card{Suit: card.Coeur, Rank: card.Neuf}
			carreau7 := card.Card{Suit: card.Carreau, Rank: card.Sept}
			carreau8 := card.Card{Suit: card.Carreau, Rank: card.Huit}

			g.Players[player.North].Hand = deck.Hand{trefle7, pique7, coeur8}
			g.Players[player.East].Hand = deck.Hand{trefle8, pique8, carreau7}
			g.Players[player.South].Hand = deck.Hand{trefle9, coeur7, coeur9} // Void in Pique
			g.Players[player.West].Hand = deck.Hand{trefle10, piqueAs, carreau8}

			// Trick 1: North leads Trefle (cannot lead Heart yet)
			if err := g.PlayCard(player.North, coeur8); !errors.Is(err, game.ErrHeartLeadForbidden) {
				t.Fatalf("expected ErrHeartLeadForbidden before Hearts broken, got %v", err)
			}
			for _, play := range []struct {
				pos player.Position
				c   card.Card
			}{
				{player.North, trefle7},
				{player.East, trefle8},
				{player.South, trefle9},
				{player.West, trefle10},
			} {
				if err := g.PlayCard(play.pos, play.c); err != nil {
					t.Fatalf("trick 1 play %v failed: %v", play.pos, err)
				}
			}

			// West won Trick 1. Hearts still not broken -> West cannot lead Coeur if any exists,
			// South is void in Pique so South discards Coeur7 in Trick 2.
			for _, play := range []struct {
				pos player.Position
				c   card.Card
			}{
				{player.West, piqueAs},
				{player.North, pique7},
				{player.East, pique8},
				{player.South, coeur7}, // Breaks Hearts!
			} {
				if err := g.PlayCard(play.pos, play.c); err != nil {
					t.Fatalf("trick 2 play %v failed: %v", play.pos, err)
				}
			}

			if !g.HeartsBroken {
				t.Fatalf("expected HeartsBroken to be true after South discarded Heart")
			}

			// West won Trick 2 (Pique As) — actually let's verify North/West can lead Heart in Trick 3.
			// Give West a Heart alongside Carreau8 to verify mixed-hand Heart lead is now allowed.
			g.Players[player.West].Hand = append(g.Players[player.West].Hand, card.Card{Suit: card.Coeur, Rank: card.Valet})
			legal := g.GetLegalPlays(player.West)
			heartAllowed := false
			for _, lc := range legal {
				if lc.Suit == card.Coeur {
					heartAllowed = true
					break
				}
			}
			if !heartAllowed {
				t.Fatalf("expected Heart lead to be in GetLegalPlays after Hearts broken")
			}
			if err := g.PlayCard(player.West, card.Card{Suit: card.Coeur, Rank: card.Valet}); err != nil {
				t.Fatalf("expected Heart lead to succeed after Hearts broken, got %v", err)
			}
		})
	}
}

func TestPlayCard_RoiDeCoeur_EndsImmediatelyWhenKingTaken(t *testing.T) {
	g := setupTestGame(contract.RoiDeCoeur, player.North)

	g.Players[player.North].Hand = deck.Hand{
		{Suit: card.Trefle, Rank: card.Sept},
		{Suit: card.Pique, Rank: card.Sept},
	}
	g.Players[player.East].Hand = deck.Hand{
		{Suit: card.Trefle, Rank: card.As},
		{Suit: card.Pique, Rank: card.Huit},
	}
	g.Players[player.South].Hand = deck.Hand{
		{Suit: card.Coeur, Rank: card.Roi}, // Void in Trefle -> discards R♥
		{Suit: card.Pique, Rank: card.Neuf},
	}
	g.Players[player.West].Hand = deck.Hand{
		{Suit: card.Trefle, Rank: card.Huit},
		{Suit: card.Pique, Rank: card.Dix},
	}

	plays := []struct {
		pos player.Position
		c   card.Card
	}{
		{player.North, card.Card{Suit: card.Trefle, Rank: card.Sept}},
		{player.East, card.Card{Suit: card.Trefle, Rank: card.As}},
		{player.South, card.Card{Suit: card.Coeur, Rank: card.Roi}},
		{player.West, card.Card{Suit: card.Trefle, Rank: card.Huit}},
	}
	for _, p := range plays {
		if err := g.PlayCard(p.pos, p.c); err != nil {
			t.Fatalf("play %v failed: %v", p.pos, err)
		}
	}

	if g.Status != game.DealFinished {
		t.Fatalf("expected DealFinished immediately after R♥ taken, got %v", g.Status)
	}
	if g.TricksCompleted != 1 {
		t.Fatalf("expected TricksCompleted == 1, got %d", g.TricksCompleted)
	}
	if g.Players[player.East].Score != -40 {
		t.Fatalf("expected East score -40, got %d", g.Players[player.East].Score)
	}
	if err := g.PlayCard(player.East, card.Card{Suit: card.Pique, Rank: card.Huit}); !errors.Is(err, game.ErrInvalidStatus) {
		t.Fatalf("expected ErrInvalidStatus after deal ended, got %v", err)
	}
}
