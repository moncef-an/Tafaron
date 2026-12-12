package service_test

import (
	"context"
	"errors"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/moncef-an/Tafaron/internal/dto"
	"github.com/moncef-an/Tafaron/internal/history"
	"github.com/moncef-an/Tafaron/internal/service"
	"github.com/moncef-an/Tafaron/internal/stats"
)

func TestRoomService_ConcurrentJoinRespectsFourPlayerCap(t *testing.T) {
	ctx := context.Background()
	matchSvc := service.NewMatchService(stats.NewMemoryRepository(), history.NewMemoryRepository())
	roomSvc := service.NewRoomService(matchSvc)

	created, err := roomSvc.CreateRoom(ctx, dto.CreateRoomRequest{
		Visibility: "private",
		Mode:       "quick_6",
		PlayerID:   "host",
		PlayerName: "Host",
	})
	if err != nil {
		t.Fatalf("CreateRoom failed: %v", err)
	}

	// Fill seats 2 and 3.
	for _, pid := range []string{"p2", "p3"} {
		if _, err := roomSvc.JoinRoomByCode(ctx, dto.JoinRoomRequest{
			Code:       created.Code,
			PlayerID:   pid,
			PlayerName: pid,
		}); err != nil {
			t.Fatalf("Join %s failed: %v", pid, err)
		}
	}

	// 10 goroutines race for the single remaining 4th slot.
	const racers = 10
	var start sync.WaitGroup
	start.Add(1)
	var done sync.WaitGroup
	var wins atomic.Int32
	var fullErrors atomic.Int32

	for i := 0; i < racers; i++ {
		done.Add(1)
		go func(idx int) {
			defer done.Done()
			start.Wait()
			pid := "racer-" + string(rune('a'+idx))
			_, err := roomSvc.JoinRoomByCode(ctx, dto.JoinRoomRequest{
				Code:       created.Code,
				PlayerID:   pid,
				PlayerName: pid,
			})
			if err == nil {
				wins.Add(1)
			} else if errors.Is(err, service.ErrRoomFull) {
				fullErrors.Add(1)
			} else {
				t.Errorf("unexpected join error: %v", err)
			}
		}(i)
	}

	start.Done()
	done.Wait()

	if wins.Load() != 1 || fullErrors.Load() != racers-1 {
		t.Fatalf("expected 1 winner and %d ErrRoomFull, got wins=%d full=%d", racers-1, wins.Load(), fullErrors.Load())
	}

	room, err := roomSvc.GetRoom(ctx, created.RoomID)
	if err != nil {
		t.Fatalf("GetRoom failed: %v", err)
	}
	if len(room.Players) != 4 {
		t.Fatalf("expected 4 players in room, got %d", len(room.Players))
	}
}

