package cli

import (
	"bufio"
	"context"
	"fmt"
	"io"
	"strconv"
	"strings"
	"time"

	"github.com/moncef-an/Tafaron/internal/game/bot"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/game"
	"github.com/moncef-an/Tafaron/internal/game/match"
	"github.com/moncef-an/Tafaron/internal/game/player"
	"github.com/moncef-an/Tafaron/internal/history"
	"github.com/moncef-an/Tafaron/internal/stats"
)

// SessionConfig configures an interactive offline match session.
type SessionConfig struct {
	PlayerName  string
	Mode        match.MatchMode
	Difficulty  bot.Difficulty
	StatsRepo   stats.Repository
	HistoryRepo history.Repository
	In          io.Reader
	Out         io.Writer
}

// Session runs an interactive terminal game loop.
type Session struct {
	cfg         SessionConfig
	scanner     *bufio.Scanner
	humanPos    player.Position
	advisor     bot.Bot
	category    stats.GameCategory
}

// NewSession constructs a new offline interactive session.
func NewSession(cfg SessionConfig) *Session {
	if cfg.PlayerName == "" {
		cfg.PlayerName = "Player"
	}
	if cfg.Mode != match.ModeStandard24 && cfg.Mode != match.ModeQuick6 {
		cfg.Mode = match.ModeStandard24
	}
	if cfg.Difficulty < bot.DifficultyBaby || cfg.Difficulty > bot.DifficultyExpert {
		cfg.Difficulty = bot.DifficultyPlayer
	}
	if cfg.StatsRepo == nil {
		cfg.StatsRepo = stats.NewMemoryRepository()
	}
	if cfg.HistoryRepo == nil {
		cfg.HistoryRepo = history.NewMemoryRepository()
	}

	cat := stats.CategoryOfflinePlayer
	switch cfg.Difficulty {
	case bot.DifficultyBaby:
		cat = stats.CategoryOfflineBaby
	case bot.DifficultyExpert:
		cat = stats.CategoryOfflineExpert
	}

	advisorBot, _ := bot.NewBot(bot.DifficultyExpert)

	return &Session{
		cfg:      cfg,
		scanner:  bufio.NewScanner(cfg.In),
		humanPos: player.North,
		advisor:  advisorBot,
		category: cat,
	}
}

// Run executes the complete interactive match from setup to final statistics display.
func (s *Session) Run(ctx context.Context) error {
	s.printf("\n=======================================================\n")
	s.printf("        WELCOME TO TAFARON (Barbu Card Game)           \n")
	s.printf("=======================================================\n")
	s.printf("Player: %s | Mode: %s | AI Difficulty: %s\n\n", s.cfg.PlayerName, s.cfg.Mode, s.cfg.Difficulty)

	// Setup 4 players (North = Human, East/South/West = Bots)
	players := [4]player.Player{
		{ID: "human-1", Position: player.North, Name: s.cfg.PlayerName},
		{ID: "bot-east", Position: player.East, Name: "East (Bot)"},
		{ID: "bot-south", Position: player.South, Name: "South (Bot)"},
		{ID: "bot-west", Position: player.West, Name: "West (Bot)"},
	}

	bots := [4]bot.Bot{}
	for i := 1; i < 4; i++ {
		b, err := bot.NewBot(s.cfg.Difficulty, bot.WithSeed(time.Now().UnixNano()+int64(i)))
		if err != nil {
			return fmt.Errorf("create bot: %w", err)
		}
		bots[i] = b
	}

	m, err := match.NewMatch(match.MatchConfig{
		ID:           fmt.Sprintf("match-%d", time.Now().Unix()),
		Mode:         s.cfg.Mode,
		Players:      players,
		Bots:         bots,
		AnnouncerPos: player.North,
	})
	if err != nil {
		return fmt.Errorf("create match: %w", err)
	}

	startTime := time.Now()
	if err := m.Start(); err != nil {
		return fmt.Errorf("start match: %w", err)
	}

	s.printf("Match started! Shuffler: %v | 1st Announcer: %v\n", m.CurrentGame().Announcer, m.CurrentAnnouncer())

	// Match loop across deals
	for !m.IsFinished() {
		dealNum := m.CurrentDealNumber()
		announcer := m.CurrentAnnouncer()

		s.printf("\n-------------------------------------------------------\n")
		s.printf("Deal %d/%d (Series %d/%d) - Announcer: %s\n", dealNum, m.TotalDeals(), m.CurrentSeriesNumber(), m.TotalSeries(), announcer)
		s.printf("-------------------------------------------------------\n")

		// 1. Contract Selection
		if announcer == s.humanPos {
			// Human announcer selects contract
			chosen, err := s.promptHumanContractSelection(m)
			if err != nil {
				return err
			}
			s.printf("\nYou selected contract: %s\n", chosen)
		} else {
			// Bot announcer selects contract
			chosen, err := m.AutoSelectContract()
			if err != nil {
				return fmt.Errorf("bot contract selection error: %w", err)
			}
			s.printf("%s announced contract: %s\n", announcer, chosen)
		}

		s.printf("\n[Rules & Learning Mode]\n%s\n", ExplainContract(m.CurrentGame().CurrentContract))

		// 2. Play the deal
		if err := s.playDeal(m); err != nil {
			return err
		}

		// 3. Finalize deal and show scores
		if err := m.FinishDeal(); err != nil {
			return fmt.Errorf("finish deal error: %w", err)
		}

		s.displayDealScoreSummary(m)
	}

	// 4. Match Conclusion & Statistics Recording
	finishTime := time.Now()
	return s.finalizeMatch(ctx, m, startTime, finishTime)
}

