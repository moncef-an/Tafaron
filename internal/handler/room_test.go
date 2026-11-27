package handler_test

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/moncef-an/Tafaron/internal/dto"
	"github.com/moncef-an/Tafaron/internal/history"
	"github.com/moncef-an/Tafaron/internal/server"
	"github.com/moncef-an/Tafaron/internal/stats"
)

func newTestServer(t *testing.T) *httptest.Server {
	t.Helper()
	router := server.NewRouter(server.Dependencies{
		StatsRepo:   stats.NewMemoryRepository(),
		HistoryRepo: history.NewMemoryRepository(),
	})
	return httptest.NewServer(router)
}

func postJSON(t *testing.T, url string, payload any, out any) (int, string) {
	t.Helper()
	var bodyBytes []byte
	if payload != nil {
		var err error
		bodyBytes, err = json.Marshal(payload)
		if err != nil {
			t.Fatalf("marshal payload: %v", err)
		}
	}
	resp, err := http.Post(url, "application/json", bytes.NewReader(bodyBytes))
	if err != nil {
		t.Fatalf("POST %s failed: %v", url, err)
	}
	defer resp.Body.Close()

	var raw bytes.Buffer
	if _, err := raw.ReadFrom(resp.Body); err != nil {
		t.Fatalf("read response body: %v", err)
	}

	if out != nil && resp.StatusCode >= 200 && resp.StatusCode < 300 {
		if err := json.Unmarshal(raw.Bytes(), out); err != nil {
			t.Fatalf("decode response JSON (%s): %v", raw.String(), err)
		}
	}
	return resp.StatusCode, raw.String()
}

