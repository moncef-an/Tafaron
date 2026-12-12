package dto

// CreateRoomRequest is the payload to create a new online room.
type CreateRoomRequest struct {
	Visibility string `json:"visibility"` // "public" or "private"
	Mode       string `json:"mode"`       // "standard_24" or "quick_6"
	PlayerID   string `json:"player_id"`
	PlayerName string `json:"player_name"`
}

// JoinRoomRequest is the payload to join a room by its 6-character code.
type JoinRoomRequest struct {
	Code       string `json:"code"`
	PlayerID   string `json:"player_id"`
	PlayerName string `json:"player_name"`
}

// MatchmakeRequest is the payload to join or create an open public room.
type MatchmakeRequest struct {
	Mode       string `json:"mode"` // "standard_24" or "quick_6"
	PlayerID   string `json:"player_id"`
	PlayerName string `json:"player_name"`
}

// RoomActionRequest is the payload for player-scoped room actions (start, leave).
type RoomActionRequest struct {
	PlayerID string `json:"player_id"`
}

// RoomPlayerDTO represents a player seated in a waiting or started room.
type RoomPlayerDTO struct {
	PlayerID   string `json:"player_id"`
	PlayerName string `json:"player_name"`
	Position   int    `json:"position"`
	IsHost     bool   `json:"is_host"`
}

// RoomDTO represents the public/lobby state of an online room.
type RoomDTO struct {
	RoomID       string          `json:"room_id"`
	Code         string          `json:"code"`
	Visibility   string          `json:"visibility"` // "public" or "private"
	Status       string          `json:"status"`     // "waiting" or "started"
	Mode         string          `json:"mode"`
	HostPlayerID string          `json:"host_player_id"`
	MaxPlayers   int             `json:"max_players"` // always 4
	Players      []RoomPlayerDTO `json:"players"`
	MatchID      string          `json:"match_id,omitempty"`
}

// PublicRoomsResponse wraps the list of open public rooms.
type PublicRoomsResponse struct {
	Rooms []RoomDTO `json:"rooms"`
}

// RoomWSEvent represents a real-time room lifecycle message pushed over WebSocket.
type RoomWSEvent struct {
	Type    string   `json:"type"` // "room_state", "player_joined", "player_left", "room_started", "error"
	Room    *RoomDTO `json:"room,omitempty"`
	MatchID string   `json:"match_id,omitempty"`
	Error   string   `json:"error,omitempty"`
}
