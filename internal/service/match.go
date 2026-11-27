package service

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"sync"
	"time"
	"unicode"

	"github.com/moncef-an/Tafaron/internal/dto"
	"github.com/moncef-an/Tafaron/internal/game/bot"
	"github.com/moncef-an/Tafaron/internal/game/card"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/game"
	"github.com/moncef-an/Tafaron/internal/game/match"
	"github.com/moncef-an/Tafaron/internal/game/player"
	"github.com/moncef-an/Tafaron/internal/history"
	"github.com/moncef-an/Tafaron/internal/stats"
)

const (
	maxActiveSessions = 10000
	sessionTTL        = 2 * time.Hour
	maxPlayerNameLen  = 64
)

var (
	ErrMatchNotFound      = errors.New("active match not found")
	ErrNotYourTurn        = errors.New("it is not your turn")
	ErrTooManyActiveGames = errors.New("server active match capacity reached")
)

type activeSession struct {
	mu           sync.Mutex
	match        *match.Match
	category     stats.GameCategory
	humanPos     player.Position
	humanID      string
	humanName    string
	startedAt    time.Time
	lastActivity time.Time
}

// MatchService manages match lifecycles and interactions.
type MatchService struct {
	statsRepo   stats.Repository
	historyRepo history.Repository
	sessions    map[string]*activeSession
	mu          sync.RWMutex
}

// NewMatchService constructs a MatchService.
func NewMatchService(statsRepo stats.Repository, historyRepo history.Repository) *MatchService {
	return &MatchService{
		statsRepo:   statsRepo,
		historyRepo: historyRepo,
		sessions:    make(map[string]*activeSession),
	}
}

// CreateMatch creates and starts a new offline or online match.
func (s *MatchService) CreateMatch(ctx context.Context, req dto.CreateMatchRequest) (*dto.MatchStateResponse, error) {
	matchID := generateUUID()
	humanName := sanitizePlayerName(req.PlayerName)

	humanPos := player.Position(req.PlayerPosition)
	if !humanPos.IsValid() {
		humanPos = player.North
	}

	// Match Mode
	mode := match.ModeStandard24
	if req.Mode == "quick_6" {
		mode = match.ModeQuick6
	}

	// Category
	category := stats.CategoryOfflinePlayer
	diff := bot.DifficultyPlayer
	switch strings.ToLower(req.BotDifficulty) {
	case "baby", "easy":
		diff = bot.DifficultyBaby
		category = stats.CategoryOfflineBaby
	case "expert", "hard":
		diff = bot.DifficultyExpert
		category = stats.CategoryOfflineExpert
	}
	if req.Category != "" && stats.GameCategory(req.Category).IsValid() {
		category = stats.GameCategory(req.Category)
	}

	// Build 4 players and bots
	var players [4]player.Player
	var bots [4]bot.Bot

	names := [4]string{"North", "East", "South", "West"}
	for i := 0; i < 4; i++ {
		pos := player.Position(i)
		if pos == humanPos {
			players[i] = player.NewPlayer(pos, "human-1", humanName)
			bots[i] = nil
		} else {
			botName := fmt.Sprintf("%s (Bot)", names[i])
			players[i] = player.NewPlayer(pos, fmt.Sprintf("bot-%d", i), botName)
			b, err := bot.NewBot(diff)
			if err != nil {
				return nil, fmt.Errorf("create bot: %w", err)
			}
			bots[i] = b
		}
	}

	m, err := match.NewMatch(match.MatchConfig{
		ID:           matchID,
		Mode:         mode,
		Players:      players,
		Bots:         bots,
		AnnouncerPos: humanPos,
	})
	if err != nil {
		return nil, fmt.Errorf("create match: %w", err)
	}

	if err := m.Start(); err != nil {
		return nil, fmt.Errorf("start match: %w", err)
	}

	now := time.Now()
	session := &activeSession{
		match:        m,
		category:     category,
		humanPos:     humanPos,
		humanID:      "human-1",
		humanName:    humanName,
		startedAt:    now,
		lastActivity: now,
	}

	// If the announcer on deal 1 is a bot, auto-select contract
	announcer := m.CurrentAnnouncer()
	if announcer != humanPos {
		if _, err := m.AutoSelectContract(); err != nil {
			return nil, fmt.Errorf("bot auto-select contract: %w", err)
		}
		// If deal is in progress, execute bots until human turn
		if _, err := m.StepBotTurns(); err != nil {
			return nil, fmt.Errorf("step bot turns: %w", err)
		}
	}

	s.mu.Lock()
	s.evictExpiredSessionsLocked(now)
	if len(s.sessions) >= maxActiveSessions {
		s.mu.Unlock()
		return nil, ErrTooManyActiveGames
	}
	s.sessions[matchID] = session
	s.mu.Unlock()

	return s.buildStateResponse(session), nil
}

