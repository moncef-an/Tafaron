package server_test

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/moncef-an/Tafaron/internal/dto"
	"github.com/moncef-an/Tafaron/internal/history"
	"github.com/moncef-an/Tafaron/internal/server"
	"github.com/moncef-an/Tafaron/internal/stats"
)

func setupTestServer() http.Handler {
	statsRepo := stats.NewMemoryRepository()
	historyRepo := history.NewMemoryRepository()

	return server.NewRouter(server.Dependencies{
		StatsRepo:   statsRepo,
		HistoryRepo: historyRepo,
	})
}

func TestRouter_HealthEndpoint(t *testing.T) {
	router := setupTestServer()

	req := httptest.NewRequest(http.MethodGet, "/api/v1/health", nil)
	rec := httptest.NewRecorder()

	router.ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("expected status 200, got %d", rec.Code)
	}

	var resp map[string]string
	if err := json.Unmarshal(rec.Body.Bytes(), &resp); err != nil {
		t.Fatalf("failed to parse json response: %v", err)
	}

	if resp["status"] != "ok" {
		t.Errorf("expected status ok, got %v", resp["status"])
	}
}

func TestRouter_RulesEndpoint(t *testing.T) {
	router := setupTestServer()

	req := httptest.NewRequest(http.MethodGet, "/api/v1/rules", nil)
	rec := httptest.NewRecorder()

	router.ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("expected status 200, got %d", rec.Code)
	}

	var rules dto.RulesResponse
	if err := json.Unmarshal(rec.Body.Bytes(), &rules); err != nil {
		t.Fatalf("failed to decode rules response: %v", err)
	}

	if rules.DeckSize != 32 || rules.PlayersCount != 4 {
		t.Errorf("expected 32-card deck and 4 players, got deck=%d, players=%d", rules.DeckSize, rules.PlayersCount)
	}
	if len(rules.Contracts) != 6 {
		t.Errorf("expected 6 contracts, got %d", len(rules.Contracts))
	}
	if len(rules.ZeroSumInvariants) == 0 {
		t.Error("expected zero-sum invariants to be detailed")
	}
}

func TestRouter_MatchLifecycle(t *testing.T) {
	router := setupTestServer()

	// 1. Create Quick 6 Match with Baby bot
	createPayload := dto.CreateMatchRequest{
		Mode:          "quick_6",
		Category:      "offline_baby",
		PlayerName:    "Alice",
		PlayerPosition: 0, // North
		BotDifficulty: "baby",
	}
	body, _ := json.Marshal(createPayload)

	req := httptest.NewRequest(http.MethodPost, "/api/v1/matches", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	rec := httptest.NewRecorder()

	router.ServeHTTP(rec, req)

	if rec.Code != http.StatusCreated {
		t.Fatalf("create match failed, status %d: %s", rec.Code, rec.Body.String())
	}

	var state dto.MatchStateResponse
	if err := json.Unmarshal(rec.Body.Bytes(), &state); err != nil {
		t.Fatalf("failed to decode match state: %v", err)
	}

	if state.MatchID == "" {
		t.Fatal("expected non-empty match ID")
	}
	if state.TotalDeals != 6 {
		t.Errorf("expected 6 deals in quick mode, got %d", state.TotalDeals)
	}
	if len(state.HumanHand) != 8 {
		t.Errorf("expected 8 cards in hand, got %d", len(state.HumanHand))
	}

	matchID := state.MatchID

	// 2. Fetch match state via GET
	getReq := httptest.NewRequest(http.MethodGet, "/api/v1/matches/"+matchID, nil)
	getRec := httptest.NewRecorder()
	router.ServeHTTP(getRec, getReq)

	if getRec.Code != http.StatusOK {
		t.Fatalf("get match failed: %d", getRec.Code)
	}

	// 3. If North (Alice) is announcer and waiting contract, select contract
	if state.Status == "waiting_contract" && state.Announcer == 0 {
		contractPayload := dto.SelectContractRequest{Contract: "les_plis"}
		cBody, _ := json.Marshal(contractPayload)
		cReq := httptest.NewRequest(http.MethodPost, "/api/v1/matches/"+matchID+"/contract", bytes.NewReader(cBody))
		cReq.Header.Set("Content-Type", "application/json")
		cRec := httptest.NewRecorder()
		router.ServeHTTP(cRec, cReq)

		if cRec.Code != http.StatusOK {
			t.Fatalf("select contract failed: %d: %s", cRec.Code, cRec.Body.String())
		}

		var playResp dto.PlayActionResponse
		if err := json.Unmarshal(cRec.Body.Bytes(), &playResp); err != nil {
			t.Fatalf("failed to decode play response: %v", err)
		}
		state = playResp.MatchState
	}

	// 4. If it's Alice's turn to play, play the first legal card
	if state.IsHumanTurn && len(state.LegalPlays) > 0 {
		cardToPlay := state.LegalPlays[0]
		playPayload := dto.PlayActionRequest{
			Action: "play",
			Card:   &cardToPlay,
		}
		pBody, _ := json.Marshal(playPayload)
		pReq := httptest.NewRequest(http.MethodPost, "/api/v1/matches/"+matchID+"/play", bytes.NewReader(pBody))
		pReq.Header.Set("Content-Type", "application/json")
		pRec := httptest.NewRecorder()
		router.ServeHTTP(pRec, pReq)

		if pRec.Code != http.StatusOK {
			t.Fatalf("play action failed: %d: %s", pRec.Code, pRec.Body.String())
		}

		var playResp dto.PlayActionResponse
		if err := json.Unmarshal(pRec.Body.Bytes(), &playResp); err != nil {
			t.Fatalf("failed to decode play response: %v", err)
		}

		if !playResp.Success {
			t.Errorf("expected play to succeed")
		}
	}
}

func TestRouter_StatsAndHistoryEndpoints(t *testing.T) {
	router := setupTestServer()

	// Query stats for player with no records
	req := httptest.NewRequest(http.MethodGet, "/api/v1/stats/human-1", nil)
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 OK for stats query, got %d", rec.Code)
	}

	// Query history for player with no records
	histReq := httptest.NewRequest(http.MethodGet, "/api/v1/history/players/human-1", nil)
	histRec := httptest.NewRecorder()
	router.ServeHTTP(histRec, histReq)

	if histRec.Code != http.StatusOK {
		t.Fatalf("expected 200 OK for history query, got %d", histRec.Code)
	}
}