func TestRoom_CreatePublicAndPrivate(t *testing.T) {
	srv := newTestServer(t)
	defer srv.Close()

	// Invalid visibility rejected
	status, _ := postJSON(t, srv.URL+"/api/v1/rooms", dto.CreateRoomRequest{
		Visibility: "secret",
		Mode:       "standard_24",
		PlayerID:   "p1",
		PlayerName: "Alice",
	}, nil)
	if status != http.StatusBadRequest {
		t.Fatalf("expected 400 for invalid visibility, got %d", status)
	}

	// Create public room
	var pub dto.RoomDTO
	status, body := postJSON(t, srv.URL+"/api/v1/rooms", dto.CreateRoomRequest{
		Visibility: "public",
		Mode:       "quick_6",
		PlayerID:   "p1",
		PlayerName: "Alice",
	}, &pub)
	if status != http.StatusCreated {
		t.Fatalf("expected 201 for public room, got %d (%s)", status, body)
	}
	if pub.Visibility != "public" || pub.Status != "waiting" || pub.MaxPlayers != 4 {
		t.Fatalf("unexpected public room metadata: %+v", pub)
	}
	if len(pub.Code) != 6 || pub.Code != strings.ToUpper(pub.Code) {
		t.Fatalf("expected 6-char uppercase code, got %q", pub.Code)
	}
	if len(pub.Players) != 1 || !pub.Players[0].IsHost || pub.HostPlayerID != "p1" {
		t.Fatalf("expected creator as host player 0, got %+v", pub.Players)
	}

	// Create private room
	var priv dto.RoomDTO
	status, body = postJSON(t, srv.URL+"/api/v1/rooms", dto.CreateRoomRequest{
		Visibility: "private",
		Mode:       "standard_24",
		PlayerID:   "p2",
		PlayerName: "Bob",
	}, &priv)
	if status != http.StatusCreated {
		t.Fatalf("expected 201 for private room, got %d (%s)", status, body)
	}
	if priv.Visibility != "private" || priv.Code == pub.Code {
		t.Fatalf("unexpected private room: %+v", priv)
	}

	// List public rooms should only return the public room
	resp, err := http.Get(srv.URL + "/api/v1/rooms/public")
	if err != nil {
		t.Fatalf("GET /rooms/public failed: %v", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 OK, got %d", resp.StatusCode)
	}
	var list dto.PublicRoomsResponse
	if err := json.NewDecoder(resp.Body).Decode(&list); err != nil {
		t.Fatalf("decode public rooms: %v", err)
	}
	if len(list.Rooms) != 1 || list.Rooms[0].RoomID != pub.RoomID {
		t.Fatalf("expected only 1 public room (%s), got %+v", pub.RoomID, list.Rooms)
	}
}

func TestRoom_PublicMatchmakingPairsUpToFour(t *testing.T) {
	srv := newTestServer(t)
	defer srv.Close()

	var firstRoomID string
	for i := 1; i <= 4; i++ {
		var rm dto.RoomDTO
		pid := "mm-p" + string(rune('0'+i))
		status, body := postJSON(t, srv.URL+"/api/v1/rooms/matchmake", dto.MatchmakeRequest{
			Mode:       "quick_6",
			PlayerID:   pid,
			PlayerName: "Player" + string(rune('0'+i)),
		}, &rm)
		if status != http.StatusOK {
			t.Fatalf("matchmake %d failed: %d (%s)", i, status, body)
		}
		if i == 1 {
			firstRoomID = rm.RoomID
		} else if rm.RoomID != firstRoomID {
			t.Fatalf("expected player %d to join room %s, got %s", i, firstRoomID, rm.RoomID)
		}
		if len(rm.Players) != i {
			t.Fatalf("expected %d players in room, got %d", i, len(rm.Players))
		}
	}

	// Duplicate matchmake by same player does not add a 5th player
	var dup dto.RoomDTO
	status, _ := postJSON(t, srv.URL+"/api/v1/rooms/matchmake", dto.MatchmakeRequest{
		Mode:       "quick_6",
		PlayerID:   "mm-p2",
		PlayerName: "Player2",
	}, &dup)
	if status != http.StatusOK || dup.RoomID != firstRoomID || len(dup.Players) != 4 {
		t.Fatalf("expected idempotent matchmake for existing player, got %+v", dup)
	}

	// 5th distinct player should be placed in a new public room
	var second dto.RoomDTO
	status, body := postJSON(t, srv.URL+"/api/v1/rooms/matchmake", dto.MatchmakeRequest{
		Mode:       "quick_6",
		PlayerID:   "mm-p5",
		PlayerName: "Player5",
	}, &second)
	if status != http.StatusOK {
		t.Fatalf("matchmake 5 failed: %d (%s)", status, body)
	}
	if second.RoomID == firstRoomID || len(second.Players) != 1 {
		t.Fatalf("expected 5th player in a new room of size 1, got %+v", second)
	}
}

func TestRoom_PrivateJoinByCode_StartValidation_And_FullRoom(t *testing.T) {
	srv := newTestServer(t)
	defer srv.Close()

	// Create private room
	var room dto.RoomDTO
	status, body := postJSON(t, srv.URL+"/api/v1/rooms", dto.CreateRoomRequest{
		Visibility: "private",
		Mode:       "quick_6",
		PlayerID:   "host-1",
		PlayerName: "Host",
	}, &room)
	if status != http.StatusCreated {
		t.Fatalf("create room failed: %d (%s)", status, body)
	}

	// Unknown code returns 404
	status, _ = postJSON(t, srv.URL+"/api/v1/rooms/join", dto.JoinRoomRequest{
		Code:       "ZZZZZZ",
		PlayerID:   "p2",
		PlayerName: "P2",
	}, nil)
	if status != http.StatusNotFound {
		t.Fatalf("expected 404 for unknown code, got %d", status)
	}

	// Starting with < 4 players must fail with clear message
	status, errBody := postJSON(t, srv.URL+"/api/v1/rooms/"+room.RoomID+"/start", dto.RoomActionRequest{
		PlayerID: "host-1",
	}, nil)
	if status != http.StatusBadRequest {
		t.Fatalf("expected 400 when starting with 1/4 players, got %d (%s)", status, errBody)
	}
	if !strings.Contains(errBody, "Exactly 4 players are required to start (currently 1/4).") {
		t.Fatalf("expected clear 4-player error message, got %s", errBody)
	}

	// Join players 2, 3, 4 (case-insensitive code)
	for _, p := range []struct{ id, name string }{
		{"p2", "Player2"},
		{"p3", "Player3"},
		{"p4", "Player4"},
	} {
		var joined dto.RoomDTO
		status, body = postJSON(t, srv.URL+"/api/v1/rooms/join", dto.JoinRoomRequest{
			Code:       strings.ToLower(room.Code),
			PlayerID:   p.id,
			PlayerName: p.name,
		}, &joined)
		if status != http.StatusOK {
			t.Fatalf("join %s failed: %d (%s)", p.id, status, body)
		}
		room = joined
	}
	if len(room.Players) != 4 {
		t.Fatalf("expected 4 players, got %d", len(room.Players))
	}

	// 5th player attempting to join full room must fail
	status, fullBody := postJSON(t, srv.URL+"/api/v1/rooms/join", dto.JoinRoomRequest{
		Code:       room.Code,
		PlayerID:   "p5",
		PlayerName: "Player5",
	}, nil)
	if status != http.StatusConflict {
		t.Fatalf("expected 409 Conflict for full room, got %d (%s)", status, fullBody)
	}
	if !strings.Contains(fullBody, "Room is full (4/4 players). Cannot exceed 4 players.") {
		t.Fatalf("expected full room error message, got %s", fullBody)
	}

	// Now start with 4 players -> succeeds and creates match
	var started dto.RoomDTO
	status, body = postJSON(t, srv.URL+"/api/v1/rooms/"+room.RoomID+"/start", dto.RoomActionRequest{
		PlayerID: "host-1",
	}, &started)
	if status != http.StatusOK {
		t.Fatalf("expected 200 on start with 4 players, got %d (%s)", status, body)
	}
	if started.Status != "started" || started.MatchID == "" {
		t.Fatalf("expected started room with match_id, got %+v", started)
	}

	// Verify created match is accessible via /api/v1/matches/{match_id}
	mResp, err := http.Get(srv.URL + "/api/v1/matches/" + started.MatchID)
	if err != nil {
		t.Fatalf("GET /matches/%s failed: %v", started.MatchID, err)
	}
	defer mResp.Body.Close()
	if mResp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 for created match, got %d", mResp.StatusCode)
	}
}

