package cli

import (
	"bytes"
	"context"
	"strings"
	"testing"

	"github.com/moncef-an/Tafaron/internal/game/bot"
	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/match"
	"github.com/moncef-an/Tafaron/internal/history"
	"github.com/moncef-an/Tafaron/internal/stats"
)

func TestDisplay_Formatters(t *testing.T) {
	c := card.Card{Suit: card.Coeur, Rank: card.Roi}
	if formatted := FormatCard(c); formatted != "[R♥]" {
		t.Errorf("expected [R♥], got %s", formatted)
	}

	hand := []card.Card{
		{Suit: card.Pique, Rank: card.As},
		{Suit: card.Carreau, Rank: card.Dix},
	}
	formattedHand := FormatHand(hand)
	if formattedHand != "[A♠] [10♦]" {
		t.Errorf("expected [A♠] [10♦], got %s", formattedHand)
	}

	if empty := FormatHand(nil); empty != "(empty)" {
		t.Errorf("expected (empty), got %s", empty)
	}
}

func TestDisplay_ExplainContract(t *testing.T) {
	allContracts := []contract.Contract{
		contract.RoiDeCoeur,
		contract.LesPlis,
		contract.LesDames,
		contract.LesCoeurs,
		contract.Salade,
		contract.Reussite,
	}

	for _, c := range allContracts {
		explanation := ExplainContract(c)
		if len(explanation) < 20 || !strings.Contains(explanation, "Objective") {
			t.Errorf("incomplete explanation for %v: %s", c, explanation)
		}
	}
}

func TestSession_QuickMatchExecution(t *testing.T) {
	// Simulate user input for 6 deals:
	// For each deal: selects contract "1", then inputs "hint", "rules", and "1" to play cards
	var inputBuilder strings.Builder
	for i := 0; i < 200; i++ {
		inputBuilder.WriteString("hint\n")
		inputBuilder.WriteString("rules\n")
		inputBuilder.WriteString("1\n")
	}

	statsRepo := stats.NewMemoryRepository()
	historyRepo := history.NewMemoryRepository()
	var out bytes.Buffer

	session := NewSession(SessionConfig{
		PlayerName:  "TestPlayer",
		Mode:        match.ModeQuick6,
		Difficulty:  bot.DifficultyBaby,
		StatsRepo:   statsRepo,
		HistoryRepo: historyRepo,
		In:          strings.NewReader(inputBuilder.String()),
		Out:         &out,
	})

	ctx := context.Background()
	err := session.Run(ctx)
	if err != nil {
		t.Fatalf("session execution failed: %v", err)
	}

	// Verify stats were saved
	st, err := statsRepo.GetStats(ctx, "human-1", stats.CategoryOfflineBaby)
	if err != nil {
		t.Fatalf("failed retrieving stats: %v", err)
	}
	if st.MatchesPlayed != 1 || st.DealsPlayed != 6 {
		t.Errorf("expected 1 match and 6 deals in stats, got %+v", st)
	}

	// Verify history was saved
	matches, err := historyRepo.ListMatchesByPlayer(ctx, "human-1", 10, 0)
	if err != nil || len(matches) != 1 {
		t.Fatalf("expected 1 match in history, got %v, err: %v", len(matches), err)
	}
	if matches[0].TotalDeals != 6 || len(matches[0].Deals) != 6 {
		t.Errorf("expected 6 deals in match record, got %d", len(matches[0].Deals))
	}
}
