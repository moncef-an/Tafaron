-include .env
export

DB_URL ?= mysql://$(MYSQL_USER):$(MYSQL_PASSWORD)@tcp(localhost:$(MYSQL_PORT))/$(MYSQL_DATABASE)
PORT ?= 8080
FLUTTER_DEVICE ?= chrome

.PHONY: migrate-up migrate-down migrate-version sqlc-generate run test dev flutter-run flutter-test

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

flutter-run:
	cd frontend && flutter pub get && flutter run -d $(FLUTTER_DEVICE) --dart-define=TAFARON_API_BASE_URL=http://localhost:$(PORT)

flutter-test:
	cd frontend && flutter test

dev:
	@trap 'kill $$BACKEND_PID 2>/dev/null || true' EXIT INT TERM; \
	PORT=$(PORT) go run ./cmd/server & \
	BACKEND_PID=$$!; \
	sleep 1; \
	if ! kill -0 $$BACKEND_PID 2>/dev/null; then \
		echo "Backend failed to start"; \
		exit 1; \
	fi; \
	cd frontend && flutter pub get && flutter run -d $(FLUTTER_DEVICE) --dart-define=TAFARON_API_BASE_URL=http://localhost:$(PORT)
