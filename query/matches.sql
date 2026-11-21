-- name: CreateMatch :exec
INSERT INTO matches (id, mode, category, total_deals, winner_id, started_at, finished_at)
VALUES (?, ?, ?, ?, ?, ?, ?);

-- name: CreateMatchParticipant :exec
INSERT INTO match_participants (match_id, player_id, player_name, position, final_score, rank_pos, is_winner)
VALUES (?, ?, ?, ?, ?, ?, ?);

-- name: CreateMatchDeal :exec
INSERT INTO match_deals (match_id, deal_number, series_number, announcer, contract_id, north_score, east_score, south_score, west_score)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);

-- name: GetMatchByID :one
SELECT id, mode, category, total_deals, winner_id, started_at, finished_at
FROM matches
WHERE id = ? LIMIT 1;

-- name: GetMatchParticipants :many
SELECT id, match_id, player_id, player_name, position, final_score, rank_pos, is_winner
FROM match_participants
WHERE match_id = ?
ORDER BY rank_pos ASC;

-- name: GetMatchDeals :many
SELECT id, match_id, deal_number, series_number, announcer, contract_id, north_score, east_score, south_score, west_score
FROM match_deals
WHERE match_id = ?
ORDER BY deal_number ASC;

-- name: ListMatchesByPlayer :many
SELECT m.id, m.mode, m.category, m.total_deals, m.winner_id, m.started_at, m.finished_at
FROM matches m
INNER JOIN match_participants mp ON m.id = mp.match_id
WHERE mp.player_id = ?
ORDER BY m.finished_at DESC
LIMIT ? OFFSET ?;
