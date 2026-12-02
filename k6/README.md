# Tafaron k6 Load Testing Suite

Load, stress, and WebSocket concurrency tests for the Tafaron Go backend.

## Scripts

- `k6/lobby.js` — REST & repository stress (`/api/v1/health`, public/private room creation, listing, joining, leaving, player stats, and match history).
- `k6/bot-match.js` — Game engine & concurrency stress (creates `quick_6` bot matches and dynamically plays legal contracts/cards from server state).
- `k6/ws-match.js` — Real-time WebSocket sync (`/api/v1/matches/{match_id}/ws` handshake, `select_contract`, `play_action`, `next_deal`, and clean disconnect).

## Environment Variables

| Variable | Default | Description |
|---|---|---|
| `BASE_URL` | `http://localhost:8080` | Backend HTTP base URL |
| `WS_URL` | `ws://localhost:8080` | Backend WebSocket base URL |
| `PROFILE` | `smoke` | Load profile: `smoke` (3 VUs, 30s), `load` (ramp to 50 VUs, hold 1m), `stress` (50 → 150 → 300 VUs) |

## Running Against In-Memory Backend (No `DB_URL`)

1. Start the Go server in terminal 1:
   ```bash
   make run
   ```
2. Run tests in terminal 2:
   ```bash
   make load-smoke   # Quick smoke check across all 3 scripts
   make load-test    # 50-VU load test (lobby + bot-match)
   make load-ws      # 50-VU WebSocket load test
   ```

   Or invoke `k6` directly with custom profiles/URLs:
   ```bash
   PROFILE=stress k6 run k6/bot-match.js
   BASE_URL=http://127.0.0.1:8080 WS_URL=ws://127.0.0.1:8080 PROFILE=load k6 run k6/ws-match.js
   ```

## Running Against Docker MySQL & Redis

1. Configure `.env` and start infrastructure:
   ```bash
   cp .env.exemple .env
   docker compose up -d
   make migrate-up
   ```
2. Start the Go server with `DB_URL` exported (see `makefile` for the `DB_URL` format):
   ```bash
   make run
   ```
3. Run any k6 target:
   ```bash
   make load-smoke
   PROFILE=stress k6 run k6/lobby.js
   ```