func TestRoomService_StartCreatesFourHumanSeatScopedMatch(t *testing.T) {
	ctx := context.Background()
	matchSvc := service.NewMatchService(stats.NewMemoryRepository(), history.NewMemoryRepository())
	roomSvc := service.NewRoomService(matchSvc)

	room, err := roomSvc.CreateRoom(ctx, dto.CreateRoomRequest{
		Visibility: "private",
		Mode:       "quick_6",
		PlayerID:   "p1",
		PlayerName: "Alice",
	})
	if err != nil {
		t.Fatalf("CreateRoom failed: %v", err)
	}

	for _, p := range []struct{ id, name string }{
		{"p2", "Bob"},
		{"p3", "Claire"},
		{"p4", "David"},
	} {
		room, err = roomSvc.JoinRoomByCode(ctx, dto.JoinRoomRequest{
			Code:       room.Code,
			PlayerID:   p.id,
			PlayerName: p.name,
		})
		if err != nil {
			t.Fatalf("Join %s failed: %v", p.id, err)
		}
	}

	// Non-host cannot start
	if _, err := roomSvc.StartRoom(ctx, room.RoomID, dto.RoomActionRequest{PlayerID: "p2"}); !errors.Is(err, service.ErrNotRoomHost) {
		t.Fatalf("expected ErrNotRoomHost for non-host, got %v", err)
	}

	started, err := roomSvc.StartRoom(ctx, room.RoomID, dto.RoomActionRequest{PlayerID: "p1"})
	if err != nil {
		t.Fatalf("StartRoom failed: %v", err)
	}

	// All 4 seats see distinct 8-card hands totaling 32 unique cards.
	seenCards := make(map[string]bool)
	var announcerID string
	var nonAnnouncerID string
	for idx, pid := range []string{"p1", "p2", "p3", "p4"} {
		st, err := matchSvc.GetMatchStateForPlayer(ctx, started.MatchID, pid)
		if err != nil {
			t.Fatalf("GetMatchStateForPlayer(%s) failed: %v", pid, err)
		}
		if st.HumanPosition != idx {
			t.Fatalf("expected %s at seat %d, got %d", pid, idx, st.HumanPosition)
		}
		if len(st.HumanHand) != 8 {
			t.Fatalf("expected 8 cards for %s, got %d", pid, len(st.HumanHand))
		}
		for _, c := range st.HumanHand {
			seenCards[c.Short] = true
		}
		if st.Announcer == st.HumanPosition {
			announcerID = pid
		} else {
			nonAnnouncerID = pid
		}
	}
	if len(seenCards) != 32 {
		t.Fatalf("expected 32 unique cards across 4 human seats, got %d", len(seenCards))
	}

	// Outsider cannot inspect or act
	if _, err := matchSvc.GetMatchStateForPlayer(ctx, started.MatchID, "intruder"); !errors.Is(err, service.ErrPlayerNotInMatch) {
		t.Fatalf("expected ErrPlayerNotInMatch for intruder, got %v", err)
	}

	// Non-announcer cannot pick contract
	if _, err := matchSvc.SelectContractForPlayer(ctx, started.MatchID, nonAnnouncerID, dto.SelectContractRequest{Contract: "roi_de_coeur"}); err == nil {
		t.Fatal("expected error when non-announcer attempts to select contract")
	}

	// Announcer selects contract -> announcer leads deal
	sel, err := matchSvc.SelectContractForPlayer(ctx, started.MatchID, announcerID, dto.SelectContractRequest{Contract: "roi_de_coeur"})
	if err != nil {
		t.Fatalf("announcer SelectContractForPlayer failed: %v", err)
	}
	if !sel.MatchState.IsHumanTurn || len(sel.MatchState.LegalPlays) != 8 {
		t.Fatalf("expected announcer turn with 8 legal plays, got turn=%v legal=%d", sel.MatchState.IsHumanTurn, len(sel.MatchState.LegalPlays))
	}

	// Non-leader cannot play on announcer's turn
	if _, err := matchSvc.PlayActionForPlayer(ctx, started.MatchID, nonAnnouncerID, dto.PlayActionRequest{
		Action: "play",
		Card:   &sel.MatchState.LegalPlays[0],
	}); !errors.Is(err, service.ErrNotYourTurn) {
		t.Fatalf("expected ErrNotYourTurn for non-leader, got %v", err)
	}
}

func TestRoomService_EvictStaleRooms(t *testing.T) {
	ctx := context.Background()
	roomSvc := service.NewRoomService(nil)

	created, err := roomSvc.CreateRoom(ctx, dto.CreateRoomRequest{
		Visibility: "public",
		Mode:       "quick_6",
		PlayerID:   "p1",
		PlayerName: "Alice",
	})
	if err != nil {
		t.Fatalf("CreateRoom failed: %v", err)
	}

	// Far in the future (> 30m) should evict the waiting room.
	roomSvc.EvictStaleRooms(time.Now().Add(45 * time.Minute))

	if _, err := roomSvc.GetRoom(ctx, created.RoomID); !errors.Is(err, service.ErrRoomNotFound) {
		t.Fatalf("expected ErrRoomNotFound after eviction, got %v", err)
	}
}
