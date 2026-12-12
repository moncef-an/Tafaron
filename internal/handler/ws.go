package handler

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/gorilla/websocket"
	"github.com/moncef-an/Tafaron/internal/dto"
	"github.com/moncef-an/Tafaron/internal/service"
)

const (
	wsWriteWait      = 10 * time.Second
	wsPongWait       = 60 * time.Second
	wsPingPeriod     = (wsPongWait * 9) / 10
	wsMaxMessageSize = 16 * 1024 // 16 KB
	wsSendBufferSize = 32
)

// WSHandler handles WebSocket connections for live rooms and match play.
type WSHandler struct {
	service     *service.MatchService
	roomService *service.RoomService
	roomHub     *RoomHub
	matchHub    *MatchHub
	upgrader    websocket.Upgrader
}

// NewWSHandler constructs a standalone WSHandler.
func NewWSHandler(svc *service.MatchService) *WSHandler {
	return NewWSHandlerWithHubs(svc, nil, NewRoomHub(), NewMatchHub())
}

// NewWSHandlerWithHubs constructs a WSHandler wired with shared RoomHub and MatchHub.
func NewWSHandlerWithHubs(
	svc *service.MatchService,
	roomSvc *service.RoomService,
	roomHub *RoomHub,
	matchHub *MatchHub,
) *WSHandler {
	return &WSHandler{
		service:     svc,
		roomService: roomSvc,
		roomHub:     roomHub,
		matchHub:    matchHub,
		upgrader: websocket.Upgrader{
			ReadBufferSize:  1024,
			WriteBufferSize: 1024,
			CheckOrigin:     checkWSOrigin,
		},
	}
}

type wsInboundMessage struct {
	Type     string       `json:"type"`
	PlayerID string       `json:"player_id,omitempty"`
	Contract string       `json:"contract,omitempty"`
	Action   string       `json:"action,omitempty"`
	Card     *dto.CardDTO `json:"card,omitempty"`
}

type wsOutboundMessage struct {
	Type       string                  `json:"type"`
	Action     string                  `json:"action,omitempty"`
	BotEvents  []dto.BotEventDTO       `json:"bot_events,omitempty"`
	MatchState *dto.MatchStateResponse `json:"match_state,omitempty"`
	Error      string                  `json:"error,omitempty"`
}

type wsClient struct {
	conn   *websocket.Conn
	send   chan []byte
	ctx    context.Context
	cancel context.CancelFunc
	mu     sync.RWMutex
	closed bool
}

func (c *wsClient) close() {
	c.mu.Lock()
	if c.closed {
		c.mu.Unlock()
		return
	}
	c.closed = true
	c.cancel()
	close(c.send)
	c.mu.Unlock()

	if c.conn != nil {
		_ = c.conn.Close()
	}
}

func (c *wsClient) enqueue(msg wsOutboundMessage) {
	payload, err := json.Marshal(msg)
	if err != nil {
		slog.Error("failed to marshal ws outbound message", "error", err)
		return
	}
	c.enqueueRaw(payload)
}

func (c *wsClient) enqueueRaw(payload []byte) {
	c.mu.RLock()
	if c.closed {
		c.mu.RUnlock()
		return
	}
	slow := false
	select {
	case <-c.ctx.Done():
	case c.send <- payload:
	default:
		slow = true
	}
	c.mu.RUnlock()

	if slow {
		// Drop slow client cleanly outside RLock to prevent blocking or deadlock.
		c.close()
	}
}

