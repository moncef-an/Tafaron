package history

import (
	"context"
	"sort"
	"sync"
)

// MemoryRepository stores match history in memory for offline play.
type MemoryRepository struct {
	mu      sync.RWMutex
	matches map[string]*MatchRecord
}

// NewMemoryRepository constructs a new in-memory history repository.
func NewMemoryRepository() *MemoryRepository {
	return &MemoryRepository{
		matches: make(map[string]*MatchRecord),
	}
}

func (m *MemoryRepository) SaveMatch(_ context.Context, record *MatchRecord) error {
	m.mu.Lock()
	defer m.mu.Unlock()

	recCopy := *record
	// Deep copy slices
	recCopy.Participants = make([]ParticipantRecord, len(record.Participants))
	copy(recCopy.Participants, record.Participants)
	recCopy.Deals = make([]DealHistoryRecord, len(record.Deals))
	copy(recCopy.Deals, record.Deals)

	m.matches[record.ID] = &recCopy
	return nil
}

func (m *MemoryRepository) GetMatch(_ context.Context, matchID string) (*MatchRecord, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()

	rec, ok := m.matches[matchID]
	if !ok {
		return nil, ErrMatchNotFound
	}

	recCopy := *rec
	return &recCopy, nil
}

func (m *MemoryRepository) ListMatchesByPlayer(_ context.Context, playerID string, limit, offset int) ([]*MatchRecord, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()

	var matching []*MatchRecord
	for _, rec := range m.matches {
		for _, p := range rec.Participants {
			if p.PlayerID == playerID {
				recCopy := *rec
				matching = append(matching, &recCopy)
				break
			}
		}
	}

	// Sort descending by FinishedAt
	sort.SliceStable(matching, func(i, j int) bool {
		return matching[i].FinishedAt.After(matching[j].FinishedAt)
	})

	if offset >= len(matching) {
		return []*MatchRecord{}, nil
	}

	end := offset + limit
	if limit <= 0 || end > len(matching) {
		end = len(matching)
	}

	return matching[offset:end], nil
}
