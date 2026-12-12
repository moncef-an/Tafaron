package handler_test

import (
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/gorilla/websocket"
	"github.com/moncef-an/Tafaron/internal/dto"
)

func TestWS_OnlineRoomAndFourPlayerMatchBroadcast(t *testing.T) {
	srv := newTestServer(t)
	defer srv.Close()

	// 1. Host (p1) creates a private room.
	var room dto.RoomDTO
	status, body := postJSON(t, srv.URL+"/api/v1/rooms", dto.CreateRoomRequest{
		Visibility: "private",
		Mode:       "quick_6",
		PlayerID:   "p1",
		PlayerName: "Alice",
	}, &room)
	if status != http.StatusCreated {
		t.Fatalf("create room failed: %d (%s)", status, body)
	}

	// 2. Host subscribes to Room WebSocket.
	roomWSURL := "ws" + strings.TrimPrefix(srv.URL, "http") + "/api/v1/rooms/" + room.RoomID + "/ws"
	hostRoomConn, _, err := websocket.DefaultDialer.Dial(roomWSURL, nil)
	if err != nil {
		t.Fatalf("dial room ws failed: %v", err)
	}
	defer hostRoomConn.Close()
	_ = hostRoomConn.SetReadDeadline(time.Now().Add(5 * time.Second))

	var initRoomEvt dto.RoomWSEvent
	if err := hostRoomConn.ReadJSON(&initRoomEvt); err != nil {
		t.Fatalf("read initial room_state failed: %v", err)
	}
	if initRoomEvt.Type != "room_state" || initRoomEvt.Room == nil || len(initRoomEvt.Room.Players) != 1 {
		t.Fatalf("unexpected initial room event: %+v", initRoomEvt)
	}

	// 3. Players p2..p4 join by code and host receives player_joined events.
	for idx, pid := range []string{"p2", "p3", "p4"} {
		status, errBody := postJSON(t, srv.URL+"/api/v1/rooms/join", dto.JoinRoomRequest{
			Code:       room.Code,
			PlayerID:   pid,
			PlayerName: "Player-" + pid,
		}, nil)
		if status != http.StatusOK {
			t.Fatalf("join %s failed: %d (%s)", pid, status, errBody)
		}

		var joinEvt dto.RoomWSEvent
		if err := hostRoomConn.ReadJSON(&joinEvt); err != nil {
			t.Fatalf("read player_joined event for %s failed: %v", pid, err)
		}
		if joinEvt.Type != "player_joined" || joinEvt.Room == nil || len(joinEvt.Room.Players) != idx+2 {
			t.Fatalf("expected player_joined with %d players, got %+v", idx+2, joinEvt)
		}
	}

	// 4. Host starts the room and receives room_started with match_id.
	var started dto.RoomDTO
	status, body = postJSON(t, srv.URL+"/api/v1/rooms/"+room.RoomID+"/start", dto.RoomActionRequest{
		PlayerID: "p1",
	}, &started)
	if status != http.StatusOK || started.MatchID == "" {
		t.Fatalf("start room failed: %d (%s)", status, body)
	}

	var startedEvt dto.RoomWSEvent
	if err := hostRoomConn.ReadJSON(&startedEvt); err != nil {
		t.Fatalf("read room_started failed: %v", err)
	}
	if startedEvt.Type != "room_started" || startedEvt.MatchID != started.MatchID {
		t.Fatalf("expected room_started for %s, got %+v", started.MatchID, startedEvt)
	}

	// 5. All 4 players connect to /api/v1/matches/{match_id}/ws?player_id=p1..p4.
	conns := make(map[string]*websocket.Conn, 4)
	var announcerID string
	for i, pid := range []string{"p1", "p2", "p3", "p4"} {
		wsURL := "ws" + strings.TrimPrefix(srv.URL, "http") + "/api/v1/matches/" + started.MatchID + "/ws?player_id=" + pid
		c, _, err := websocket.DefaultDialer.Dial(wsURL, nil)
		if err != nil {
			t.Fatalf("match ws dial for %s failed: %v", pid, err)
		}
		defer c.Close()
		_ = c.SetReadDeadline(time.Now().Add(5 * time.Second))
		conns[pid] = c

		var stMsg wsTestOutbound
		if err := c.ReadJSON(&stMsg); err != nil {
			t.Fatalf("read initial match state for %s failed: %v", pid, err)
		}
		if stMsg.Type != "state" || stMsg.MatchState == nil || stMsg.MatchState.HumanPosition != i || len(stMsg.MatchState.HumanHand) != 8 {
			t.Fatalf("unexpected seat state for %s: %+v", pid, stMsg)
		}
		if stMsg.MatchState.Announcer == stMsg.MatchState.HumanPosition {
			announcerID = pid
		}
	}

	// 6. Announcer selects Roi de Coeur -> all 4 clients receive real-time broadcast.
	if err := conns[announcerID].WriteJSON(wsTestInbound{
		Type:     "select_contract",
		Contract: "roi_de_coeur",
	}); err != nil {
		t.Fatalf("announcer select_contract write failed: %v", err)
	}

	for _, pid := range []string{"p1", "p2", "p3", "p4"} {
		var upd wsTestOutbound
		if err := conns[pid].ReadJSON(&upd); err != nil {
			t.Fatalf("read contract broadcast for %s failed: %v", pid, err)
		}
		expectedType := "state"
		if pid == announcerID {
			expectedType = "action_result"
		}
		if upd.Type != expectedType || upd.MatchState == nil || upd.MatchState.Status != "playing_deal" {
			t.Fatalf("unexpected broadcast for %s: %+v", pid, upd)
		}
		if pid == announcerID && !upd.MatchState.IsHumanTurn {
			t.Fatalf("expected announcer %s to lead first card", pid)
		}
		if pid != announcerID && upd.MatchState.IsHumanTurn {
			t.Fatalf("did not expect non-announcer %s to have turn on lead", pid)
		}
	}
}
