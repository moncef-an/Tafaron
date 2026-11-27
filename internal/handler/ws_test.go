package handler_test

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gorilla/websocket"
	"github.com/moncef-an/Tafaron/internal/dto"
	"github.com/moncef-an/Tafaron/internal/handler"
	"github.com/moncef-an/Tafaron/internal/history"
	"github.com/moncef-an/Tafaron/internal/server"
	"github.com/moncef-an/Tafaron/internal/stats"
)

type wsTestInbound struct {
	Type     string       `json:"type"`
	Contract string       `json:"contract,omitempty"`
	Action   string       `json:"action,omitempty"`
	Card     *dto.CardDTO `json:"card,omitempty"`
}

type wsTestOutbound struct {
	Type       string                  `json:"type"`
	Action     string                  `json:"action,omitempty"`
	BotEvents  []dto.BotEventDTO       `json:"bot_events,omitempty"`
	MatchState *dto.MatchStateResponse `json:"match_state,omitempty"`
	Error      string                  `json:"error,omitempty"`
}

func TestWS_UnknownMatchReturns404(t *testing.T) {
	_ = handler.NewWSHandler // ensure handler.NewWSHandler exists (TDD Red)
	statsRepo := stats.NewMemoryRepository()
	historyRepo := history.NewMemoryRepository()
	srv := httptest.NewServer(server.NewRouter(server.Dependencies{
		StatsRepo:   statsRepo,
		HistoryRepo: historyRepo,
	}))
	defer srv.Close()

	wsURL := "ws" + strings.TrimPrefix(srv.URL, "http") + "/api/v1/matches/nonexistent-match/ws"
	_, resp, err := websocket.DefaultDialer.Dial(wsURL, nil)
	if err == nil {
		t.Fatal("expected dial to fail for unknown match")
	}
	if resp == nil || resp.StatusCode != http.StatusNotFound {
		status := 0
		if resp != nil {
			status = resp.StatusCode
		}
		t.Fatalf("expected 404 Not Found, got %d (err: %v)", status, err)
	}
}