func TestRoom_LeaveReassignsHostAndDeletesEmpty(t *testing.T) {
	srv := newTestServer(t)
	defer srv.Close()

	var room dto.RoomDTO
	status, _ := postJSON(t, srv.URL+"/api/v1/rooms", dto.CreateRoomRequest{
		Visibility: "public",
		Mode:       "standard_24",
		PlayerID:   "h1",
		PlayerName: "Host1",
	}, &room)
	if status != http.StatusCreated {
		t.Fatalf("create room failed: %d", status)
	}

	status, _ = postJSON(t, srv.URL+"/api/v1/rooms/join", dto.JoinRoomRequest{
		Code:       room.Code,
		PlayerID:   "p2",
		PlayerName: "Player2",
	}, &room)
	if status != http.StatusOK {
		t.Fatalf("join failed: %d", status)
	}

	// Host leaves -> p2 becomes host
	status, body := postJSON(t, srv.URL+"/api/v1/rooms/"+room.RoomID+"/leave", dto.RoomActionRequest{
		PlayerID: "h1",
	}, &room)
	if status != http.StatusOK {
		t.Fatalf("leave failed: %d (%s)", status, body)
	}
	if room.HostPlayerID != "p2" || len(room.Players) != 1 || !room.Players[0].IsHost {
		t.Fatalf("expected p2 to become host, got %+v", room)
	}

	// Last player leaves -> room deleted
	status, _ = postJSON(t, srv.URL+"/api/v1/rooms/"+room.RoomID+"/leave", dto.RoomActionRequest{
		PlayerID: "p2",
	}, nil)
	if status != http.StatusOK {
		t.Fatalf("last leave failed: %d", status)
	}

	getResp, err := http.Get(srv.URL + "/api/v1/rooms/" + room.RoomID)
	if err != nil {
		t.Fatalf("GET /rooms/%s failed: %v", room.RoomID, err)
	}
	defer getResp.Body.Close()
	if getResp.StatusCode != http.StatusNotFound {
		t.Fatalf("expected 404 after room emptied, got %d", getResp.StatusCode)
	}
}
