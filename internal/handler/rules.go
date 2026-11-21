package handler

import (
	"net/http"

	"github.com/moncef-an/Tafaron/internal/service"
)

// RulesHandler handles game rules and invariants documentation requests.
type RulesHandler struct {
	service *service.RulesService
}

// NewRulesHandler constructs a RulesHandler.
func NewRulesHandler(svc *service.RulesService) *RulesHandler {
	return &RulesHandler{service: svc}
}

// GetRules delivers the full Tafaron rules specification to Flutter clients.
func (h *RulesHandler) GetRules(w http.ResponseWriter, r *http.Request) {
	rules := h.service.GetRules()
	writeJSON(w, http.StatusOK, rules)
}
