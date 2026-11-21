-- name: GetPlayerStats :one
SELECT player_id, category, matches_played, matches_won, deals_played, total_points, best_score, updated_at
FROM player_statistics
WHERE player_id = ? AND category = ? LIMIT 1;

-- name: GetAllPlayerStats :many
SELECT player_id, category, matches_played, matches_won, deals_played, total_points, best_score, updated_at
FROM player_statistics
WHERE player_id = ?
ORDER BY category ASC;

-- name: UpsertPlayerStats :exec
INSERT INTO player_statistics (
    player_id, category, matches_played, matches_won, deals_played, total_points, best_score, updated_at
) VALUES (
    ?, ?, 1, ?, ?, ?, ?, ?
) ON DUPLICATE KEY UPDATE
    matches_played = matches_played + 1,
    matches_won = matches_won + VALUES(matches_won),
    deals_played = deals_played + VALUES(deals_played),
    total_points = total_points + VALUES(total_points),
    best_score = GREATEST(best_score, VALUES(best_score)),
    updated_at = VALUES(updated_at);
