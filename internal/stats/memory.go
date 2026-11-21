package stats

import (
	"context"
	"sync"
	"time"
)

// MemoryRepository provides a thread-safe, in-memory implementation of stats.Repository for offline use.
type MemoryRepository struct {
	mu    sync.RWMutex
	stats map[string]map[GameCategory]*PlayerStats
}

// NewMemoryRepository constructs a ready-to-use MemoryRepository.
func NewMemoryRepository() *MemoryRepository {
	return &MemoryRepository{
		stats: make(map[string]map[GameCategory]*PlayerStats),
	}
}

func (m *MemoryRepository) GetStats(_ context.Context, playerID string, category GameCategory) (*PlayerStats, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()

	userStats, ok := m.stats[playerID]
	if !ok {
		return nil, ErrStatsNotFound
	}

	st, ok := userStats[category]
	if !ok {
		return nil, ErrStatsNotFound
	}

	copyStat := *st
	return &copyStat, nil
}

func (m *MemoryRepository) GetAllStats(_ context.Context, playerID string) ([]*PlayerStats, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()

	userStats, ok := m.stats[playerID]
	if !ok {
		return []*PlayerStats{}, nil
	}

	result := make([]*PlayerStats, 0, len(userStats))
	for _, st := range userStats {
		copyStat := *st
		result = append(result, &copyStat)
	}

	return result, nil
}

func (m *MemoryRepository) RecordMatchOutcome(_ context.Context, playerID string, category GameCategory, isWinner bool, matchScore int, dealsPlayed int) error {
	m.mu.Lock()
	defer m.mu.Unlock()

	if m.stats[playerID] == nil {
		m.stats[playerID] = make(map[GameCategory]*PlayerStats)
	}

	st := m.stats[playerID][category]
	if st == nil {
		st = &PlayerStats{
			PlayerID:      playerID,
			Category:      category,
			MatchesPlayed: 0,
			MatchesWon:    0,
			DealsPlayed:   0,
			TotalPoints:   0,
			BestScore:     matchScore,
			UpdatedAt:     time.Now(),
		}
		m.stats[playerID][category] = st
	}

	st.MatchesPlayed++
	if isWinner {
		st.MatchesWon++
	}
	st.DealsPlayed += dealsPlayed
	st.TotalPoints += matchScore
	if st.MatchesPlayed == 1 || matchScore > st.BestScore {
		st.BestScore = matchScore
	}
	st.UpdatedAt = time.Now()

	return nil
}
