-include .env
export

DB_URL ?= mysql://$(MYSQL_USER):$(MYSQL_PASSWORD)@tcp(localhost:$(MYSQL_PORT))/$(MYSQL_DATABASE)
FLUTTER ?= $(shell command -v flutter 2>/dev/null || echo $(HOME)/sdk/flutter/bin/flutter)
DART ?= $(shell command -v dart 2>/dev/null || echo $(HOME)/sdk/flutter/bin/dart)
PORT ?= 8080

.PHONY: help migrate-up migrate-down migrate-version sqlc-generate \
	run test vet build dev \
	flutter-pub flutter-run flutter-test flutter-analyze flutter-fmt flutter-fmt-check flutter-build flutter-check ci \
	load-smoke load-test load-ws

help:
	@echo "Backend:"
	@echo "  make run             Start Go backend server (port $(PORT))"
	@echo "  make test            Run Go tests with race detector"
	@echo "  make vet             Run go vet"
	@echo "  make build           Build all Go packages"
	@echo "  make dev             Start Go backend + launch Flutter app in Chrome"
	@echo ""
	@echo "Flutter:"
	@echo "  make flutter-run     Launch Flutter app in Chrome (backend must be running)"
	@echo "  make flutter-test    Run Flutter unit & widget tests"
	@echo "  make flutter-analyze Run Flutter static analyzer"
	@echo "  make flutter-fmt     Format Dart code in frontend/lib and frontend/test"
	@echo "  make flutter-check   Check Dart format, analyze, and run Flutter tests"
	@echo "  make flutter-build   Build Flutter web release bundle"
	@echo ""
	@echo "Full CI:"
	@echo "  make ci              Run all Go + Flutter checks locally"
	@echo ""
	@echo "Load Testing (k6):"
	@echo "  make load-smoke      Run k6 smoke tests (lobby, bot-match, ws-match)"
	@echo "  make load-test       Run k6 load profile for REST & match engine"
	@echo "  make load-ws         Run k6 load profile for WebSocket match sync"

migrate-up:
	goose -dir migration mysql "$(DB_URL)" up

migrate-down:
	goose -dir migration mysql "$(DB_URL)" down

migrate-version:
	goose -dir migration mysql "$(DB_URL)" version

sqlc-generate:
	sqlc generate

run:
	go run ./cmd/server

test:
	go test -race ./...

vet:
	go vet ./...

build:
	go build ./...

dev:
	@bash -c 'set -e; \
		BIN=$$(mktemp /tmp/tafaron-server.XXXXXX); \
		go build -o "$$BIN" ./cmd/server; \
		PORT="$(PORT)" "$$BIN" >/tmp/tafaron-dev-server.log 2>&1 & \
		SERVER_PID=$$!; \
		trap "kill $$SERVER_PID 2>/dev/null || true; wait $$SERVER_PID 2>/dev/null || true; rm -f \"$$BIN\"" EXIT INT TERM; \
		echo "Waiting for Go backend on http://localhost:$(PORT)..."; \
		for i in $$(seq 1 60); do \
			if curl -sf "http://127.0.0.1:$(PORT)/api/v1/health" >/dev/null 2>&1; then \
				echo "Backend ready!"; \
				break; \
			fi; \
			if [ "$$i" -eq 60 ]; then \
				echo "Backend failed to start:"; cat /tmp/tafaron-dev-server.log; exit 1; \
			fi; \
			sleep 0.25; \
		done; \
		cd frontend && "$(FLUTTER)" run -d chrome --dart-define=TAFARON_API_BASE_URL=http://localhost:$(PORT)'

flutter-pub:
	cd frontend && "$(FLUTTER)" pub get

flutter-run:
	cd frontend && "$(FLUTTER)" run -d chrome --dart-define=TAFARON_API_BASE_URL=http://localhost:$(PORT)

flutter-test:
	cd frontend && "$(FLUTTER)" test

flutter-analyze:
	cd frontend && "$(FLUTTER)" analyze

flutter-fmt:
	cd frontend && "$(DART)" format lib test

flutter-fmt-check:
	cd frontend && "$(DART)" format --output=none --set-exit-if-changed lib test

flutter-build:
	cd frontend && "$(FLUTTER)" build web --release

flutter-check: flutter-fmt-check flutter-analyze flutter-test

ci: vet build
	go test -race -count=1 ./...

load-smoke:
	BASE_URL=http://localhost:$(PORT) PROFILE=smoke k6 run k6/lobby.js
	BASE_URL=http://localhost:$(PORT) PROFILE=smoke k6 run k6/bot-match.js
	BASE_URL=http://localhost:$(PORT) WS_URL=ws://localhost:$(PORT) PROFILE=smoke k6 run k6/ws-match.js

load-test:
	BASE_URL=http://localhost:$(PORT) PROFILE=$(or $(PROFILE),load) k6 run k6/lobby.js
	BASE_URL=http://localhost:$(PORT) PROFILE=$(or $(PROFILE),load) k6 run k6/bot-match.js

load-ws:
	BASE_URL=http://localhost:$(PORT) WS_URL=ws://localhost:$(PORT) PROFILE=$(or $(PROFILE),load) k6 run k6/ws-match.js