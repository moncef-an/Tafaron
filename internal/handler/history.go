package handler

import (
	"errors"
	"net/http"
	"strconv"

	"github.com/go-chi/chi/v5"
	"github.com/moncef-an/Tafaron/internal/history"
	"github.com/moncef-an/Tafaron/internal/service"
)

// HistoryHandler handles match history queries.
type HistoryHandler struct {
	service *service.HistoryService
}

// NewHistoryHandler constructs a HistoryHandler.
func NewHistoryHandler(svc *service.HistoryService) *HistoryHandler {
	return &HistoryHandler{service: svc}
}

// GetMatch returns the full historical record of a match.
func (h *HistoryHandler) GetMatch(w http.ResponseWriter, r *http.Request) {
	matchID := chi.URLParam(r, "match_id")
	if matchID == "" {
		writeError(w, http.StatusBadRequest, "match_id is required")
		return
	}

	detail, err := h.service.GetMatch(r.Context(), matchID)
	if err != nil {
		if errors.Is(err, history.ErrMatchNotFound) {
			writeError(w, http.StatusNotFound, "match record not found")
			return
		}
		writeError(w, http.StatusInternalServerError, "failed to query match record")
		return
	}

	writeJSON(w, http.StatusOK, detail)
}

// ListPlayerMatches returns a paginated list of recent matches for a player.
func (h *HistoryHandler) ListPlayerMatches(w http.ResponseWriter, r *http.Request) {
	playerID := chi.URLParam(r, "player_id")
	if playerID == "" {
		writeError(w, http.StatusBadRequest, "player_id is required")
		return
	}

	const maxHistoryLimit = 100
	limit := 20
	offset := 0
	if l := r.URL.Query().Get("limit"); l != "" {
		if parsed, err := strconv.Atoi(l); err == nil && parsed > 0 {
			if parsed > maxHistoryLimit {
				parsed = maxHistoryLimit
			}
			limit = parsed
		}
	}
	if o := r.URL.Query().Get("offset"); o != "" {
		if parsed, err := strconv.Atoi(o); err == nil && parsed >= 0 {
			offset = parsed
		}
	}

	matches, err := h.service.ListMatchesByPlayer(r.Context(), playerID, limit, offset)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "failed to list player matches")
		return
	}

	writeJSON(w, http.StatusOK, matches)
}
