# Tafaron

Tafaron is a 4-player Barbu-variant card game engine and cross-platform Flutter client. It pairs a Go backend (`chi`, `sqlc`, `goose`, WebSockets) with a responsive Flutter UI supporting Web (Chrome) and Android.

## Core Features

- **Full Tafaron / Barbu Engine:** 32-card deck (`7` to `As` across 4 suits, no trumps, counter-clockwise turns) and all 6 contracts:
  - **Roi de cœur** (`-40` pts, immediate deal end when `R♥` is taken)
  - **Les plis** (`-5` pts per trick)
  - **Les dames** (`-10` pts per Queen)
  - **Les cœurs** (`-5` pts per Heart)
  - **Réussite** (`+200` / `+120` / `0` / `0`, shedding domino variant with Ace replay)
  - **Salade** (`-160` pts combining all 4 negative contracts)
- **Single-Player vs. Bots:** Configurable bot difficulty and seat selection (`North`, `East`, `South`, `West`), with `Standard (24 deals)` or quick match modes.
- **Online Rooms:** Create public or private rooms with shareable codes, browse open public rooms, or matchmake.
- **Real-Time Sync:** WebSocket match endpoint (`/api/v1/matches/{match_id}/ws`) with REST fallback.
- **Match History & Player Stats:** Tracked via MySQL (`sqlc` + `goose`) with automatic in-memory fallback when `DB_URL` is unset.

---

## Tech Stack & Architecture

### Backend (`Go 1.26.5`)
- **HTTP Router & Middleware:** `github.com/go-chi/chi/v5`
- **WebSockets:** `github.com/gorilla/websocket`
- **Database & Migrations:** MySQL (`github.com/go-sql-driver/mysql`), `goose` raw SQL migrations, `sqlc` type-safe queries
- **Architecture:** Clean layering (`handler` → `service` → `repository` / `game` engine)

### Frontend (`Flutter / Dart ^3.14.0`)
- **UI:** `material_ui`, custom card/table animations, Réussite board view
- **Networking:** `http` REST client + `web_socket_channel` WebSocket client (`TAFARON_API_BASE_URL` configurable via `--dart-define`)

### Directory Structure

```text
Tafaron/
├── cmd/server/          # Go HTTP/WebSocket server entrypoint (main.go)
├── internal/
│   ├── db/              # sqlc-generated database code (do not edit manually)
│   ├── dto/             # Explicit HTTP/WebSocket request & response structs
│   ├── game/            # Core card, deck, contract, match, scoring, bot, and room engine
│   ├── handler/         # Chi HTTP & WebSocket handlers
│   ├── history/         # Match history repositories (MySQL/sqlc + in-memory)
│   ├── server/          # Router setup and middlewares
│   ├── service/         # Business logic (match, room, rules, stats, history)
│   └── stats/           # Player statistics repositories (MySQL/sqlc + in-memory)
├── migration/           # Goose SQL migrations (users, matches, stats)
├── query/               # sqlc SQL query definitions
├── frontend/
│   ├── lib/
│   │   ├── main.dart    # Flutter entrypoint
│   │   ├── models/      # Client data models
│   │   ├── screens/     # Lobby, GameTable, Rules, StatsHistory screens
│   │   ├── services/    # REST API & WebSocket clients
│   │   ├── state/       # MatchController state management
│   │   ├── theme/       # App theme & styling
│   │   └── widgets/     # PlayingCard, SeatBadge, ReussiteBoardView, etc.
│   └── test/            # Flutter unit & widget tests
├── docker-compose.yml   # Local MySQL & Redis containers
├── makefile             # Dev, test, migration, Flutter, and Android emulator targets
├── sqlc.yaml            # sqlc configuration
├── RULES.md             # Authoritative game rules & scoring invariants
└── CONTRIBUTING.md      # Contribution workflow & standards
```

---

## Prerequisites & Local Setup

- **Go** `1.26.5`+
- **Flutter SDK** (Dart `^3.14.0`)
- **Optional (for persistent DB & migrations):** Docker / Docker Compose, `goose`, `sqlc`
- **Optional (for Android):** Android SDK (`ANDROID_HOME`), `adb`, `emulator`, and JDK 17

### 1. Clone the Repository

```bash
git clone https://github.com/moncef-an/Tafaron.git
cd Tafaron
```

### 2. Configure Environment (Optional for In-Memory Dev)

The server runs out of the box with in-memory stats/history repositories when `DB_URL` is not set. To use MySQL/Redis via Docker:

```bash
cp .env.exemple .env
# Edit .env with your MYSQL_* and REDIS_* credentials
docker compose up -d
make migrate-up
```

### 3. Run Backend + Flutter Web Together

```bash
make dev
```

This builds and starts the Go server on `http://localhost:8080` (configurable via `PORT`), waits for `/api/v1/health`, and launches the Flutter app in Chrome with `--dart-define=TAFARON_API_BASE_URL=http://localhost:8080`.

### 4. Run Backend and Client Separately

**Start only the Go backend:**
```bash
make run
```

**Run Flutter in Chrome (with backend already running):**
```bash
make flutter-pub
make flutter-run
```

---

## Running Tests

### Backend (Go)

```bash
go test ./...
# Or with race detector (recommended):
make test
# Full Go checks (vet, build, race-tested suite):
make ci
```

### Frontend (Flutter)

```bash
cd frontend
flutter test
# Or run format check + analyzer + tests together:
make flutter-check
```

---

## Contributing & Roadmap

- **Game Rules:** All card, contract, turn, and scoring behavior is specified in [`RULES.md`](RULES.md).
- **How to Contribute:** See [`CONTRIBUTING.md`](CONTRIBUTING.md) for the branch/PR workflow, coding standards, and verification checklist.
- **Open Tasks:** Check the repository's **GitHub Issues** for prioritized backend, frontend (including mobile responsiveness), and full-stack tasks.
