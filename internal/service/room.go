package service

import (
	"context"
	"crypto/rand"
	"errors"
	"fmt"
	"math/big"
	"sort"
	"strings"
	"sync"
	"time"

	"github.com/moncef-an/Tafaron/internal/dto"
)

const (
	RoomMaxPlayers    = 4
	RoomCodeLength    = 6
	RoomStatusWaiting = "waiting"
	RoomStatusStarted = "started"
	VisibilityPublic  = "public"
	VisibilityPrivate = "private"

	roomCodeAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
)

var (
	ErrRoomNotFound       = errors.New("room not found")
	ErrRoomFull           = errors.New("Room is full (4/4 players). Cannot exceed 4 players.")
	ErrRoomAlreadyStarted = errors.New("room has already started")
	ErrInvalidVisibility  = errors.New("visibility must be 'public' or 'private'")
	ErrInvalidRoomMode    = errors.New("mode must be 'standard_24' or 'quick_6'")
	ErrNotEnoughPlayers   = errors.New("not enough players to start room")
	ErrPlayerNotInRoom    = errors.New("player is not in room")
)

type onlineRoom struct {
	id           string
	code         string
	visibility   string
	status       string
	mode         string
	hostPlayerID string
	players      []dto.RoomPlayerDTO
	matchID      string
	createdAt    time.Time
}

// RoomService manages online multiplayer rooms and public matchmaking.
type RoomService struct {
	mu        sync.RWMutex
	rooms     map[string]*onlineRoom
	codeIndex map[string]string // uppercase code -> roomID
	matchSvc  *MatchService
}

// NewRoomService constructs a RoomService backed by MatchService.
func NewRoomService(matchSvc *MatchService) *RoomService {
	return &RoomService{
		rooms:     make(map[string]*onlineRoom),
		codeIndex: make(map[string]string),
		matchSvc:  matchSvc,
	}
}

// CreateRoom creates a new public or private room with a unique 6-character uppercase code.
func (s *RoomService) CreateRoom(_ context.Context, req dto.CreateRoomRequest) (*dto.RoomDTO, error) {
	visibility := strings.ToLower(strings.TrimSpace(req.Visibility))
	if visibility != VisibilityPublic && visibility != VisibilityPrivate {
		return nil, ErrInvalidVisibility
	}

	mode, err := normalizeRoomMode(req.Mode)
	if err != nil {
		return nil, err
	}

	playerID := strings.TrimSpace(req.PlayerID)
	if playerID == "" {
		playerID = generateUUID()
	}
	playerName := sanitizePlayerName(req.PlayerName)

	s.mu.Lock()
	defer s.mu.Unlock()

	room, err := s.createRoomLocked(visibility, mode, playerID, playerName)
	if err != nil {
		return nil, err
	}

	res := roomToDTO(room)
	return &res, nil
}

// MatchmakePublic joins an open public room matching the requested mode, or creates a new one.
func (s *RoomService) MatchmakePublic(_ context.Context, req dto.MatchmakeRequest) (*dto.RoomDTO, error) {
	mode, err := normalizeRoomMode(req.Mode)
	if err != nil {
		return nil, err
	}

	playerID := strings.TrimSpace(req.PlayerID)
	if playerID == "" {
		playerID = generateUUID()
	}
	playerName := sanitizePlayerName(req.PlayerName)

	s.mu.Lock()
	defer s.mu.Unlock()

	// Check if player is already in a waiting public room of this mode, or collect candidates.
	var candidates []*onlineRoom
	for _, r := range s.rooms {
		if r.visibility != VisibilityPublic || r.status != RoomStatusWaiting || r.mode != mode {
			continue
		}
		for _, p := range r.players {
			if p.PlayerID == playerID {
				res := roomToDTO(r)
				return &res, nil
			}
		}
		if len(r.players) < RoomMaxPlayers {
			candidates = append(candidates, r)
		}
	}

	if len(candidates) > 0 {
		// Fill the oldest open room first for deterministic matchmaking.
		sort.Slice(candidates, func(i, j int) bool {
			return candidates[i].createdAt.Before(candidates[j].createdAt)
		})
		target := candidates[0]
		target.players = append(target.players, dto.RoomPlayerDTO{
			PlayerID:   playerID,
			PlayerName: playerName,
			Position:   len(target.players),
			IsHost:     false,
		})
		res := roomToDTO(target)
		return &res, nil
	}

	room, err := s.createRoomLocked(VisibilityPublic, mode, playerID, playerName)
	if err != nil {
		return nil, err
	}

	res := roomToDTO(room)
	return &res, nil
}