// ServeRoomWS upgrades an HTTP connection to a WebSocket for live waiting-room updates.
func (h *WSHandler) ServeRoomWS(w http.ResponseWriter, r *http.Request) {
	if h.roomService == nil {
		writeError(w, http.StatusServiceUnavailable, "room service unavailable")
		return
	}

	roomID := chi.URLParam(r, "room_id")
	if roomID == "" {
		writeError(w, http.StatusBadRequest, "room_id is required")
		return
	}

	initialRoom, err := h.roomService.GetRoom(r.Context(), roomID)
	if err != nil {
		if errors.Is(err, service.ErrRoomNotFound) {
			writeError(w, http.StatusNotFound, "room not found")
			return
		}
		writeError(w, http.StatusInternalServerError, "failed to query room state")
		return
	}

	conn, err := h.upgrader.Upgrade(w, r, nil)
	if err != nil {
		slog.Warn("room websocket upgrade failed", "room_id", roomID, "error", err)
		return
	}

	ctx, cancel := context.WithCancel(r.Context())
	client := &wsClient{
		conn:   conn,
		send:   make(chan []byte, wsSendBufferSize),
		ctx:    ctx,
		cancel: cancel,
	}

	if h.roomHub != nil {
		h.roomHub.Register(roomID, client)
		defer h.roomHub.Unregister(roomID, client)
	}

	var wg sync.WaitGroup
	wg.Add(2)
	go func() {
		defer wg.Done()
		h.writePump(client)
	}()
	go func() {
		defer wg.Done()
		h.readRoomPump(client)
	}()

	initEvent := dto.RoomWSEvent{
		Type:    "room_state",
		Room:    initialRoom,
		MatchID: initialRoom.MatchID,
	}
	if payload, mErr := json.Marshal(initEvent); mErr == nil {
		client.enqueueRaw(payload)
	}

	wg.Wait()
}

func (h *WSHandler) readRoomPump(client *wsClient) {
	defer client.close()

	client.conn.SetReadLimit(wsMaxMessageSize)
	_ = client.conn.SetReadDeadline(time.Now().Add(wsPongWait))
	client.conn.SetPongHandler(func(string) error {
		return client.conn.SetReadDeadline(time.Now().Add(wsPongWait))
	})

	for {
		if _, _, err := client.conn.ReadMessage(); err != nil {
			return
		}
	}
}

// ServeMatchWS upgrades an HTTP connection to a WebSocket for the specified match.
func (h *WSHandler) ServeMatchWS(w http.ResponseWriter, r *http.Request) {
	matchID := chi.URLParam(r, "match_id")
	if matchID == "" {
		writeError(w, http.StatusBadRequest, "match_id is required")
		return
	}
	playerID := strings.TrimSpace(r.URL.Query().Get("player_id"))

	initialState, err := h.service.GetMatchStateForPlayer(r.Context(), matchID, playerID)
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

	conn, err := h.upgrader.Upgrade(w, r, nil)
	if err != nil {
		slog.Warn("websocket upgrade failed", "match_id", matchID, "error", err)
		return
	}

	ctx, cancel := context.WithCancel(r.Context())
	client := &wsClient{
		conn:   conn,
		send:   make(chan []byte, wsSendBufferSize),
		ctx:    ctx,
		cancel: cancel,
	}

	if h.matchHub != nil {
		h.matchHub.Register(matchID, playerID, client)
		defer h.matchHub.Unregister(matchID, client)
	}

	var wg sync.WaitGroup
	wg.Add(2)
	go func() {
		defer wg.Done()
		h.writePump(client)
	}()
	go func() {
		defer wg.Done()
		h.readPump(client, matchID, playerID)
	}()

	client.enqueue(wsOutboundMessage{
		Type:       "state",
		MatchState: initialState,
	})

	wg.Wait()
}

func (h *WSHandler) readPump(client *wsClient, matchID, playerID string) {
	defer client.close()

	client.conn.SetReadLimit(wsMaxMessageSize)
	_ = client.conn.SetReadDeadline(time.Now().Add(wsPongWait))
	client.conn.SetPongHandler(func(string) error {
		return client.conn.SetReadDeadline(time.Now().Add(wsPongWait))
	})

	for {
		_, raw, err := client.conn.ReadMessage()
		if err != nil {
			return
		}

		var msg wsInboundMessage
		if err := json.Unmarshal(raw, &msg); err != nil {
			client.enqueue(wsOutboundMessage{
				Type:  "error",
				Error: "invalid JSON payload",
			})
			continue
		}

		h.dispatchMessage(client, matchID, playerID, msg)
	}
}

