package main

import (
	"context"
	"database/sql"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	_ "github.com/go-sql-driver/mysql"
	"github.com/moncef-an/Tafaron/internal/history"
	"github.com/moncef-an/Tafaron/internal/server"
	"github.com/moncef-an/Tafaron/internal/stats"
)

func main() {
	logger := slog.New(slog.NewTextHandler(os.Stdout, &slog.HandlerOptions{Level: slog.LevelInfo}))
	slog.SetDefault(logger)

	port := os.Getenv("PORT")
	if port == "" {
		port = "8080"
	}

	// Database Connection (Fallback to in-memory if DB is not configured)
	dbURL := os.Getenv("DB_URL")
	var statsRepo stats.Repository
	var historyRepo history.Repository

	if dbURL != "" {
		logger.Info("connecting to mysql database", "url", maskURL(dbURL))
		db, err := sql.Open("mysql", dbURL)
		if err != nil {
			logger.Warn("failed to open mysql, falling back to in-memory repositories", "error", err)
			statsRepo = stats.NewMemoryRepository()
			historyRepo = history.NewMemoryRepository()
		} else if err := db.Ping(); err != nil {
			logger.Warn("failed to ping mysql, falling back to in-memory repositories", "error", err)
			statsRepo = stats.NewMemoryRepository()
			historyRepo = history.NewMemoryRepository()
		} else {
			logger.Info("connected to mysql database successfully")
			statsRepo = stats.NewSQLCRepository(db)
			historyRepo = history.NewSQLCRepository(db)
		}
	} else {
		logger.Info("no DB_URL configured; using in-memory repositories for stats and history")
		statsRepo = stats.NewMemoryRepository()
		historyRepo = history.NewMemoryRepository()
	}

	// Server run context for graceful shutdown and background reapers
	serverCtx, serverStopCtx := context.WithCancel(context.Background())

	router := server.NewRouter(server.Dependencies{
		StatsRepo:    statsRepo,
		HistoryRepo:  historyRepo,
		LifecycleCtx: serverCtx,
	})

	srv := &http.Server{
		Addr:              fmt.Sprintf(":%s", port),
		Handler:           router,
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       15 * time.Second,
		WriteTimeout:      15 * time.Second,
		IdleTimeout:       60 * time.Second,
		MaxHeaderBytes:    1 << 20, // 1 MB
	}

	sig := make(chan os.Signal, 1)
	signal.Notify(sig, syscall.SIGHUP, syscall.SIGINT, syscall.SIGTERM, syscall.SIGQUIT)

	go func() {
		<-sig
		shutdownCtx, cancel := context.WithTimeout(serverCtx, 30*time.Second)
		defer cancel()

		logger.Info("shutting down HTTP server...")
		if err := srv.Shutdown(shutdownCtx); err != nil {
			logger.Error("server shutdown error", "error", err)
		}
		serverStopCtx()
	}()

	logger.Info("tafaron server started", "port", port, "url", fmt.Sprintf("http://localhost:%s", port))
	if err := srv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
		logger.Error("server failed to start", "error", err)
		os.Exit(1)
	}

	<-serverCtx.Done()
	logger.Info("server gracefully stopped")
}

func maskURL(raw string) string {
	if len(raw) > 20 {
		return raw[:10] + "..." + raw[len(raw)-5:]
	}
	return "mysql://***"
}