// ListPublicRooms returns all open public rooms waiting for players.
func (s *RoomService) ListPublicRooms(_ context.Context) (*dto.PublicRoomsResponse, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	var rooms []*onlineRoom
	for _, r := range s.rooms {
		if r.visibility == VisibilityPublic && r.status == RoomStatusWaiting && len(r.players) < RoomMaxPlayers {
			rooms = append(rooms, r)
		}
	}

	sort.Slice(rooms, func(i, j int) bool {
		return rooms[i].createdAt.Before(rooms[j].createdAt)
	})

	out := make([]dto.RoomDTO, 0, len(rooms))
	for _, r := range rooms {
		out = append(out, roomToDTO(r))
	}

	return &dto.PublicRoomsResponse{Rooms: out}, nil
}

// JoinRoomByCode joins a room using its 6-character code (case-insensitive).
func (s *RoomService) JoinRoomByCode(_ context.Context, req dto.JoinRoomRequest) (*dto.RoomDTO, error) {
	code := strings.ToUpper(strings.TrimSpace(req.Code))
	if code == "" {
		return nil, errors.New("room code is required")
	}

	playerID := strings.TrimSpace(req.PlayerID)
	if playerID == "" {
		playerID = generateUUID()
	}
	playerName := sanitizePlayerName(req.PlayerName)

	s.mu.Lock()
	defer s.mu.Unlock()

	roomID, ok := s.codeIndex[code]
	if !ok {
		return nil, ErrRoomNotFound
	}
	room, ok := s.rooms[roomID]
	if !ok {
		return nil, ErrRoomNotFound
	}

	if room.status != RoomStatusWaiting {
		return nil, ErrRoomAlreadyStarted
	}

	// Avoid duplicate join if same player_id is already in the room.
	for _, p := range room.players {
		if p.PlayerID == playerID {
			res := roomToDTO(room)
			return &res, nil
		}
	}

	if len(room.players) >= RoomMaxPlayers {
		return nil, ErrRoomFull
	}

	room.players = append(room.players, dto.RoomPlayerDTO{
		PlayerID:   playerID,
		PlayerName: playerName,
		Position:   len(room.players),
		IsHost:     false,
	})

	res := roomToDTO(room)
	return &res, nil
}

// GetRoom returns the current state of a room by its ID.
func (s *RoomService) GetRoom(_ context.Context, roomID string) (*dto.RoomDTO, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	room, ok := s.rooms[roomID]
	if !ok {
		return nil, ErrRoomNotFound
	}

	res := roomToDTO(room)
	return &res, nil
}

// StartRoom transitions a waiting room with exactly 4 players to started and creates a match.
func (s *RoomService) StartRoom(ctx context.Context, roomID string, _ dto.RoomActionRequest) (*dto.RoomDTO, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	room, ok := s.rooms[roomID]
	if !ok {
		return nil, ErrRoomNotFound
	}

	if room.status != RoomStatusWaiting {
		return nil, ErrRoomAlreadyStarted
	}

	count := len(room.players)
	if count < RoomMaxPlayers {
		return nil, fmt.Errorf("%w: Exactly 4 players are required to start (currently %d/4).", ErrNotEnoughPlayers, count)
	}
	if count > RoomMaxPlayers {
		return nil, fmt.Errorf("%w: cannot exceed 4 players (currently %d/4)", ErrRoomFull, count)
	}

	var matchID string
	if s.matchSvc != nil {
		hostName := "Player"
		if len(room.players) > 0 {
			hostName = room.players[0].PlayerName
		}
		matchState, err := s.matchSvc.CreateMatch(ctx, dto.CreateMatchRequest{
			Mode:           room.mode,
			Category:       "online",
			PlayerName:     hostName,
			PlayerPosition: 0,
		})
		if err != nil {
			return nil, fmt.Errorf("create match for room: %w", err)
		}
		matchID = matchState.MatchID
	} else {
		matchID = generateUUID()
	}

	room.status = RoomStatusStarted
	room.matchID = matchID

	res := roomToDTO(room)
	return &res, nil
}

