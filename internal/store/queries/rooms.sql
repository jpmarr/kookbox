-- name: CreateRoom :one
INSERT INTO rooms (slug, name, created_at) VALUES (?, ?, ?)
RETURNING *;

-- name: GetRoomBySlug :one
SELECT * FROM rooms WHERE slug = ?;

-- name: ListRooms :many
SELECT * FROM rooms ORDER BY id;
