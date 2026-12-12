package handler

import (
	"encoding/json"
	"errors"
	"io"
	"net/http"

	"github.com/go-chi/chi/v5"
	"github.com/moncef-an/Tafaron/internal/dto"
	"github.com/moncef-an/Tafaron/internal/service"
)

// MatchHandler handles HTTP requests for starting and interacting with matches.
type MatchHandler struct {
	service  *service.MatchService
	matchHub *MatchHub
}

// NewMatchHandler constructs a MatchHandler.
func NewMatchHandler(svc *service.MatchService) *MatchHandler {
	return &MatchHandler{service: svc}
}

// SetMatchHub attaches a MatchHub so REST match mutations also push updates to WebSocket clients.
func (h *MatchHandler) SetMatchHub(hub *MatchHub) {
	h.matchHub = hub
}

// CreateMatch initializes a new match.
func (h *MatchHandler) CreateMatch(w http.ResponseWriter, r *http.Request) {
	var req dto.CreateMatchRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil && !errors.Is(err, io.EOF) {
		var maxBytesErr *http.MaxBytesError
		if errors.As(err, &maxBytesErr) {
			writeError(w, http.StatusRequestEntityTooLarge, "request body too large")
			return
		}
		writeError(w, http.StatusBadRequest, "invalid request payload")
		return
	}

	state, err := h.service.CreateMatch(r.Context(), req)
	if err != nil {
		if errors.Is(err, service.ErrTooManyActiveGames) {
			writeError(w, http.StatusServiceUnavailable, "server is at active match capacity")
			return
		}
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}

	writeJSON(w, http.StatusCreated, state)
}

// GetMatchState returns the visible state of the match.
func (h *MatchHandler) GetMatchState(w http.ResponseWriter, r *http.Request) {
	matchID := chi.URLParam(r, "match_id")
	if matchID == "" {
		writeError(w, http.StatusBadRequest, "match_id is required")
		return
	}
	playerID := r.URL.Query().Get("player_id")

	state, err := h.service.GetMatchStateForPlayer(r.Context(), matchID, playerID)
	if err != nil {
		if errors.Is(err, service.ErrMatchNotFound) {
			writeError(w, http.StatusNotFound, "match not found")
			return
		}
		if errors.Is(err, service.ErrPlayerNotInMatch) {
			writeError(w, http.StatusForbidden, "player is not seated in this match")
			return
		}
		writeError(w, http.StatusInternalServerError, "failed to query match state")
		return
	}

	writeJSON(w, http.StatusOK, state)
}

// SelectContract selects a contract when it is the human announcer's turn.
func (h *MatchHandler) SelectContract(w http.ResponseWriter, r *http.Request) {
	matchID := chi.URLParam(r, "match_id")
	if matchID == "" {
		writeError(w, http.StatusBadRequest, "match_id is required")
		return
	}

	var req dto.SelectContractRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		var maxBytesErr *http.MaxBytesError
		if errors.As(err, &maxBytesErr) {
			writeError(w, http.StatusRequestEntityTooLarge, "request body too large")
			return
		}
		writeError(w, http.StatusBadRequest, "invalid request payload")
		return
	}

	playerID := req.PlayerID
	if playerID == "" {
		playerID = r.URL.Query().Get("player_id")
	}

	resp, err := h.service.SelectContractForPlayer(r.Context(), matchID, playerID, req)
	if err != nil {
		if errors.Is(err, service.ErrMatchNotFound) {
			writeError(w, http.StatusNotFound, "match not found")
			return
		}
		if errors.Is(err, service.ErrPlayerNotInMatch) {
			writeError(w, http.StatusForbidden, "player is not seated in this match")
			return
		}
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}

	if h.matchHub != nil {
		h.matchHub.BroadcastMatch(r.Context(), h.service, matchID, resp.Action, resp.BotEvents, nil)
	}
	writeJSON(w, http.StatusOK, resp)
}

// PlayAction plays a card or passes in Réussite.
func (h *MatchHandler) PlayAction(w http.ResponseWriter, r *http.Request) {
	matchID := chi.URLParam(r, "match_id")
	if matchID == "" {
		writeError(w, http.StatusBadRequest, "match_id is required")
		return
	}

	var req dto.PlayActionRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		var maxBytesErr *http.MaxBytesError
		if errors.As(err, &maxBytesErr) {
			writeError(w, http.StatusRequestEntityTooLarge, "request body too large")
			return
		}
		writeError(w, http.StatusBadRequest, "invalid request payload")
		return
	}

	playerID := req.PlayerID
	if playerID == "" {
		playerID = r.URL.Query().Get("player_id")
	}

	resp, err := h.service.PlayActionForPlayer(r.Context(), matchID, playerID, req)
	if err != nil {
		if errors.Is(err, service.ErrMatchNotFound) {
			writeError(w, http.StatusNotFound, "match not found")
			return
		}
		if errors.Is(err, service.ErrPlayerNotInMatch) {
			writeError(w, http.StatusForbidden, "player is not seated in this match")
			return
		}
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}

	if h.matchHub != nil {
		h.matchHub.BroadcastMatch(r.Context(), h.service, matchID, resp.Action, resp.BotEvents, nil)
	}
	writeJSON(w, http.StatusOK, resp)
}

// NextDeal advances to the next deal of the match.
func (h *MatchHandler) NextDeal(w http.ResponseWriter, r *http.Request) {
	matchID := chi.URLParam(r, "match_id")
	if matchID == "" {
		writeError(w, http.StatusBadRequest, "match_id is required")
		return
	}
	playerID := r.URL.Query().Get("player_id")

	state, err := h.service.NextDealForPlayer(r.Context(), matchID, playerID)
	if err != nil {
		if errors.Is(err, service.ErrMatchNotFound) {
			writeError(w, http.StatusNotFound, "match not found")
			return
		}
		if errors.Is(err, service.ErrPlayerNotInMatch) {
			writeError(w, http.StatusForbidden, "player is not seated in this match")
			return
		}
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}

	if h.matchHub != nil {
		h.matchHub.BroadcastMatch(r.Context(), h.service, matchID, "next_deal", nil, nil)
	}
	writeJSON(w, http.StatusOK, state)
}
