-- name: CreateUser :exec
INSERT INTO users (id, username, password_hash, created_at)
VALUES (?, ?, ?, ?);

-- name: GetUserByID :one
SELECT id, username, password_hash, created_at
FROM users
WHERE id = ? LIMIT 1;

-- name: GetUserByUsername :one
SELECT id, username, password_hash, created_at
FROM users
WHERE username = ? LIMIT 1;
