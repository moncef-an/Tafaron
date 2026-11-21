package main

import (
	"context"
	"flag"
	"fmt"
	"os"
	"strings"

	"github.com/moncef-an/Tafaron/internal/cli"
	"github.com/moncef-an/Tafaron/internal/game/bot"
	"github.com/moncef-an/Tafaron/internal/game/match"
	"github.com/moncef-an/Tafaron/internal/history"
	"github.com/moncef-an/Tafaron/internal/stats"
)

func main() {
	nameFlag := flag.String("name", "Player", "Your player name")
	modeFlag := flag.String("mode", "standard", "Match mode: 'standard' (24 deals) or 'quick' (6 deals)")
	diffFlag := flag.String("diff", "medium", "Bot difficulty: 'easy' (Baby), 'medium' (Player), 'hard' (Expert)")
	flag.Parse()

	mMode := match.ModeStandard24
	if strings.ToLower(*modeFlag) == "quick" || *modeFlag == "6" {
		mMode = match.ModeQuick6
	}

	bDiff := bot.DifficultyPlayer
	switch strings.ToLower(*diffFlag) {
	case "easy", "baby", "1":
		bDiff = bot.DifficultyBaby
	case "hard", "expert", "3":
		bDiff = bot.DifficultyExpert
	case "medium", "player", "2":
		bDiff = bot.DifficultyPlayer
	}

	session := cli.NewSession(cli.SessionConfig{
		PlayerName:  *nameFlag,
		Mode:        mMode,
		Difficulty:  bDiff,
		StatsRepo:   stats.NewMemoryRepository(),
		HistoryRepo: history.NewMemoryRepository(),
		In:          os.Stdin,
		Out:         os.Stdout,
	})

	ctx := context.Background()
	if err := session.Run(ctx); err != nil {
		fmt.Fprintf(os.Stderr, "Error: %v\n", err)
		os.Exit(1)
	}
}
