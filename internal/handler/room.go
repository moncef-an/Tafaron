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

// RoomHandler handles HTTP requests for online multiplayer rooms and matchmaking.
type RoomHandler struct {
	service *service.RoomService
}

// NewRoomHandler constructs a RoomHandler.
func NewRoomHandler(svc *service.RoomService) *RoomHandler {
	return &RoomHandler{service: svc}
}

// CreateRoom creates a new public or private online room.
func (h *RoomHandler) CreateRoom(w http.ResponseWriter, r *http.Request) {
	var req dto.CreateRoomRequest
	if !decodeRoomJSON(w, r, &req, false) {
		return
	}

	room, err := h.service.CreateRoom(r.Context(), req)
	if err != nil {
		writeRoomError(w, err)
		return
	}

	writeJSON(w, http.StatusCreated, room)
}

// MatchmakePublic joins an open public room or creates a new one.
func (h *RoomHandler) MatchmakePublic(w http.ResponseWriter, r *http.Request) {
	var req dto.MatchmakeRequest
	if !decodeRoomJSON(w, r, &req, true) {
		return
	}

	room, err := h.service.MatchmakePublic(r.Context(), req)
	if err != nil {
		writeRoomError(w, err)
		return
	}

	writeJSON(w, http.StatusOK, room)
}

// ListPublicRooms lists open public rooms waiting for players.
func (h *RoomHandler) ListPublicRooms(w http.ResponseWriter, r *http.Request) {
	resp, err := h.service.ListPublicRooms(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "failed to list public rooms")
		return
	}

	writeJSON(w, http.StatusOK, resp)
}

// JoinRoom joins an existing waiting room by its 6-character code.
func (h *RoomHandler) JoinRoom(w http.ResponseWriter, r *http.Request) {
	var req dto.JoinRoomRequest
	if !decodeRoomJSON(w, r, &req, false) {
		return
	}

	room, err := h.service.JoinRoomByCode(r.Context(), req)
	if err != nil {
		writeRoomError(w, err)
		return
	}

	writeJSON(w, http.StatusOK, room)
}

// GetRoom returns the current state of a room.
func (h *RoomHandler) GetRoom(w http.ResponseWriter, r *http.Request) {
	roomID := chi.URLParam(r, "room_id")
	if roomID == "" {
		writeError(w, http.StatusBadRequest, "room_id is required")
		return
	}

	room, err := h.service.GetRoom(r.Context(), roomID)
	if err != nil {
		writeRoomError(w, err)
		return
	}

	writeJSON(w, http.StatusOK, room)
}

// StartRoom starts a waiting room once it has exactly 4 players.
func (h *RoomHandler) StartRoom(w http.ResponseWriter, r *http.Request) {
	roomID := chi.URLParam(r, "room_id")
	if roomID == "" {
		writeError(w, http.StatusBadRequest, "room_id is required")
		return
	}

	var req dto.RoomActionRequest
	if !decodeRoomJSON(w, r, &req, true) {
		return
	}

	room, err := h.service.StartRoom(r.Context(), roomID, req)
	if err != nil {
		writeRoomError(w, err)
		return
	}

	writeJSON(w, http.StatusOK, room)
}

// LeaveRoom removes a player from a waiting room.
func (h *RoomHandler) LeaveRoom(w http.ResponseWriter, r *http.Request) {
	roomID := chi.URLParam(r, "room_id")
	if roomID == "" {
		writeError(w, http.StatusBadRequest, "room_id is required")
		return
	}

	var req dto.RoomActionRequest
	if !decodeRoomJSON(w, r, &req, false) {
		return
	}

	room, err := h.service.LeaveRoom(r.Context(), roomID, req)
	if err != nil {
		writeRoomError(w, err)
		return
	}

	writeJSON(w, http.StatusOK, room)
}

func decodeRoomJSON(w http.ResponseWriter, r *http.Request, dst any, allowEmpty bool) bool {
	err := json.NewDecoder(r.Body).Decode(dst)
	if err == nil {
		return true
	}
	if allowEmpty && errors.Is(err, io.EOF) {
		return true
	}
	var maxBytesErr *http.MaxBytesError
	if errors.As(err, &maxBytesErr) {
		writeError(w, http.StatusRequestEntityTooLarge, "request body too large")
		return false
	}
	writeError(w, http.StatusBadRequest, "invalid request payload")
	return false
}

func writeRoomError(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, service.ErrRoomNotFound):
		writeError(w, http.StatusNotFound, err.Error())
	case errors.Is(err, service.ErrNotRoomHost):
		writeError(w, http.StatusForbidden, err.Error())
	case errors.Is(err, service.ErrRoomFull),
		errors.Is(err, service.ErrRoomAlreadyStarted):
		writeError(w, http.StatusConflict, err.Error())
	case errors.Is(err, service.ErrNotEnoughPlayers),
		errors.Is(err, service.ErrInvalidVisibility),
		errors.Is(err, service.ErrInvalidRoomMode),
		errors.Is(err, service.ErrPlayerNotInRoom):
		writeError(w, http.StatusBadRequest, err.Error())
	default:
		writeError(w, http.StatusBadRequest, err.Error())
	}
}
