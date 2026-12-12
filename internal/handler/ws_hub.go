package handler

import (
	"context"
	"encoding/json"
	"log/slog"
	"sync"

	"github.com/moncef-an/Tafaron/internal/dto"
	"github.com/moncef-an/Tafaron/internal/service"
)

// RoomHub manages WebSocket subscribers per waiting room and fans out room events.
type RoomHub struct {
	mu    sync.RWMutex
	rooms map[string]map[*wsClient]struct{}
}

// NewRoomHub constructs a RoomHub.
func NewRoomHub() *RoomHub {
	return &RoomHub{
		rooms: make(map[string]map[*wsClient]struct{}),
	}
}

// Register adds a WebSocket client to roomID's broadcast set.
func (h *RoomHub) Register(roomID string, client *wsClient) {
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.rooms[roomID] == nil {
		h.rooms[roomID] = make(map[*wsClient]struct{})
	}
	h.rooms[roomID][client] = struct{}{}
}

// Unregister removes a WebSocket client from roomID's broadcast set.
func (h *RoomHub) Unregister(roomID string, client *wsClient) {
	h.mu.Lock()
	defer h.mu.Unlock()
	clients := h.rooms[roomID]
	if clients == nil {
		return
	}
	delete(clients, client)
	if len(clients) == 0 {
		delete(h.rooms, roomID)
	}
}

// NotifyRoom implements service.RoomEventNotifier by fanning out a serialized room event
// to every subscribed client without holding the hub lock during enqueue.
func (h *RoomHub) NotifyRoom(roomID string, event dto.RoomWSEvent) {
	h.mu.RLock()
	clientsMap := h.rooms[roomID]
	if len(clientsMap) == 0 {
		h.mu.RUnlock()
		return
	}
	clients := make([]*wsClient, 0, len(clientsMap))
	for c := range clientsMap {
		clients = append(clients, c)
	}
	h.mu.RUnlock()

	payload, err := json.Marshal(event)
	if err != nil {
		slog.Error("failed to marshal room ws event", "room_id", roomID, "error", err)
		return
	}
	for _, c := range clients {
		c.enqueueRaw(payload)
	}
}

type matchSubscriber struct {
	client   *wsClient
	playerID string
}

// MatchHub manages WebSocket connections per active match and broadcasts
// seat-scoped MatchStateResponse snapshots to every connected player.
type MatchHub struct {
	mu      sync.RWMutex
	matches map[string]map[*wsClient]string // matchID -> (client -> playerID)
}

// NewMatchHub constructs a MatchHub.
func NewMatchHub() *MatchHub {
	return &MatchHub{
		matches: make(map[string]map[*wsClient]string),
	}
}

// Register subscribes client (acting as playerID) to matchID broadcasts.
func (h *MatchHub) Register(matchID, playerID string, client *wsClient) {
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.matches[matchID] == nil {
		h.matches[matchID] = make(map[*wsClient]string)
	}
	h.matches[matchID][client] = playerID
}

// Unregister removes client from matchID broadcasts.
func (h *MatchHub) Unregister(matchID string, client *wsClient) {
	h.mu.Lock()
	defer h.mu.Unlock()
	clients := h.matches[matchID]
	if clients == nil {
		return
	}
	delete(clients, client)
	if len(clients) == 0 {
		delete(h.matches, matchID)
	}
}

// BroadcastMatch pushes an updated seat-scoped MatchStateResponse to every connected player
// in matchID. If sender != nil, sender receives "action_result" while peers receive "state".
func (h *MatchHub) BroadcastMatch(
	ctx context.Context,
	svc *service.MatchService,
	matchID string,
	action string,
	botEvents []dto.BotEventDTO,
	sender *wsClient,
) {
	if h == nil || svc == nil {
		return
	}

	h.mu.RLock()
	clientsMap := h.matches[matchID]
	if len(clientsMap) == 0 {
		h.mu.RUnlock()
		return
	}
	subs := make([]matchSubscriber, 0, len(clientsMap))
	for c, pid := range clientsMap {
		subs = append(subs, matchSubscriber{client: c, playerID: pid})
	}
	h.mu.RUnlock()

	for _, sub := range subs {
		state, err := svc.GetMatchStateForPlayer(ctx, matchID, sub.playerID)
		if err != nil {
			continue
		}
		msgType := "state"
		if sender != nil && sub.client == sender {
			msgType = "action_result"
		}
		sub.client.enqueue(wsOutboundMessage{
			Type:       msgType,
			Action:     action,
			BotEvents:  botEvents,
			MatchState: state,
		})
	}
}