func TestWS_RoiDeCoeurFullDeal(t *testing.T) {
	router := server.NewRouter(server.Dependencies{
		StatsRepo:   stats.NewMemoryRepository(),
		HistoryRepo: history.NewMemoryRepository(),
	})
	srv := httptest.NewServer(router)
	defer srv.Close()

	// Create match via HTTP on the router's MatchService so it's in the router's session map
	createReq := `{"mode":"quick_6","category":"offline_player","player_name":"Tester","player_position":0,"bot_difficulty":"player"}`
	resp, err := http.Post(srv.URL+"/api/v1/matches", "application/json", strings.NewReader(createReq))
	if err != nil {
		t.Fatalf("POST /matches failed: %v", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusCreated {
		t.Fatalf("expected 201 Created, got %d", resp.StatusCode)
	}

	var created dto.MatchStateResponse
	if err := json.NewDecoder(resp.Body).Decode(&created); err != nil {
		t.Fatalf("decode created match failed: %v", err)
	}

	wsURL := "ws" + strings.TrimPrefix(srv.URL, "http") + "/api/v1/matches/" + created.MatchID + "/ws"
	conn, _, err := websocket.DefaultDialer.Dial(wsURL, nil)
	if err != nil {
		t.Fatalf("WebSocket dial failed: %v", err)
	}
	defer conn.Close()

	_ = conn.SetReadDeadline(time.Now().Add(5 * time.Second))

	// 1. Expect initial state message
	var initMsg wsTestOutbound
	if err := conn.ReadJSON(&initMsg); err != nil {
		t.Fatalf("read initial state failed: %v", err)
	}
	if initMsg.Type != "state" || initMsg.MatchState == nil {
		t.Fatalf("expected initial state message, got %+v", initMsg)
	}
	if initMsg.MatchState.Status != "waiting_contract" {
		t.Fatalf("expected waiting_contract, got %s", initMsg.MatchState.Status)
	}

	// 2. Select Roi de Coeur contract over WebSocket
	if err := conn.WriteJSON(wsTestInbound{
		Type:     "select_contract",
		Contract: "roi_de_coeur",
	}); err != nil {
		t.Fatalf("write select_contract failed: %v", err)
	}

	var contractResp wsTestOutbound
	if err := conn.ReadJSON(&contractResp); err != nil {
		t.Fatalf("read select_contract response failed: %v", err)
	}
	if contractResp.Type != "action_result" || contractResp.MatchState == nil {
		t.Fatalf("expected action_result, got %+v", contractResp)
	}
	if contractResp.MatchState.ActiveContract == nil || contractResp.MatchState.ActiveContract.ID != 1 {
		t.Fatalf("expected active contract RoiDeCoeur (1), got %+v", contractResp.MatchState.ActiveContract)
	}

	// 3. Play all 8 tricks of Roi de Coeur until deal_finished
	curState := contractResp.MatchState
	for step := 0; step < 8 && curState.Status == "playing_deal"; step++ {
		if !curState.IsHumanTurn || len(curState.LegalPlays) == 0 {
			t.Fatalf("expected human turn with legal plays, got isHumanTurn=%v, legal=%d", curState.IsHumanTurn, len(curState.LegalPlays))
		}
		cardChoice := curState.LegalPlays[0]
		if err := conn.WriteJSON(wsTestInbound{
			Type:   "play_action",
			Action: "play",
			Card:   &cardChoice,
		}); err != nil {
			t.Fatalf("write play_action failed at step %d: %v", step, err)
		}

		var playResp wsTestOutbound
		if err := conn.ReadJSON(&playResp); err != nil {
			t.Fatalf("read play_action response failed at step %d: %v", step, err)
		}
		if playResp.Type != "action_result" || playResp.MatchState == nil {
			t.Fatalf("expected action_result at step %d, got %+v", step, playResp)
		}
		curState = playResp.MatchState
	}

	if curState.Status != "deal_finished" {
		t.Fatalf("expected deal_finished after 8 tricks, got %s", curState.Status)
	}

	// 4. Verify Roi de Coeur deal score invariant: sum == -40
	total := 0
	for _, s := range curState.CumulativeScores {
		total += s
	}
	if total != -40 {
		t.Fatalf("expected Roi de Coeur deal score sum -40, got %d (%v)", total, curState.CumulativeScores)
	}

	// 5. Advance to deal 2 over WebSocket
	if err := conn.WriteJSON(wsTestInbound{Type: "next_deal"}); err != nil {
		t.Fatalf("write next_deal failed: %v", err)
	}
	var nextResp wsTestOutbound
	if err := conn.ReadJSON(&nextResp); err != nil {
		t.Fatalf("read next_deal response failed: %v", err)
	}
	if nextResp.Type != "state" || nextResp.MatchState == nil || nextResp.MatchState.CurrentDeal != 2 {
		t.Fatalf("expected deal 2 state after next_deal, got %+v", nextResp)
	}
}

func TestWS_InvalidMessagesReturnErrorWithoutClosing(t *testing.T) {
	router := server.NewRouter(server.Dependencies{
		StatsRepo:   stats.NewMemoryRepository(),
		HistoryRepo: history.NewMemoryRepository(),
	})
	srv := httptest.NewServer(router)
	defer srv.Close()

	resp, err := http.Post(srv.URL+"/api/v1/matches", "application/json", strings.NewReader(`{"mode":"quick_6","player_position":0}`))
	if err != nil {
		t.Fatalf("POST /matches failed: %v", err)
	}
	defer resp.Body.Close()

	var created dto.MatchStateResponse
	if err := json.NewDecoder(resp.Body).Decode(&created); err != nil {
		t.Fatalf("decode created match failed: %v", err)
	}

	wsURL := "ws" + strings.TrimPrefix(srv.URL, "http") + "/api/v1/matches/" + created.MatchID + "/ws"
	conn, _, err := websocket.DefaultDialer.Dial(wsURL, nil)
	if err != nil {
		t.Fatalf("WebSocket dial failed: %v", err)
	}
	defer conn.Close()

	_ = conn.SetReadDeadline(time.Now().Add(5 * time.Second))

	var initMsg wsTestOutbound
	if err := conn.ReadJSON(&initMsg); err != nil {
		t.Fatalf("read initial state failed: %v", err)
	}

	// Unknown message type
	if err := conn.WriteJSON(wsTestInbound{Type: "unknown_cmd"}); err != nil {
		t.Fatalf("write unknown_cmd failed: %v", err)
	}
	var errMsg wsTestOutbound
	if err := conn.ReadJSON(&errMsg); err != nil {
		t.Fatalf("read error response failed: %v", err)
	}
	if errMsg.Type != "error" || errMsg.Error == "" {
		t.Fatalf("expected error message, got %+v", errMsg)
	}

	// Connection should still respond to get_state
	if err := conn.WriteJSON(wsTestInbound{Type: "get_state"}); err != nil {
		t.Fatalf("write get_state failed: %v", err)
	}
	var stateMsg wsTestOutbound
	if err := conn.ReadJSON(&stateMsg); err != nil {
		t.Fatalf("read get_state response failed: %v", err)
	}
	if stateMsg.Type != "state" || stateMsg.MatchState == nil {
		t.Fatalf("expected state message, got %+v", stateMsg)
	}
}
