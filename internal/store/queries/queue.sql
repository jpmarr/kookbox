-- name: AppendQueueEntry :one
INSERT INTO queue_entries (room_id, position, track_id, kind, requested_by, dedication, locked, created_at)
VALUES (
    @room_id,
    (SELECT ifnull(max(position), 0) + 1 FROM queue_entries WHERE room_id = @room_id),
    @track_id, @kind, @requested_by, @dedication, @locked, @created_at
)
RETURNING *;

-- name: ListQueue :many
SELECT * FROM queue_entries WHERE room_id = ? ORDER BY position;

-- name: DeleteQueueEntry :exec
DELETE FROM queue_entries WHERE id = ?;
