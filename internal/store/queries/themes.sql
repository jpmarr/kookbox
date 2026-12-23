-- name: GetRoomTheme :one
SELECT skin, tokens FROM room_themes WHERE room_id = ?;

-- name: UpsertRoomTheme :exec
INSERT INTO room_themes (room_id, skin, tokens, updated_at, updated_by)
VALUES (@room_id, @skin, @tokens, @updated_at, @updated_by)
ON CONFLICT (room_id) DO UPDATE SET
    skin = excluded.skin, tokens = excluded.tokens, updated_at = excluded.updated_at, updated_by = excluded.updated_by;

-- name: ListSavedThemes :many
SELECT name, skin, tokens FROM saved_themes ORDER BY name;

-- name: UpsertSavedTheme :exec
INSERT INTO saved_themes (name, skin, tokens) VALUES (@name, @skin, @tokens)
ON CONFLICT (name) DO UPDATE SET name = excluded.name, skin = excluded.skin, tokens = excluded.tokens;

-- name: RenameSavedTheme :execrows
UPDATE saved_themes SET name = @new_name WHERE name = @old_name;

-- name: DeleteSavedTheme :exec
DELETE FROM saved_themes WHERE name = ?;
