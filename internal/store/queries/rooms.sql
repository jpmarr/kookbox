-- name: CreateRoom :one
INSERT INTO rooms (slug, name, created_at) VALUES (?, ?, ?)
RETURNING *;

-- name: GetRoomBySlug :one
SELECT * FROM rooms WHERE slug = ?;

-- name: GetRoomSlug :one
SELECT slug FROM rooms WHERE id = ?;

-- name: ListRooms :many
SELECT * FROM rooms ORDER BY id;

-- name: GetRoomCycle :one
SELECT shuffle_cycle FROM rooms WHERE id = ?;

-- name: SetRoomCycle :exec
UPDATE rooms SET shuffle_cycle = @cycle WHERE id = @id;

-- name: GetRoomVolume :one
SELECT volume FROM rooms WHERE id = ?;

-- name: SetRoomVolume :exec
UPDATE rooms SET volume = @volume WHERE id = @id;