// GetMatchState returns the visible state of the match for the human player.
func (s *MatchService) GetMatchState(ctx context.Context, matchID string) (*dto.MatchStateResponse, error) {
	s.mu.RLock()
	session, ok := s.sessions[matchID]
	s.mu.RUnlock()
	if !ok {
		return nil, ErrMatchNotFound
	}

	session.mu.Lock()
	defer session.mu.Unlock()
	session.lastActivity = time.Now()

	return s.buildStateResponse(session), nil
}

// SelectContract selects a contract when it is the human announcer's turn.
func (s *MatchService) SelectContract(ctx context.Context, matchID string, req dto.SelectContractRequest) (*dto.PlayActionResponse, error) {
	s.mu.RLock()
	session, ok := s.sessions[matchID]
	s.mu.RUnlock()
	if !ok {
		return nil, ErrMatchNotFound
	}

	session.mu.Lock()
	defer session.mu.Unlock()
	session.lastActivity = time.Now()

	c, err := parseContract(req.Contract)
	if err != nil {
		return nil, err
	}

	if err := session.match.SelectContract(session.humanPos, c); err != nil {
		return nil, fmt.Errorf("select contract: %w", err)
	}

	// If not human's turn to play (e.g. not leader), step bots
	var botEvents []dto.BotEventDTO
	g := session.match.CurrentGame()
	if g != nil && g.Status == game.Playing && g.CurrentTurn != session.humanPos {
		events, err := s.runBotsAndCollect(session)
		if err != nil {
			return nil, err
		}
		botEvents = events
	}

	s.checkDealAndMatchCompletion(ctx, session)

	return &dto.PlayActionResponse{
		Success:    true,
		Action:     fmt.Sprintf("Contract %s selected", c.String()),
		BotEvents:  botEvents,
		MatchState: *s.buildStateResponse(session),
	}, nil
}

// PlayAction plays a card or passes for the human player, then runs subsequent bot turns.
func (s *MatchService) PlayAction(ctx context.Context, matchID string, req dto.PlayActionRequest) (*dto.PlayActionResponse, error) {
	s.mu.RLock()
	session, ok := s.sessions[matchID]
	s.mu.RUnlock()
	if !ok {
		return nil, ErrMatchNotFound
	}

	session.mu.Lock()
	defer session.mu.Unlock()
	session.lastActivity = time.Now()

	g := session.match.CurrentGame()
	if g == nil || g.Status != game.Playing {
		return nil, errors.New("no active deal in progress")
	}

	if g.CurrentTurn != session.humanPos {
		return nil, ErrNotYourTurn
	}

	actionDesc := ""
	if strings.ToLower(req.Action) == "pass" {
		// Must be Réussite
		if g.CurrentContract != contract.Reussite {
			return nil, errors.New("pass is only valid in Réussite contract")
		}
		if err := session.match.PlayTurn(session.humanPos, bot.BotAction{Type: bot.ActionPassReussite}); err != nil {
			return nil, fmt.Errorf("pass error: %w", err)
		}
		actionDesc = "Passed"
	} else {
		if req.Card == nil {
			return nil, errors.New("card is required for play action")
		}
		playedCard, err := parseCard(*req.Card)
		if err != nil {
			return nil, err
		}

		// Determine action type based on contract
		var act bot.BotAction
		if g.CurrentContract == contract.Reussite {
			if !g.ReussiteBoard.IsOpened {
				act = bot.BotAction{Type: bot.ActionPlayReussiteOpening, Card: playedCard}
			} else {
				act = bot.BotAction{Type: bot.ActionPlayReussiteCard, Card: playedCard}
			}
		} else {
			act = bot.BotAction{Type: bot.ActionPlayCard, Card: playedCard}
		}

		if err := session.match.PlayTurn(session.humanPos, act); err != nil {
			return nil, fmt.Errorf("play error: %w", err)
		}
		actionDesc = fmt.Sprintf("Played %s", playedCard.ShortString())
	}

	// Now drive bots until human's turn again or deal ends
	botEvents, err := s.runBotsAndCollect(session)
	if err != nil {
		return nil, err
	}

	s.checkDealAndMatchCompletion(ctx, session)

	return &dto.PlayActionResponse{
		Success:    true,
		Action:     actionDesc,
		BotEvents:  botEvents,
		MatchState: *s.buildStateResponse(session),
	}, nil
}