func (h *WSHandler) dispatchMessage(client *wsClient, matchID, connPlayerID string, msg wsInboundMessage) {
	effectivePlayerID := connPlayerID
	if effectivePlayerID == "" {
		effectivePlayerID = strings.TrimSpace(msg.PlayerID)
	}

	switch strings.ToLower(strings.TrimSpace(msg.Type)) {
	case "get_state":
		state, err := h.service.GetMatchStateForPlayer(client.ctx, matchID, effectivePlayerID)
		if err != nil {
			client.enqueue(wsOutboundMessage{Type: "error", Error: err.Error()})
			return
		}
		client.enqueue(wsOutboundMessage{Type: "state", MatchState: state})

	case "select_contract":
		resp, err := h.service.SelectContractForPlayer(client.ctx, matchID, effectivePlayerID, dto.SelectContractRequest{
			Contract: msg.Contract,
			PlayerID: effectivePlayerID,
		})
		if err != nil {
			client.enqueue(wsOutboundMessage{Type: "error", Error: err.Error()})
			return
		}
		if h.matchHub != nil {
			h.matchHub.BroadcastMatch(client.ctx, h.service, matchID, resp.Action, resp.BotEvents, client)
		} else {
			client.enqueue(wsOutboundMessage{
				Type:       "action_result",
				Action:     resp.Action,
				BotEvents:  resp.BotEvents,
				MatchState: &resp.MatchState,
			})
		}

	case "play_action":
		resp, err := h.service.PlayActionForPlayer(client.ctx, matchID, effectivePlayerID, dto.PlayActionRequest{
			Action:   msg.Action,
			Card:     msg.Card,
			PlayerID: effectivePlayerID,
		})
		if err != nil {
			client.enqueue(wsOutboundMessage{Type: "error", Error: err.Error()})
			return
		}
		if h.matchHub != nil {
			h.matchHub.BroadcastMatch(client.ctx, h.service, matchID, resp.Action, resp.BotEvents, client)
		} else {
			client.enqueue(wsOutboundMessage{
				Type:       "action_result",
				Action:     resp.Action,
				BotEvents:  resp.BotEvents,
				MatchState: &resp.MatchState,
			})
		}

	case "next_deal":
		state, err := h.service.NextDealForPlayer(client.ctx, matchID, effectivePlayerID)
		if err != nil {
			client.enqueue(wsOutboundMessage{Type: "error", Error: err.Error()})
			return
		}
		if h.matchHub != nil {
			h.matchHub.BroadcastMatch(client.ctx, h.service, matchID, "next_deal", nil, nil)
		} else {
			client.enqueue(wsOutboundMessage{Type: "state", MatchState: state})
		}

	default:
		client.enqueue(wsOutboundMessage{
			Type:  "error",
			Error: "unknown message type",
		})
	}
}

// writePump is the single writer goroutine for a WebSocket connection.
func (h *WSHandler) writePump(client *wsClient) {
	ticker := time.NewTicker(wsPingPeriod)
	defer func() {
		ticker.Stop()
		client.close()
	}()

	for {
		select {
		case <-client.ctx.Done():
			return
		case payload, ok := <-client.send:
			_ = client.conn.SetWriteDeadline(time.Now().Add(wsWriteWait))
			if !ok {
				_ = client.conn.WriteMessage(websocket.CloseMessage, []byte{})
				return
			}
			if err := client.conn.WriteMessage(websocket.TextMessage, payload); err != nil {
				return
			}
		case <-ticker.C:
			_ = client.conn.SetWriteDeadline(time.Now().Add(wsWriteWait))
			if err := client.conn.WriteMessage(websocket.PingMessage, nil); err != nil {
				return
			}
		}
	}
}

func checkWSOrigin(r *http.Request) bool {
	origin := r.Header.Get("Origin")
	if origin == "" {
		return true
	}
	u, err := url.Parse(origin)
	if err != nil {
		return false
	}
	if strings.EqualFold(u.Host, r.Host) {
		return true
	}
	host := u.Hostname()
	return host == "localhost" || host == "127.0.0.1" || host == "::1"
}
