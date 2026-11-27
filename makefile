-include .env
export

DB_URL ?= mysql://$(MYSQL_USER):$(MYSQL_PASSWORD)@tcp(localhost:$(MYSQL_PORT))/$(MYSQL_DATABASE)
FLUTTER ?= $(shell command -v flutter 2>/dev/null || echo $(HOME)/sdk/flutter/bin/flutter)
DART ?= $(shell command -v dart 2>/dev/null || echo $(HOME)/sdk/flutter/bin/dart)
PORT ?= 8080
ANDROID_HOME ?= $(HOME)/Android/Sdk
ANDROID_SDK_ROOT ?= $(ANDROID_HOME)
AVD ?= tafaron_emu
ifneq ($(wildcard /usr/lib/jvm/java-17-openjdk),)
JAVA_HOME := /usr/lib/jvm/java-25-openjdk
export JAVA_HOME
export PATH := $(JAVA_HOME)/bin:$(ANDROID_HOME)/emulator:$(ANDROID_HOME)/platform-tools:$(PATH)
else
export PATH := $(ANDROID_HOME)/emulator:$(ANDROID_HOME)/platform-tools:$(PATH)
endif
export ANDROID_HOME ANDROID_SDK_ROOT

.PHONY: help migrate-up migrate-down migrate-version sqlc-generate \
	run test vet build dev \
	flutter-pub flutter-run flutter-test flutter-analyze flutter-fmt flutter-fmt-check flutter-build flutter-check ci \
	emu-list emu-up emu-down emu-run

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
	@echo "Android Emulator:"
	@echo "  make emu-list        List available Android Virtual Devices (AVDs)"
	@echo "  make emu-up          Start Android emulator (AVD=$(AVD)) and forward port $(PORT)"
	@echo "  make emu-down        Stop the running Android emulator"
	@echo "  make emu-run         Run Flutter app on connected Android device/emulator"
	@echo ""
	@echo "Full CI:"
	@echo "  make ci              Run all Go + Flutter checks locally"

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

# Android Emulator & ADB helpers
emu-list:
	@command -v emulator >/dev/null 2>&1 || { echo "Error: 'emulator' not found. Set ANDROID_HOME (currently $(ANDROID_HOME)) or add it to PATH."; exit 1; }
	@emulator -list-avds

emu-up:
	@command -v emulator >/dev/null 2>&1 || { echo "Error: 'emulator' not found. Set ANDROID_HOME (currently $(ANDROID_HOME)) or add it to PATH."; exit 1; }
	@command -v adb >/dev/null 2>&1 || { echo "Error: 'adb' not found. Set ANDROID_HOME (currently $(ANDROID_HOME)) or add it to PATH."; exit 1; }
	@bash -c 'set -e; \
		if ! adb devices | awk "NR>1 && \$$2==\"device\" {found=1} END {exit !found}"; then \
			AVD_NAME="$(AVD)"; \
			if ! emulator -list-avds | grep -qx "$$AVD_NAME"; then \
				AVD_NAME=$$(emulator -list-avds | head -n 1); \
			fi; \
			if [ -z "$$AVD_NAME" ]; then \
				echo "Error: No Android Virtual Devices found. Create one in Android Studio or via avdmanager."; \
				exit 1; \
			fi; \
			echo "Starting Android emulator ($$AVD_NAME)..."; \
			nohup emulator -avd "$$AVD_NAME" -gpu host >/tmp/tafaron-emu.log 2>&1 & \
			echo "Waiting for adb device readiness..."; \
			adb wait-for-device; \
			until [ "$$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d "\r")" = "1" ]; do sleep 1; done; \
		else \
			echo "Android device/emulator already running."; \
		fi; \
		adb reverse "tcp:$(PORT)" "tcp:$(PORT)"; \
		echo "Emulator ready with adb reverse tcp:$(PORT) -> tcp:$(PORT)."'

emu-down:
	@command -v adb >/dev/null 2>&1 || { echo "Error: 'adb' not found. Set ANDROID_HOME (currently $(ANDROID_HOME)) or add it to PATH."; exit 1; }
	@adb emu kill

emu-run:
	@command -v adb >/dev/null 2>&1 && adb devices | awk 'NR>1 && $$2=="device" {found=1} END {exit !found}' && adb reverse "tcp:$(PORT)" "tcp:$(PORT)" || true
	cd frontend && "$(FLUTTER)" run --dart-define=TAFARON_API_BASE_URL=http://localhost:$(PORT)
	$(MAKE) flutter-check
emu-dev:
	@command -v go >/dev/null 2>&1 || { echo "Error: 'go' not found in PATH."; exit 1; }
	@bash -c 'set -e; \
		STARTED_GO=0; \
		GO_PID=""; \
		cleanup() { \
			if [ "$$STARTED_GO" = "1" ] && [ -n "$$GO_PID" ] && kill -0 "$$GO_PID" 2>/dev/null; then \
				echo ""; \
				echo "Stopping Go backend (PID $$GO_PID)..."; \
				kill "$$GO_PID" 2>/dev/null || true; \
				wait "$$GO_PID" 2>/dev/null || true; \
			fi; \
		}; \
		trap cleanup EXIT INT TERM; \
		if ! ss -tln 2>/dev/null | grep -q ":$(PORT)\b"; then \
			echo "Starting Go backend on :$(PORT)..."; \
			go run ./cmd/server >/tmp/tafaron-go.log 2>&1 & \
			GO_PID=$$!; \
			STARTED_GO=1; \
			for i in $$(seq 1 30); do \
				if ss -tln 2>/dev/null | grep -q ":$(PORT)\b"; then \
					echo "Go backend ready on :$(PORT)."; \
					break; \
				fi; \
				if ! kill -0 "$$GO_PID" 2>/dev/null; then \
					echo "Error: Go backend exited early. Check /tmp/tafaron-go.log"; \
					cat /tmp/tafaron-go.log; \
					exit 1; \
				fi; \
				sleep 1; \
			done; \
		else \
			echo "Port $(PORT) already in use; assuming Go backend is running."; \
		fi; \
		$(MAKE) emu-up; \
		if command -v adb >/dev/null 2>&1 && adb devices | awk "NR>1 && \$$2==\"device\" {found=1} END {exit !found}"; then \
			adb reverse "tcp:$(PORT)" "tcp:$(PORT)"; \
		fi; \
		cd frontend && "$(FLUTTER)" run --dart-define=TAFARON_API_BASE_URL=http://localhost:$(PORT); \
		cd .. && $(MAKE) flutter-check'