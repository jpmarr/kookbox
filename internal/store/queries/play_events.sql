-- name: AppendPlayEvent :one
INSERT INTO play_events (room_id, track_id, user_id, subject_user_id, entry_id, kind, at, data)
VALUES (?, ?, ?, ?, ?, ?, ?, ?)
RETURNING id;

-- name: ListPlayEvents :many
SELECT * FROM play_events
WHERE room_id = @room_id AND at >= @since
ORDER BY at, id
LIMIT @lim;
