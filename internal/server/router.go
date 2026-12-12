package server

import (
	"context"
	"net/http"

	"github.com/go-chi/chi/v5"
	"github.com/go-chi/chi/v5/middleware"
	"github.com/moncef-an/Tafaron/internal/handler"
	"github.com/moncef-an/Tafaron/internal/history"
	"github.com/moncef-an/Tafaron/internal/service"
	"github.com/moncef-an/Tafaron/internal/stats"
)

// Dependencies holds initialized repositories and components for the server.
type Dependencies struct {
	StatsRepo    stats.Repository
	HistoryRepo  history.Repository
	LifecycleCtx context.Context
}

const maxRequestBodyBytes = 64 * 1024 // 64 KB

// NewRouter constructs a Chi router configured with middlewares and Tafaron API routes.
func NewRouter(deps Dependencies) http.Handler {
	r := chi.NewRouter()

	// Middlewares
	r.Use(middleware.RequestID)
	r.Use(middleware.RealIP)
	r.Use(middleware.Logger)
	r.Use(middleware.Recoverer)
	r.Use(securityHeadersMiddleware)
	r.Use(maxBodySizeMiddleware)
	r.Use(corsMiddleware)

	// Hubs & Services
	roomHub := handler.NewRoomHub()
	matchHub := handler.NewMatchHub()

	rulesSvc := service.NewRulesService()
	statsSvc := service.NewStatsService(deps.StatsRepo)
	historySvc := service.NewHistoryService(deps.HistoryRepo)
	matchSvc := service.NewMatchService(deps.StatsRepo, deps.HistoryRepo)
	roomSvc := service.NewRoomService(matchSvc)
	roomSvc.SetNotifier(roomHub)
	if deps.LifecycleCtx != nil {
		roomSvc.StartReaper(deps.LifecycleCtx)
	}

	// Handlers
	healthH := handler.NewHealthHandler()
	rulesH := handler.NewRulesHandler(rulesSvc)
	statsH := handler.NewStatsHandler(statsSvc)
	historyH := handler.NewHistoryHandler(historySvc)
	matchH := handler.NewMatchHandler(matchSvc)
	matchH.SetMatchHub(matchHub)
	roomH := handler.NewRoomHandler(roomSvc)
	wsH := handler.NewWSHandlerWithHubs(matchSvc, roomSvc, roomHub, matchHub)

	// Routes
	r.Route("/api/v1", func(api chi.Router) {
		api.Get("/health", healthH.Check)
		api.Get("/rules", rulesH.GetRules)

		// Match endpoints
		api.Route("/matches", func(m chi.Router) {
			m.Post("/", matchH.CreateMatch)
			m.Get("/{match_id}", matchH.GetMatchState)
			m.Get("/{match_id}/ws", wsH.ServeMatchWS)
			m.Post("/{match_id}/contract", matchH.SelectContract)
			m.Post("/{match_id}/play", matchH.PlayAction)
			m.Post("/{match_id}/next-deal", matchH.NextDeal)
		})

		// Online room endpoints
		api.Route("/rooms", func(rm chi.Router) {
			rm.Post("/", roomH.CreateRoom)
			rm.Post("/matchmake", roomH.MatchmakePublic)
			rm.Get("/public", roomH.ListPublicRooms)
			rm.Post("/join", roomH.JoinRoom)
			rm.Get("/{room_id}", roomH.GetRoom)
			rm.Get("/{room_id}/ws", wsH.ServeRoomWS)
			rm.Post("/{room_id}/start", roomH.StartRoom)
			rm.Post("/{room_id}/leave", roomH.LeaveRoom)
		})

		// Player statistics
		api.Get("/stats/{player_id}", statsH.GetPlayerStats)

		// Match history
		api.Route("/history", func(h chi.Router) {
			h.Get("/matches/{match_id}", historyH.GetMatch)
			h.Get("/players/{player_id}", historyH.ListPlayerMatches)
		})
	})

	return r
}

func securityHeadersMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("X-Frame-Options", "DENY")
		w.Header().Set("Referrer-Policy", "no-referrer")
		w.Header().Set("Content-Security-Policy", "default-src 'none'")
		w.Header().Set("Cache-Control", "no-store")
		next.ServeHTTP(w, r)
	})
}

func maxBodySizeMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Body != nil {
			r.Body = http.MaxBytesReader(w, r.Body, maxRequestBodyBytes)
		}
		next.ServeHTTP(w, r)
	})
}

func corsMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, OPTIONS")
		w.Header().Set("Access-Control-Allow-Headers", "Accept, Authorization, Content-Type, X-CSRF-Token")

		if r.Method == "OPTIONS" {
			w.WriteHeader(http.StatusOK)
			return
		}

		next.ServeHTTP(w, r)
	})
}