// NextDeal advances to the next deal of the match.
func (s *MatchService) NextDeal(ctx context.Context, matchID string) (*dto.MatchStateResponse, error) {
	s.mu.RLock()
	session, ok := s.sessions[matchID]
	s.mu.RUnlock()
	if !ok {
		return nil, ErrMatchNotFound
	}

	session.mu.Lock()
	defer session.mu.Unlock()
	session.lastActivity = time.Now()

	if session.match.Status() == match.MatchFinished {
		return nil, match.ErrMatchFinished
	}

	if err := session.match.FinishDeal(); err != nil {
		return nil, fmt.Errorf("finish deal: %w", err)
	}

	if session.match.Status() == match.MatchFinished {
		s.checkDealAndMatchCompletion(ctx, session)
		return s.buildStateResponse(session), nil
	}

	// If announcer is a bot on this fresh deal, auto-select contract
	announcer := session.match.CurrentAnnouncer()
	if announcer != session.humanPos {
		if _, err := session.match.AutoSelectContract(); err != nil {
			return nil, fmt.Errorf("bot auto-select contract: %w", err)
		}
		// Run bots until human's turn
		if _, err := session.match.StepBotTurns(); err != nil {
			return nil, fmt.Errorf("step bots: %w", err)
		}
	}

	s.checkDealAndMatchCompletion(ctx, session)
	return s.buildStateResponse(session), nil
}

func (s *MatchService) runBotsAndCollect(session *activeSession) ([]dto.BotEventDTO, error) {
	var events []dto.BotEventDTO
	g := session.match.CurrentGame()

	for g != nil && g.Status == game.Playing {
		curr := g.CurrentTurn
		if curr == session.humanPos {
			break
		}

		currentBot := g.Players[curr]
		botInstance := session.match.BotAt(curr)
		if botInstance == nil {
			var err error
			botInstance, err = bot.NewBot(bot.DifficultyPlayer)
			if err != nil {
				_, stepErr := session.match.StepBotTurns()
				return events, stepErr
			}
		}
		act, err := botInstance.SelectAction(g, curr)
		if err != nil {
			// Fallback to step
			_, stepErr := session.match.StepBotTurns()
			return events, stepErr
		}

		if err := session.match.PlayTurn(curr, act); err != nil {
			return events, err
		}

		evt := dto.BotEventDTO{
			Position:   int(curr),
			PlayerName: currentBot.Name,
		}
		switch act.Type {
		case bot.ActionPassReussite:
			evt.Action = "pass"
			evt.Commentary = fmt.Sprintf("%s passed", currentBot.Name)
		default:
			evt.Action = "card_played"
			cardDTO := CardToDTO(act.Card)
			evt.Card = &cardDTO
			evt.Commentary = fmt.Sprintf("%s played %s", currentBot.Name, act.Card.ShortString())
		}
		events = append(events, evt)
	}

	return events, nil
}

func (s *MatchService) checkDealAndMatchCompletion(ctx context.Context, session *activeSession) {
	if session.match.Status() == match.MatchFinished {
		// Persist match history and statistics
		s.persistFinishedMatch(ctx, session)
	}
}

func (s *MatchService) persistFinishedMatch(ctx context.Context, session *activeSession) {
	m := session.match
	rankings := m.Rankings()
	winner := m.Winner()

	record := &history.MatchRecord{
		ID:           m.ID(),
		Mode:         m.Mode(),
		Category:     session.category,
		TotalDeals:   m.TotalDeals(),
		WinnerID:     winner.PlayerID,
		StartedAt:    session.startedAt,
		FinishedAt:   time.Now(),
		Participants: make([]history.ParticipantRecord, 4),
		Deals:        make([]history.DealHistoryRecord, 0, len(m.History())),
	}

	for i, r := range rankings {
		record.Participants[i] = history.ParticipantRecord{
			MatchID:    m.ID(),
			PlayerID:   r.PlayerID,
			PlayerName: r.Name,
			Position:   r.Position,
			FinalScore: r.Score,
			Rank:       r.Rank,
			IsWinner:   r.PlayerID == winner.PlayerID,
		}
	}

	for _, d := range m.History() {
		record.Deals = append(record.Deals, history.DealHistoryRecord{
			MatchID:      m.ID(),
			DealNumber:   d.DealNumber,
			SeriesNumber: d.SeriesNumber,
			Announcer:    d.Announcer,
			Contract:     d.Contract,
			Scores:       d.DealScores,
		})
	}

	// Save to history repository
	_ = s.historyRepo.SaveMatch(ctx, record)

	// Save human stats to statistics repository
	humanScore := 0
	isWinner := false
	for _, r := range rankings {
		if r.Position == session.humanPos {
			humanScore = r.Score
			isWinner = r.PlayerID == winner.PlayerID
			break
		}
	}
	_ = s.statsRepo.RecordMatchOutcome(ctx, session.humanID, session.category, isWinner, humanScore, m.TotalDeals())
}

