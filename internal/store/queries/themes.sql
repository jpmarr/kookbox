-- name: GetRoomTheme :one
SELECT skin, tokens FROM room_themes WHERE room_id = ?;

-- name: UpsertRoomTheme :exec
INSERT INTO room_themes (room_id, skin, tokens, updated_at, updated_by)
VALUES (@room_id, @skin, @tokens, @updated_at, @updated_by)
ON CONFLICT (room_id) DO UPDATE SET
    skin = excluded.skin, tokens = excluded.tokens, updated_at = excluded.updated_at, updated_by = excluded.updated_by;
