package handler

import (
	"errors"
	"net/http"

	"github.com/go-chi/chi/v5"
	"github.com/moncef-an/Tafaron/internal/service"
	"github.com/moncef-an/Tafaron/internal/stats"
)

// StatsHandler handles player performance metrics queries.
type StatsHandler struct {
	service *service.StatsService
}

// NewStatsHandler constructs a StatsHandler.
func NewStatsHandler(svc *service.StatsService) *StatsHandler {
	return &StatsHandler{service: svc}
}

// GetPlayerStats returns stats for a player, optionally filtered by category.
func (h *StatsHandler) GetPlayerStats(w http.ResponseWriter, r *http.Request) {
	playerID := chi.URLParam(r, "player_id")
	if playerID == "" {
		writeError(w, http.StatusBadRequest, "player_id is required")
		return
	}

	categoryParam := r.URL.Query().Get("category")
	if categoryParam != "" {
		cat := stats.GameCategory(categoryParam)
		if !cat.IsValid() {
			writeError(w, http.StatusBadRequest, "invalid category parameter")
			return
		}

		st, err := h.service.GetPlayerStats(r.Context(), playerID, cat)
		if err != nil {
			if errors.Is(err, stats.ErrStatsNotFound) {
				writeError(w, http.StatusNotFound, "player statistics not found for this category")
				return
			}
			writeError(w, http.StatusInternalServerError, "failed to query statistics")
			return
		}
		writeJSON(w, http.StatusOK, st)
		return
	}

	allStats, err := h.service.GetAllPlayerStats(r.Context(), playerID)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "failed to query all statistics")
		return
	}
	writeJSON(w, http.StatusOK, allStats)
}