func (s *MatchService) buildStateResponse(session *activeSession) *dto.MatchStateResponse {
	m := session.match
	resp := &dto.MatchStateResponse{
		MatchID:            m.ID(),
		Mode:               m.Mode().String(),
		Category:           string(session.category),
		TotalDeals:         m.TotalDeals(),
		CurrentDeal:        m.CurrentDealNumber(),
		CurrentSeries:      m.CurrentSeriesNumber(),
		Announcer:          int(m.CurrentAnnouncer()),
		CumulativeScores:   make(map[string]int, 4),
		OpponentCardCounts: make(map[string]int, 3),
	}

	posNames := [4]string{"North", "East", "South", "West"}
	g := m.CurrentGame()

	if m.Status() == match.MatchFinished {
		resp.Status = "match_finished"
		ranks := m.Rankings()
		resp.Rankings = make([]dto.PlayerRankDTO, 4)
		for i, r := range ranks {
			resp.Rankings[i] = dto.PlayerRankDTO{
				Rank:       r.Rank,
				Position:   int(r.Position),
				PlayerName: r.Name,
				Score:      r.Score,
				IsWinner:   r.Rank == 1,
			}
			resp.CumulativeScores[posNames[r.Position]] = r.Score
		}
		w := m.Winner()
		resp.Winner = &dto.PlayerRankDTO{
			Rank:       w.Rank,
			Position:   int(w.Position),
			PlayerName: w.Name,
			Score:      w.Score,
			IsWinner:   true,
		}
		return resp
	}

	if g == nil {
		resp.Status = "waiting_deal"
		return resp
	}

	// Status
	switch g.Status {
	case game.Waiting:
		resp.Status = "waiting_contract"
	case game.Playing:
		resp.Status = "playing_deal"
	case game.DealFinished:
		resp.Status = "deal_finished"
	}

	// Contract
	if g.CurrentContract != 0 {
		resp.ActiveContract = ContractToDTO(g.CurrentContract)
	}

	// Unplayed contracts for active announcer
	remContracts := m.RemainingContracts()
	resp.UnplayedContracts = make([]string, len(remContracts))
	for i, c := range remContracts {
		resp.UnplayedContracts[i] = c.String()
	}

	// Turns & Hands
	resp.CurrentTurn = int(g.CurrentTurn)
	resp.IsHumanTurn = g.CurrentTurn == session.humanPos && g.Status == game.Playing

	// Human hand
	humanHand := g.Players[session.humanPos].Hand
	resp.HumanHand = make([]dto.CardDTO, len(humanHand))
	for i, c := range humanHand {
		resp.HumanHand[i] = CardToDTO(c)
	}

	// Legal plays if human's turn
	if resp.IsHumanTurn {
		legal := g.GetLegalPlays(session.humanPos)
		resp.LegalPlays = make([]dto.CardDTO, len(legal))
		for i, c := range legal {
			resp.LegalPlays[i] = CardToDTO(c)
		}
		if g.CurrentContract == contract.Reussite && len(legal) == 0 {
			resp.MustPass = true
		}
	}

	// Opponent card counts
	for i := 0; i < 4; i++ {
		pos := player.Position(i)
		if pos != session.humanPos {
			resp.OpponentCardCounts[posNames[i]] = len(g.Players[i].Hand)
		}
	}

	// Trick-taking state
	if g.CurrentContract != contract.Reussite && g.CurrentTrick.CardsCount > 0 {
		resp.CurrentTrick = make([]dto.TrickCardDTO, g.CurrentTrick.CardsCount)
		for i := 0; i < g.CurrentTrick.CardsCount; i++ {
			tc := g.CurrentTrick.Cards[i]
			resp.CurrentTrick[i] = dto.TrickCardDTO{
				Position: int(tc.Position),
				Player:   posNames[tc.Position],
				Card:     CardToDTO(tc.Card),
			}
		}
	}

	// Réussite board
	if g.CurrentContract == contract.Reussite {
		boardDTO := &dto.ReussiteBoardDTO{
			IsOpened:  g.ReussiteBoard.IsOpened,
			BaseRank:  int(g.ReussiteBoard.BaseRank),
			Finishers: make([]int, len(g.ReussiteBoard.Finishers)),
			Suits:     make([]dto.ReussiteSequenceDTO, 4),
		}
		for i, f := range g.ReussiteBoard.Finishers {
			boardDTO.Finishers[i] = int(f)
		}
		suitNames := []string{"Trèfle", "Cœur", "Carreau", "Pique"}
		for i := 0; i < 4; i++ {
			seq := g.ReussiteBoard.Suits[i]
			boardDTO.Suits[i] = dto.ReussiteSequenceDTO{
				Suit:     suitNames[i],
				IsOpen:   seq.IsOpen,
				LowRank:  int(seq.LowRank),
				HighRank: int(seq.HighRank),
			}
		}
		resp.ReussiteBoard = boardDTO
	}

	// Cumulative scores
	for i := 0; i < 4; i++ {
		resp.CumulativeScores[posNames[i]] = g.Players[i].Score
	}

	// Last deal scores if finished
	if g.Status == game.DealFinished && len(m.History()) > 0 {
		lastDeal := m.History()[len(m.History())-1]
		resp.LastDealScores = make(map[string]int, 4)
		for i := 0; i < 4; i++ {
			resp.LastDealScores[posNames[i]] = lastDeal.DealScores[i]
		}
	}

	return resp
}

