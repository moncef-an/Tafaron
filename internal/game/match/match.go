package match

import (
	"errors"
	"fmt"
	"sort"
	"sync"

	"github.com/moncef-an/Tafaron/internal/game/bot"
	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/deck"
	"github.com/moncef-an/Tafaron/internal/game/game"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

var (
	ErrMatchAlreadyStarted = errors.New("match has already started")
	ErrMatchNotStarted     = errors.New("match has not started yet")
	ErrMatchFinished       = errors.New("match is already finished")
	ErrDealInProgress      = errors.New("current deal is still in progress")
	ErrInvalidMode         = errors.New("invalid match mode")
	ErrNotAnnouncerTurn    = errors.New("not announcer's turn to select contract")
)

type MatchMode int

const (
	ModeStandard24 MatchMode = iota + 1 // 4 series × 6 contracts = 24 deals
	ModeQuick6                          // 1 series × 6 contracts = 6 deals
)

func (m MatchMode) String() string {
	switch m {
	case ModeStandard24:
		return "Standard (24 Deals)"
	case ModeQuick6:
		return "Quick (6 Deals)"
	default:
		return fmt.Sprintf("UnknownMode (%d)", m)
	}
}

type MatchStatus int

const (
	MatchPending MatchStatus = iota + 1
	MatchInProgress
	MatchFinished
)

func (s MatchStatus) String() string {
	switch s {
	case MatchPending:
		return "Pending"
	case MatchInProgress:
		return "InProgress"
	case MatchFinished:
		return "Finished"
	default:
		return fmt.Sprintf("UnknownStatus (%d)", s)
	}
}

// DealRecord stores the outcome and scores of a completed deal.
type DealRecord struct {
	DealNumber   int // 1-based (1..24 or 1..6)
	SeriesNumber int // 1-based (1..4 or 1)
	Announcer    player.Position
	Contract     contract.Contract
	DealScores   [4]int // Points earned in this specific deal
	RunningTotal [4]int // Cumulative match scores after this deal
}

// PlayerRanking represents a player's final placement in the match.
type PlayerRanking struct {
	Position player.Position
	PlayerID string
	Name     string
	Score    int
	Rank     int // 1..4 (supports ties, e.g. 1, 1, 3, 4)
}

// MatchConfig provides initialization parameters for a match.
type MatchConfig struct {
	ID           string
	Mode         MatchMode
	Players      [4]player.Player
	Bots         [4]bot.Bot // nil entries represent human players
	InitialDeck  deck.Deck  // optional deck for deterministic testing
	AnnouncerPos player.Position // for Quick mode: starting announcer
}

// Match orchestrates the multi-deal lifecycle of a Tafaron match.
type Match struct {
	id              string
	mode            MatchMode
	status          MatchStatus
	players         [4]player.Player
	bots            [4]bot.Bot
	shuffler        player.Position
	announcersOrder [4]player.Position
	currentSeries   int // 0-based
	currentDealNum  int // 1-based (1..24 or 1..6)
	playedContracts map[player.Position]map[contract.Contract]bool
	currentGame     *game.Game
	history         []DealRecord
	initialDeck     deck.Deck
	mu              sync.Mutex
}

// NewMatch initializes a match according to the provided configuration.
func NewMatch(cfg MatchConfig) (*Match, error) {
	if cfg.Mode != ModeStandard24 && cfg.Mode != ModeQuick6 {
		return nil, ErrInvalidMode
	}

	allPos := []player.Position{player.North, player.East, player.South, player.West}
	played := make(map[player.Position]map[contract.Contract]bool, 4)
	for _, pos := range allPos {
		played[pos] = make(map[contract.Contract]bool)
	}

	m := &Match{
		id:              cfg.ID,
		mode:            cfg.Mode,
		status:          MatchPending,
		players:         cfg.Players,
		bots:            cfg.Bots,
		currentSeries:   0,
		currentDealNum:  0,
		playedContracts: played,
		history:         make([]DealRecord, 0, 24),
		initialDeck:     cfg.InitialDeck,
	}

	for i := range m.players {
		m.players[i].Score = 0
	}

	if cfg.Mode == ModeQuick6 {
		// Quick mode: designated announcer plays 1 series
		startPos := cfg.AnnouncerPos
		if !startPos.IsValid() {
			startPos = player.North
		}
		m.announcersOrder = [4]player.Position{
			startPos,
			player.NextPosition(startPos),
			player.NextPosition(player.NextPosition(startPos)),
			player.NextPosition(player.NextPosition(player.NextPosition(startPos))),
		}
		m.shuffler = m.announcersOrder[3]
	}

	return m, nil
}

// Start begins the match lifecycle.
// In ModeStandard24, it determines the shuffler & first announcer via the King of Hearts rule.
func (m *Match) Start() error {
	m.mu.Lock()
	defer m.mu.Unlock()

	if m.status != MatchPending {
		return ErrMatchAlreadyStarted
	}

	if m.mode == ModeStandard24 {
		// Shuffler determination: deal 8 cards to each player
		setupDeck := m.initialDeck
		if len(setupDeck) != 32 {
			setupDeck = deck.NewDeck()
			setupDeck.Shuffle()
		}
		hands, err := setupDeck.Deal()
		if err != nil {
			return fmt.Errorf("initial setup deal: %w", err)
		}

		firstAnnouncer, err := game.DetermineFirstAnnouncer(hands)
		if err != nil {
			return fmt.Errorf("determine first announcer: %w", err)
		}

		// Shuffler is the last announcer (player preceding first announcer)
		// 1st: firstAnnouncer
		// 2nd: NextPosition(1st)
		// 3rd: NextPosition(2nd)
		// 4th: NextPosition(3rd) == shuffler
		a1 := firstAnnouncer
		a2 := player.NextPosition(a1)
		a3 := player.NextPosition(a2)
		a4 := player.NextPosition(a3)

		m.announcersOrder = [4]player.Position{a1, a2, a3, a4}
		m.shuffler = a4
	}

	m.status = MatchInProgress
	return m.startNextDealLocked()
}

// startNextDealLocked starts a new deal in the match. Caller must hold m.mu.
func (m *Match) startNextDealLocked() error {
	m.currentDealNum++
	announcer := m.currentAnnouncerLocked()

	// Reset any bot states between deals
	for _, b := range m.bots {
		if b != nil {
			b.Reset()
		}
	}

	// Prepare fresh Game instance with current player names and cumulative scores
	g := game.NewGame(m.players)
	g.Announcer = announcer

	// Carry over played contracts within the series so RemainingContracts works accurately
	for pos, contracts := range m.playedContracts {
		for c, wasPlayed := range contracts {
			if wasPlayed {
				g.PlayedContracts[pos][c] = true
			}
		}
	}

	// Deal 8 fresh cards
	d := deck.NewDeck()
	d.Shuffle()
	if err := g.DealCards(d); err != nil {
		return fmt.Errorf("deal cards: %w", err)
	}

	m.currentGame = g
	return nil
}

func (m *Match) currentAnnouncerLocked() player.Position {
	return m.announcersOrder[m.currentSeries]
}

// ID returns the unique match identifier.
func (m *Match) ID() string {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.id
}

// Mode returns the match mode (ModeStandard24 or ModeQuick6).
func (m *Match) Mode() MatchMode {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.mode
}

// CurrentAnnouncer returns the position of the player who leads the current series.
func (m *Match) CurrentAnnouncer() player.Position {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.currentAnnouncerLocked()
}

// CurrentGame returns the active Game instance.
func (m *Match) CurrentGame() *game.Game {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.currentGame
}

// BotAt returns the Bot assigned to pos, or nil if the seat is human-controlled or invalid.
func (m *Match) BotAt(pos player.Position) bot.Bot {
	if !pos.IsValid() {
		return nil
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.bots[pos]
}

// CurrentDealNumber returns the 1-based deal count (e.g. 1 to 24).
func (m *Match) CurrentDealNumber() int {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.currentDealNum
}

// CurrentSeriesNumber returns the 1-based series count (e.g. 1 to 4).
func (m *Match) CurrentSeriesNumber() int {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.currentSeries + 1
}

// TotalDeals returns the total number of deals for this match mode (24 or 6).
func (m *Match) TotalDeals() int {
	if m.mode == ModeStandard24 {
		return 24
	}
	return 6
}

// TotalSeries returns the total number of series (4 or 1).
func (m *Match) TotalSeries() int {
	if m.mode == ModeStandard24 {
		return 4
	}
	return 1
}

// Status returns the current match status.
func (m *Match) Status() MatchStatus {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.status
}

// IsFinished returns true if all deals in the match have concluded.
func (m *Match) IsFinished() bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.status == MatchFinished
}

// History returns a copy of all completed deal records.
func (m *Match) History() []DealRecord {
	m.mu.Lock()
	defer m.mu.Unlock()
	historyCopy := make([]DealRecord, len(m.history))
	copy(historyCopy, m.history)
	return historyCopy
}

// RemainingContracts returns which contracts the active announcer can announce.
func (m *Match) RemainingContracts() []contract.Contract {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.currentGame == nil {
		return nil
	}
	return m.currentGame.RemainingContracts(m.currentAnnouncerLocked())
}

// SelectContract selects a contract for the current deal.
func (m *Match) SelectContract(pos player.Position, c contract.Contract) error {
	m.mu.Lock()
	defer m.mu.Unlock()

	if m.status != MatchInProgress {
		return ErrMatchNotStarted
	}
	announcer := m.currentAnnouncerLocked()
	if pos != announcer {
		return ErrNotAnnouncerTurn
	}

	if err := m.currentGame.SelectContract(c); err != nil {
		return err
	}
	m.playedContracts[announcer][c] = true
	return nil
}

// AutoSelectContract selects a contract automatically using the announcer's Bot AI if the announcer is a bot.
func (m *Match) AutoSelectContract() (contract.Contract, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	if m.status != MatchInProgress {
		return 0, ErrMatchNotStarted
	}
	announcer := m.currentAnnouncerLocked()
	announcerBot := m.bots[announcer]
	if announcerBot == nil {
		return 0, errors.New("announcer is a human player, auto-selection disabled")
	}

	remaining := m.currentGame.RemainingContracts(announcer)
	hand := m.currentGame.Players[announcer].Hand

	chosen, err := announcerBot.SelectContract(remaining, hand)
	if err != nil {
		return 0, err
	}

	if err := m.currentGame.SelectContract(chosen); err != nil {
		return 0, err
	}
	m.playedContracts[announcer][chosen] = true

	return chosen, nil
}

// PlayTurn executes a turn for player pos.
func (m *Match) PlayTurn(pos player.Position, act bot.BotAction) error {
	m.mu.Lock()
	defer m.mu.Unlock()

	if m.status != MatchInProgress {
		return ErrMatchNotStarted
	}
	if m.currentGame == nil {
		return errors.New("no active deal in match")
	}

	switch act.Type {
	case bot.ActionPlayCard:
		return m.currentGame.PlayCard(pos, act.Card)
	case bot.ActionPlayReussiteOpening:
		return m.currentGame.PlayReussiteOpening(pos, act.Card)
	case bot.ActionPlayReussiteCard:
		return m.currentGame.PlayReussiteCard(pos, act.Card)
	case bot.ActionPassReussite:
		return m.currentGame.PassReussite(pos)
	default:
		return fmt.Errorf("invalid action type %v", act.Type)
	}
}

// StepBotTurns continuously executes bot turns until a human turn is reached or the deal finishes.
// Returns the number of bot actions executed.
func (m *Match) StepBotTurns() (int, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	if m.status != MatchInProgress || m.currentGame == nil {
		return 0, ErrMatchNotStarted
	}

	actionsExecuted := 0
	for m.currentGame.Status == game.Playing {
		curr := m.currentGame.CurrentTurn
		currentBot := m.bots[curr]
		if currentBot == nil {
			// Human player's turn to act
			break
		}

		if err := bot.PlayTurn(currentBot, m.currentGame, curr); err != nil {
			return actionsExecuted, fmt.Errorf("bot turn error for %v: %w", curr, err)
		}
		actionsExecuted++
	}

	return actionsExecuted, nil
}

// FinishDeal finalizes the currently completed deal, records scores, and advances the match.
func (m *Match) FinishDeal() error {
	m.mu.Lock()
	defer m.mu.Unlock()

	if m.status != MatchInProgress {
		return ErrMatchNotStarted
	}
	if m.currentGame == nil || m.currentGame.Status != game.DealFinished {
		return ErrDealInProgress
	}

	// Calculate deal points scored in this deal
	var dealPoints [4]int
	var runningTotals [4]int
	for i := 0; i < 4; i++ {
		// New score on currentGame minus previous match score
		dealPts := m.currentGame.Players[i].Score - m.players[i].Score
		dealPoints[i] = dealPts
		m.players[i].Score = m.currentGame.Players[i].Score
		runningTotals[i] = m.players[i].Score
	}

	record := DealRecord{
		DealNumber:   m.currentDealNum,
		SeriesNumber: m.currentSeries + 1,
		Announcer:    m.currentAnnouncerLocked(),
		Contract:     m.currentGame.CurrentContract,
		DealScores:   dealPoints,
		RunningTotal: runningTotals,
	}
	m.history = append(m.history, record)

	// Check if this series has completed (6 contracts played by this announcer)
	if m.currentDealNum%6 == 0 {
		m.currentSeries++
	}

	// Check if entire match is finished
	maxDeals := m.TotalDeals()
	if m.currentDealNum >= maxDeals {
		m.status = MatchFinished
		m.currentGame = nil
		return nil
	}

	// Start next deal
	return m.startNextDealLocked()
}

// Rankings computes player placement descending by cumulative score, accepting ties.
func (m *Match) Rankings() []PlayerRanking {
	m.mu.Lock()
	defer m.mu.Unlock()

	rankings := make([]PlayerRanking, 4)
	for i := 0; i < 4; i++ {
		p := m.players[i]
		rankings[i] = PlayerRanking{
			Position: p.Position,
			PlayerID: p.ID,
			Name:     p.Name,
			Score:    p.Score,
		}
	}

	// Sort descending by score
	sort.SliceStable(rankings, func(i, j int) bool {
		return rankings[i].Score > rankings[j].Score
	})

	// Assign 1st..4th ranks with tie acceptance
	currentRank := 1
	for i := 0; i < 4; i++ {
		if i > 0 && rankings[i].Score < rankings[i-1].Score {
			currentRank = i + 1
		}
		rankings[i].Rank = currentRank
	}

	return rankings
}

// Winner returns the 1st place player.
func (m *Match) Winner() PlayerRanking {
	ranks := m.Rankings()
	return ranks[0]
}
