# Project: Tafaron

Module: `github.com/moncef-an/Tafaron`  
Go Version: `1.26.5`

## Tech Stack- **Language:** Go 1.26.5
- **HTTP Router:** `go-chi/chi/v5`
- **Database Migrations:** `goose` (raw SQL migrations)
- **Database Queries:** `sqlc` (type-safe generated Go code from SQL)
- **Cache / Pub-Sub / Ephemeral State:** Redis (`go-redis/v9`)
- **Real-Time Transport:** WebSocket    s

## Architecture & Boundaries
- Follow **Clean Architecture**: `handler` (HTTP/WS) -> `service` (business logic) -> `repository` (sqlc / Redis).
- **Handlers** only parse/validate input, call services, and serialize DTOs. Never put business logic or SQL calls in handlers.
- **DTOs:** Use explicit request/response structs. Never expose raw `sqlc` models directly in HTTP or WebSocket payloads.
- **Dependency Injection:** Pass dependencies (DB store, Redis client, logger, hub) via constructors; avoid package-level globals.

## Game Domain & Rules (RULES.md)
@[Game Rules](RULES.md)
- **Source of Truth:** `RULES.md` (located at `RULES.md` / `Tafaron/RULES.md`) is the **authoritative, single source of truth** for all game mechanics, card values, contract rules, turn orders, and scoring invariants.
- **Always Refer Back to `RULES.md`:** Whenever implementing, reviewing, modifying, or testing any game logic, cards, contracts, scoring, or state machines, **always consult `RULES.md`**. Never guess, invent, or deviate from the rules specified in `RULES.md`.
- **Zero-Sum Engine Invariants:**
  - Deal totals: `RoiDeCoeur` (-40), `LesPlis` (-40), `LesDames` (-40), `LesCoeurs` (-40), `Salade` (-160), `Reussite` (+320).
  - Each announcer's 6-deal series must sum to exactly `0` across all players.
  - Total match score across all 4 players must sum to exactly `0`.
- **Core Game Mechanics Summary:**
  - 32-card deck (Sept to As, 4 suits, no trumps, counter-clockwise rotation).
  - Match setup: player dealt King of Hearts (`Roi de cœur`) is the shuffler (last announcer); player after shuffler is 1st announcer.
  - Match lifecycle: 4 announcers × 6 consecutive contracts per announcer = 24 deals.
  - Trick rules: Must follow suit; Heart lead forbidden in `RoiDeCoeur`, `LesCoeurs`, and `Salade` unless holding only Hearts.
  - Réussite: Shedding domino game; base rank set by announcer opening (except 7 or Ace); Ace gives extra turn; ends when 2 players finish (+200, +120, 0, 0).

## Database Rules (Goose + sqlc)
- **Never edit generated `sqlc` files manually.** Always update the `.sql` query files or migrations and run `sqlc generate`.
- Keep all schema changes in versioned Goose migration files with both `-- +goose Up` and `-- +goose Down` blocks.
- Use explicit database transactions for any operation that modifies multiple tables or requires atomic state transitions.

## WebSocket & Concurrency Rules
- **Single writer per connection:** WebSocket connections are not safe for concurrent writes. Route all outbound messages through a dedicated write pump/channel per client.
- **Clean disconnects:** Always handle `context.Context` cancellation, read/write deadlines, and ping/pong heartbeats to prevent goroutine leaks.
- **State safety:** Protect shared in-memory state (rooms, hubs, active sessions) with proper synchronization (`sync.RWMutex`, channels, or atomic operations).
- Keep WebSocket transport logic (hub, client read/write pumps) decoupled from core domain rules.

## Redis Rules
- Always pass `ctx` to every Redis call and set explicit TTLs on ephemeral keys.
- Centralize key naming conventions (e.g., `tafaron:<entity>:<id>`) in one place to avoid typos and collisions.

## Go Coding Standards
- Pass `context.Context` as the first parameter to all service, repository, and I/O functions.
- Wrap errors with context using `fmt.Errorf("...: %w", err)` and check sentinel errors with `errors.Is` / `errors.As`.
- Use standard library structured logging (`log/slog`).

## Common Commands
- Generate DB code: `sqlc generate`
- Run migrations: `goose up`
- Run tests with race detector: `go test -race ./...`

## Hard Rules
- Do not add new third-party dependencies to `go.mod` without asking first.
- Every change touching concurrency, WebSockets, or core logic must pass `go test -race ./...`.
- Always strictly adhere to `RULES.md` for all card mechanics, contract rules, and scoring invariants.
- Keep functions small, readable, and idiomatic Go—avoid unnecessary abstractions.