func (s *Session) playDeal(m *match.Match) error {
	g := m.CurrentGame()

	for g.Status == game.Playing {
		// Run consecutive bot turns
		if g.CurrentTurn != s.humanPos {
			_, err := m.StepBotTurns()
			if err != nil {
				return fmt.Errorf("step bot turns: %w", err)
			}
			if g.Status != game.Playing {
				break
			}
		}

		if g.CurrentTurn == s.humanPos {
			// Prompt human player
			if err := s.promptHumanPlay(m); err != nil {
				return err
			}
		}
	}

	return nil
}

func (s *Session) promptHumanContractSelection(m *match.Match) (contract.Contract, error) {
	remaining := m.RemainingContracts()
	s.printf("Your remaining contracts:\n")
	for i, c := range remaining {
		s.printf("  [%d] %s\n", i+1, c)
	}

	for {
		s.printf("Select contract (1-%d, or 'rules' to inspect all): ", len(remaining))
		line := s.readLine()
		line = strings.TrimSpace(strings.ToLower(line))

		if line == "rules" || line == "?" {
			for _, c := range remaining {
				s.printf("\n--- %s ---\n%s\n", c, ExplainContract(c))
			}
			continue
		}

		idx, err := strconv.Atoi(line)
		if err == nil && idx >= 1 && idx <= len(remaining) {
			chosen := remaining[idx-1]
			if err := m.SelectContract(s.humanPos, chosen); err == nil {
				return chosen, nil
			}
		}

		s.printf("Invalid choice. Please enter a number between 1 and %d.\n", len(remaining))
	}
}

func (s *Session) promptHumanPlay(m *match.Match) error {
	g := m.CurrentGame()
	hand := g.Players[s.humanPos].Hand
	legalPlays := g.GetLegalPlays(s.humanPos)

	s.printf("\nYour Hand: %s\n", FormatHand(hand))

	if g.CurrentContract == contract.Reussite {
		if !g.ReussiteBoard.IsOpened {
			s.printf("Réussite Board is NOT yet opened. You lead the opening card!\n")
		} else {
			s.printf("Réussite Layout: Base Rank [%s]\n", FormatRank(g.ReussiteBoard.BaseRank))
		}
	} else if g.CurrentTrick.CardsCount > 0 {
		s.printf("Current Trick (Lead: %s):\n", FormatSuit(g.CurrentTrick.LeadSuit))
		for i := 0; i < g.CurrentTrick.CardsCount; i++ {
			pc := g.CurrentTrick.Cards[i]
			s.printf("  %s: %s\n", pc.Position, FormatCard(pc.Card))
		}
	} else {
		s.printf("You lead the trick!\n")
	}

	if len(legalPlays) == 0 && g.CurrentContract == contract.Reussite && g.ReussiteBoard.IsOpened {
		s.printf("You hold NO legal plays. Press Enter to PASS: ")
		_ = s.readLine()
		return m.PlayTurn(s.humanPos, bot.BotAction{Type: bot.ActionPassReussite})
	}

	s.printf("Legal Plays:\n")
	for i, c := range legalPlays {
		s.printf("  [%d] %s", i+1, FormatCard(c))
	}
	s.printf("\n(Enter 1-%d to play, 'hint' for advice, 'rules' for contract info): ", len(legalPlays))

	for {
		line := s.readLine()
		cmd := strings.TrimSpace(strings.ToLower(line))

		if cmd == "hint" || cmd == "?" {
			act, err := s.advisor.SelectAction(g, s.humanPos)
			if err == nil {
				s.printf("\n💡 [AI Hint]: Recommended play is %s\n", FormatCard(act.Card))
			}
			s.printf("Enter your choice (1-%d): ", len(legalPlays))
			continue
		}

		if cmd == "rules" {
			s.printf("\n%s\n", ExplainContract(g.CurrentContract))
			s.printf("Enter your choice (1-%d): ", len(legalPlays))
			continue
		}

		idx, err := strconv.Atoi(cmd)
		if err == nil && idx >= 1 && idx <= len(legalPlays) {
			chosen := legalPlays[idx-1]
			var act bot.BotAction
			if g.CurrentContract == contract.Reussite {
				if !g.ReussiteBoard.IsOpened {
					act = bot.BotAction{Type: bot.ActionPlayReussiteOpening, Card: chosen}
				} else {
					act = bot.BotAction{Type: bot.ActionPlayReussiteCard, Card: chosen}
				}
			} else {
				act = bot.BotAction{Type: bot.ActionPlayCard, Card: chosen}
			}

			if err := m.PlayTurn(s.humanPos, act); err == nil {
				return nil
			}
		}

		s.printf("Invalid selection. Enter 1-%d: ", len(legalPlays))
	}
}

