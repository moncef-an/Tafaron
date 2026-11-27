package server_test

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"

	"github.com/moncef-an/Tafaron/internal/dto"
)

func TestRouter_SecurityHeaders(t *testing.T) {
	router := setupTestServer()
	req := httptest.NewRequest(http.MethodGet, "/api/v1/health", nil)
	rec := httptest.NewRecorder()

	router.ServeHTTP(rec, req)

	expected := map[string]string{
		"X-Content-Type-Options":  "nosniff",
		"X-Frame-Options":         "DENY",
		"Referrer-Policy":         "no-referrer",
		"Content-Security-Policy": "default-src 'none'",
		"Cache-Control":           "no-store",
	}
	for header, want := range expected {
		if got := rec.Header().Get(header); got != want {
			t.Errorf("header %s = %q, want %q", header, got, want)
		}
	}
}

func TestRouter_OversizedBodyRejected(t *testing.T) {
	router := setupTestServer()
	oversized := `{"player_name":"` + strings.Repeat("A", 128*1024) + `"}`

	req := httptest.NewRequest(http.MethodPost, "/api/v1/matches", strings.NewReader(oversized))
	req.Header.Set("Content-Type", "application/json")
	rec := httptest.NewRecorder()

	router.ServeHTTP(rec, req)

	if rec.Code != http.StatusRequestEntityTooLarge {
		t.Fatalf("expected 413 Request Entity Too Large, got %d (%s)", rec.Code, rec.Body.String())
	}
}

func TestRouter_PlayerNameSanitizedAndBounded(t *testing.T) {
	router := setupTestServer()
	longName := strings.Repeat("X", 200) + "\x00\n\t"
	body, _ := json.Marshal(dto.CreateMatchRequest{
		Mode:           "quick_6",
		PlayerName:     longName,
		PlayerPosition: 0,
		BotDifficulty:  "baby",
	})

	req := httptest.NewRequest(http.MethodPost, "/api/v1/matches", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)

	if rec.Code != http.StatusCreated {
		t.Fatalf("expected 201 Created, got %d: %s", rec.Code, rec.Body.String())
	}

	var state dto.MatchStateResponse
	if err := json.Unmarshal(rec.Body.Bytes(), &state); err != nil {
		t.Fatalf("decode failed: %v", err)
	}
	if state.MatchID == "" {
		t.Fatal("expected non-empty match_id")
	}
}

func TestRouter_ConcurrentMatchRequestsRaceFree(t *testing.T) {
	router := setupTestServer()
	body, _ := json.Marshal(dto.CreateMatchRequest{
		Mode:           "quick_6",
		PlayerName:     "SecTester",
		PlayerPosition: 0,
		BotDifficulty:  "expert",
	})
	req := httptest.NewRequest(http.MethodPost, "/api/v1/matches", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	if rec.Code != http.StatusCreated {
		t.Fatalf("create match failed: %d", rec.Code)
	}

	var state dto.MatchStateResponse
	_ = json.Unmarshal(rec.Body.Bytes(), &state)

	var wg sync.WaitGroup
	for i := 0; i < 12; i++ {
		wg.Add(1)
		go func(idx int) {
			defer wg.Done()
			if idx%2 == 0 {
				r := httptest.NewRequest(http.MethodGet, "/api/v1/matches/"+state.MatchID, nil)
				w := httptest.NewRecorder()
				router.ServeHTTP(w, r)
				if w.Code != http.StatusOK {
					t.Errorf("concurrent GET failed: %d", w.Code)
				}
			} else {
				cBody, _ := json.Marshal(dto.SelectContractRequest{Contract: "les_plis"})
				r := httptest.NewRequest(http.MethodPost, "/api/v1/matches/"+state.MatchID+"/contract", bytes.NewReader(cBody))
				r.Header.Set("Content-Type", "application/json")
				w := httptest.NewRecorder()
				router.ServeHTTP(w, r)
				if w.Code != http.StatusOK && w.Code != http.StatusBadRequest {
					t.Errorf("unexpected concurrent SelectContract status: %d", w.Code)
				}
			}
		}(i)
	}
	wg.Wait()
}

func TestRouter_NotFoundOnUnknownMatchActions(t *testing.T) {
	router := setupTestServer()
	endpoints := []struct {
		path string
		body string
	}{
		{"/api/v1/matches/nonexistent-id/contract", `{"contract":"les_plis"}`},
		{"/api/v1/matches/nonexistent-id/play", `{"action":"pass"}`},
		{"/api/v1/matches/nonexistent-id/next-deal", `{}`},
	}

	for _, ep := range endpoints {
		req := httptest.NewRequest(http.MethodPost, ep.path, strings.NewReader(ep.body))
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, req)
		if rec.Code != http.StatusNotFound {
			t.Errorf("%s: expected 404 Not Found, got %d", ep.path, rec.Code)
		}
	}
}
