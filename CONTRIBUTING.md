# Contributing to Tafaron

Thank you for contributing to Tafaron! Please follow this workflow and set of engineering standards to keep changes clean, consistent, and well-tested.

---

## Getting Started

1. **Fork & Clone**
   ```bash
   git clone https://github.com/<your-username>/Tafaron.git
   cd Tafaron
   ```
2. **Install Frontend Dependencies**
   ```bash
   make flutter-pub
   ```
3. **Verify Baseline Tests Pass**
   ```bash
   go test -race ./...
   make flutter-check
   ```

---

## Issue & Branch Workflow

1. **Pick or Open an Issue:** Choose an existing GitHub Issue (or open one describing the bug/feature before large changes).
2. **Create a Descriptive Branch** from `main`:
   - Bug fixes: `fix/issue-<number>-short-description` (e.g., `fix/issue-11-mobile-hand-layout`)
   - Features: `feat/issue-<number>-short-description` (e.g., `feat/issue-1-ws-match-hub`)
   - Docs/tests: `docs/...` or `test/...`
3. **Implement & Test:** Keep PRs focused on a single issue. Add or update unit/widget tests covering your changes.
4. **Open a Pull Request:** Reference the issue in your PR description using `Closes #<issue-number>`.

---

## Coding & Architecture Standards

### Go Backend
- **Clean Layering:** Keep `handler` (HTTP/WS parsing & DTO serialization) → `service` (business logic) → `repository` / `game` engine strictly separated. Never put SQL or domain logic in handlers.
- **DTOs & Error Safety:** Use explicit structs in `internal/dto`. Never expose raw `sqlc` models, secrets, or internal error strings directly in API/WebSocket responses.
- **Concurrency & WebSockets:** Keep a single writer per WebSocket connection (`writePump` + buffered channel), protect shared state with `sync.RWMutex` or channels, and handle `context.Context` cancellation cleanly.
- **Database (`goose` + `sqlc`):**
  - Never edit generated files in `internal/db/` manually.
  - Put schema changes in versioned `migration/*.sql` files with `-- +goose Up` and `-- +goose Down`.
  - Update `query/*.sql` and regenerate with `make sqlc-generate`.
- **Game Rules:** Any change touching game mechanics or scoring must adhere to [`RULES.md`](RULES.md) and preserve zero-sum invariants.
- **Dependencies:** Do not add new third-party Go dependencies to `go.mod` without discussing it in the issue first.

### Flutter Frontend
- **Modularity:** Keep screens (`frontend/lib/screens/`), reusable widgets (`frontend/lib/widgets/`), state (`frontend/lib/state/`), and network clients (`frontend/lib/services/`) cleanly separated.
- **Mobile Responsiveness:** Ensure all tables, card trays, opponent badges, overlays, and lobby controls render cleanly without clipping or `RenderFlex` overflow on narrow mobile viewports (down to `~393px` width, e.g., iPhone 16) as well as desktop/web.
- **Mounted & Lifecycle Safety:** Guard async state updates and dispose controllers/subscriptions cleanly.

---

## Pull Request Checklist

Before requesting review, verify all checks pass locally:

- [ ] **Go formatting & checks:**
  ```bash
  gofmt -l .
  go vet ./...
  go test -race -count=1 ./...
  ```
- [ ] **Flutter formatting, analysis & tests:**
  ```bash
  cd frontend
  dart format --output=none --set-exit-if-changed lib test
  flutter analyze
  flutter test
  ```
- [ ] **UI / Responsive Changes:** Include before/after screenshots (especially at mobile width ~393px if layout changed).
- [ ] **PR Link:** PR description includes `Closes #<issue-number>`.