// LeaveRoom removes a player from a waiting room, reassigning host or deleting the room if empty.
func (s *RoomService) LeaveRoom(_ context.Context, roomID string, req dto.RoomActionRequest) (*dto.RoomDTO, error) {
	playerID := strings.TrimSpace(req.PlayerID)
	if playerID == "" {
		return nil, errors.New("player_id is required")
	}

	s.mu.Lock()
	defer s.mu.Unlock()

	room, ok := s.rooms[roomID]
	if !ok {
		return nil, ErrRoomNotFound
	}

	if room.status != RoomStatusWaiting {
		return nil, ErrRoomAlreadyStarted
	}

	idx := -1
	for i, p := range room.players {
		if p.PlayerID == playerID {
			idx = i
			break
		}
	}
	if idx == -1 {
		return nil, ErrPlayerNotInRoom
	}

	room.players = append(room.players[:idx], room.players[idx+1:]...)

	if len(room.players) == 0 {
		delete(s.codeIndex, room.code)
		delete(s.rooms, room.id)
		return &dto.RoomDTO{
			RoomID:     room.id,
			Code:       room.code,
			Visibility: room.visibility,
			Status:     room.status,
			Mode:       room.mode,
			MaxPlayers: RoomMaxPlayers,
			Players:    []dto.RoomPlayerDTO{},
		}, nil
	}

	// Re-index positions and reassign host if needed.
	for i := range room.players {
		room.players[i].Position = i
		room.players[i].IsHost = i == 0
	}
	room.hostPlayerID = room.players[0].PlayerID

	res := roomToDTO(room)
	return &res, nil
}

func (s *RoomService) createRoomLocked(visibility, mode, playerID, playerName string) (*onlineRoom, error) {
	code, err := s.generateUniqueCodeLocked()
	if err != nil {
		return nil, fmt.Errorf("generate room code: %w", err)
	}

	roomID := generateUUID()
	room := &onlineRoom{
		id:           roomID,
		code:         code,
		visibility:   visibility,
		status:       RoomStatusWaiting,
		mode:         mode,
		hostPlayerID: playerID,
		players: []dto.RoomPlayerDTO{
			{
				PlayerID:   playerID,
				PlayerName: playerName,
				Position:   0,
				IsHost:     true,
			},
		},
		createdAt: time.Now(),
	}

	s.rooms[roomID] = room
	s.codeIndex[code] = roomID
	return room, nil
}

func (s *RoomService) generateUniqueCodeLocked() (string, error) {
	max := big.NewInt(int64(len(roomCodeAlphabet)))
	for attempt := 0; attempt < 32; attempt++ {
		var b strings.Builder
		b.Grow(RoomCodeLength)
		for i := 0; i < RoomCodeLength; i++ {
			n, err := rand.Int(rand.Reader, max)
			if err != nil {
				return "", err
			}
			b.WriteByte(roomCodeAlphabet[n.Int64()])
		}
		code := b.String()
		if _, exists := s.codeIndex[code]; !exists {
			return code, nil
		}
	}
	return "", errors.New("failed to generate unique room code")
}

func normalizeRoomMode(raw string) (string, error) {
	m := strings.ToLower(strings.TrimSpace(raw))
	switch m {
	case "", "standard_24":
		return "standard_24", nil
	case "quick_6":
		return "quick_6", nil
	default:
		return "", ErrInvalidRoomMode
	}
}

func roomToDTO(r *onlineRoom) dto.RoomDTO {
	players := make([]dto.RoomPlayerDTO, len(r.players))
	copy(players, r.players)
	return dto.RoomDTO{
		RoomID:       r.id,
		Code:         r.code,
		Visibility:   r.visibility,
		Status:       r.status,
		Mode:         r.mode,
		HostPlayerID: r.hostPlayerID,
		MaxPlayers:   RoomMaxPlayers,
		Players:      players,
		MatchID:      r.matchID,
	}
}