func parseContract(input string) (contract.Contract, error) {
	switch strings.ToLower(strings.TrimSpace(input)) {
	case "1", "roi_de_coeur", "roidécoeur", "king_of_hearts":
		return contract.RoiDeCoeur, nil
	case "2", "les_plis", "plis", "tricks":
		return contract.LesPlis, nil
	case "3", "les_dames", "dames", "queens":
		return contract.LesDames, nil
	case "4", "les_coeurs", "coeurs", "hearts":
		return contract.LesCoeurs, nil
	case "5", "reussite", "réussite", "domino":
		return contract.Reussite, nil
	case "6", "salade", "salad":
		return contract.Salade, nil
	default:
		return 0, fmt.Errorf("unknown contract identifier: %s", input)
	}
}

func parseCard(dtoCard dto.CardDTO) (card.Card, error) {
	suit := card.Suit(0)
	switch strings.ToLower(strings.TrimSpace(dtoCard.Suit)) {
	case "trefle", "trèfle", "clubs", "0":
		suit = card.Trefle
	case "coeur", "cœur", "hearts", "1":
		suit = card.Coeur
	case "carreau", "diamonds", "2":
		suit = card.Carreau
	case "pique", "spades", "3":
		suit = card.Pique
	default:
		return card.Card{}, fmt.Errorf("invalid suit: %s", dtoCard.Suit)
	}

	rank := card.Rank(dtoCard.Rank)
	if !rank.IsValid() {
		// Try string parse
		switch strings.ToLower(strings.TrimSpace(dtoCard.RankName)) {
		case "7", "sept":
			rank = card.Sept
		case "8", "huit":
			rank = card.Huit
		case "9", "neuf":
			rank = card.Neuf
		case "10", "dix":
			rank = card.Dix
		case "valet", "jack", "j":
			rank = card.Valet
		case "dame", "queen", "q":
			rank = card.Dame
		case "roi", "king", "k":
			rank = card.Roi
		case "as", "ace", "a":
			rank = card.As
		default:
			// Fallback parse integer
			val, err := strconv.Atoi(dtoCard.RankName)
			if err == nil && card.Rank(val).IsValid() {
				rank = card.Rank(val)
			} else {
				return card.Card{}, fmt.Errorf("invalid card rank: %d (%s)", dtoCard.Rank, dtoCard.RankName)
			}
		}
	}

	return card.NewCard(suit, rank), nil
}

func (s *MatchService) evictExpiredSessionsLocked(now time.Time) {
	for id, sess := range s.sessions {
		sess.mu.Lock()
		expired := now.Sub(sess.lastActivity) > sessionTTL
		sess.mu.Unlock()
		if expired {
			delete(s.sessions, id)
		}
	}
}

func sanitizePlayerName(raw string) string {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return "Player"
	}
	var b strings.Builder
	count := 0
	for _, r := range trimmed {
		if unicode.IsControl(r) {
			continue
		}
		b.WriteRune(r)
		count++
		if count >= maxPlayerNameLen {
			break
		}
	}
	res := strings.TrimSpace(b.String())
	if res == "" {
		return "Player"
	}
	return res
}

func generateUUID() string {
	b := make([]byte, 16)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}