func (s *Session) displayDealScoreSummary(m *match.Match) {
	history := m.History()
	if len(history) == 0 {
		return
	}
	latest := history[len(history)-1]

	s.printf("\n--- Deal %d Outcome (%s) ---\n", latest.DealNumber, latest.Contract)
	s.printf("Points Earned: North: %+d | East: %+d | South: %+d | West: %+d\n",
		latest.DealScores[0], latest.DealScores[1], latest.DealScores[2], latest.DealScores[3])
	s.printf("Match Totals:  North: %d  | East: %d  | South: %d  | West: %d\n",
		latest.RunningTotal[0], latest.RunningTotal[1], latest.RunningTotal[2], latest.RunningTotal[3])
}

func (s *Session) finalizeMatch(ctx context.Context, m *match.Match, start, finish time.Time) error {
	rankings := m.Rankings()
	winner := m.Winner()

	s.printf("\n=======================================================\n")
	s.printf("                    MATCH FINISHED                     \n")
	s.printf("=======================================================\n")
	s.printf("🏆 WINNER: %s with %d points!\n\n", winner.Name, winner.Score)

	s.printf("Final Podium Rankings:\n")
	for _, r := range rankings {
		medal := "  "
		switch r.Rank {
		case 1:
			medal = "🥇"
		case 2:
			medal = "🥈"
		case 3:
			medal = "🥉"
		}
		s.printf("  %s Rank %d: %-15s Score: %d\n", medal, r.Rank, r.Name, r.Score)
	}

	// Record match in History Repository
	humanRank := 4
	humanScore := 0
	isHumanWinner := false

	participants := make([]history.ParticipantRecord, 4)
	for i, r := range rankings {
		participants[i] = history.ParticipantRecord{
			MatchID:    m.ID(),
			PlayerID:   r.PlayerID,
			PlayerName: r.Name,
			Position:   r.Position,
			FinalScore: r.Score,
			Rank:       r.Rank,
			IsWinner:   r.Rank == 1,
		}
		if r.Position == s.humanPos {
			humanRank = r.Rank
			humanScore = r.Score
			isHumanWinner = (r.Rank == 1)
		}
	}

	dealHistory := make([]history.DealHistoryRecord, len(m.History()))
	for i, d := range m.History() {
		dealHistory[i] = history.DealHistoryRecord{
			MatchID:      m.ID(),
			DealNumber:   d.DealNumber,
			SeriesNumber: d.SeriesNumber,
			Announcer:    d.Announcer,
			Contract:     d.Contract,
			Scores:       d.DealScores,
		}
	}

	matchRecord := &history.MatchRecord{
		ID:           m.ID(),
		Mode:         m.Mode(),
		Category:     s.category,
		TotalDeals:   len(m.History()),
		WinnerID:     winner.PlayerID,
		StartedAt:    start,
		FinishedAt:   finish,
		Participants: participants,
		Deals:        dealHistory,
	}

	if err := s.cfg.HistoryRepo.SaveMatch(ctx, matchRecord); err != nil {
		s.printf("[Warning] failed to record match history: %v\n", err)
	}

	// Record player statistics in Stats Repository
	if err := s.cfg.StatsRepo.RecordMatchOutcome(ctx, "human-1", s.category, isHumanWinner, humanScore, len(m.History())); err != nil {
		s.printf("[Warning] failed to record player statistics: %v\n", err)
	}

	// Print updated statistics
	userStats, err := s.cfg.StatsRepo.GetStats(ctx, "human-1", s.category)
	if err == nil && userStats != nil {
		s.printf("\nYour Updated Career Statistics [%s]:\n", s.category)
		s.printf("  Matches Played: %d | Won: %d (Win Rate: %.1f%%)\n", userStats.MatchesPlayed, userStats.MatchesWon, userStats.WinRate())
		s.printf("  Total Points:   %d | Best Match Score: %d\n", userStats.TotalPoints, userStats.BestScore)
		s.printf("  Average Points Per Deal: %.2f | Per Match: %.2f\n", userStats.AvgPointsPerDeal(), userStats.AvgPointsPerMatch())
	}

	_ = humanRank
	return nil
}

func (s *Session) printf(format string, a ...interface{}) {
	fmt.Fprintf(s.cfg.Out, format, a...)
}

func (s *Session) readLine() string {
	if s.scanner.Scan() {
		return s.scanner.Text()
	}
	return ""
}
