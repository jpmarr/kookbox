-- name: AppendQueueEntry :one
INSERT INTO queue_entries (room_id, position, track_id, kind, requested_by, dedication, dedicated_to, locked, created_at)
SELECT
    @room_id,
    (SELECT ifnull(max(position), 0) + 1 FROM queue_entries WHERE room_id = @room_id),
    t.id, @kind, @requested_by, @dedication, @dedicated_to, @locked, @created_at
FROM tracks t
WHERE t.id = @track_id AND t.removed_at IS NULL
RETURNING *;

-- name: ListQueue :many
SELECT q.* FROM queue_entries q
JOIN tracks t ON t.id = q.track_id
WHERE q.room_id = ? AND t.removed_at IS NULL
ORDER BY q.position;

-- name: DeleteQueueEntry :exec
DELETE FROM queue_entries WHERE id = ?;

-- name: ListQueueView :many
SELECT q.id, q.track_id, q.kind, q.requested_by, q.dedication, q.dedicated_to, q.locked, q.non_autoplay, q.created_at,
    t.source, t.source_ref, t.title, t.artist_id, t.album_id, t.duration_ms, t.isrc, t.removed_at, t.art_ref,
    ar.name AS artist_name, al.title AS album_title, al.art_path AS album_art_path, al.art_rev AS album_art_rev
FROM queue_entries q
JOIN tracks t ON t.id = q.track_id
LEFT JOIN artists ar ON ar.id = t.artist_id
LEFT JOIN albums al ON al.id = t.album_id
WHERE q.room_id = ?
ORDER BY q.position;

-- name: InsertQueueEntry :one
INSERT INTO queue_entries (room_id, position, track_id, kind, requested_by, dedication, dedicated_to, locked, non_autoplay, created_at)
SELECT @room_id, @position, t.id, @kind, @requested_by, @dedication, @dedicated_to, @locked, @non_autoplay, @created_at
FROM tracks t
WHERE t.id = @track_id AND t.removed_at IS NULL
RETURNING id;

-- name: ParkQueuePositions :exec
UPDATE queue_entries SET position = -position WHERE room_id = ? AND position > 0;

-- name: SetQueuePosition :exec
UPDATE queue_entries SET position = @position WHERE id = @id;

-- name: ListGoneQueueEntries :many
SELECT q.id FROM queue_entries q
JOIN tracks t ON t.id = q.track_id
WHERE q.room_id = @room_id AND (t.removed_at IS NOT NULL
    OR (CAST(@sources AS TEXT) <> '[]' AND t.source NOT IN (SELECT value FROM json_each(CAST(@sources AS TEXT)))));

-- name: MakeRequest :execrows
UPDATE queue_entries
SET kind = 'request', requested_by = @requested_by, dedication = @dedication, dedicated_to = @dedicated_to, locked = @locked,
    non_autoplay = @non_autoplay, created_at = @created_at
WHERE queue_entries.id = @id AND EXISTS (SELECT 1 FROM tracks t WHERE t.id = queue_entries.track_id AND t.removed_at IS NULL);

-- name: ClearDedication :execrows
UPDATE queue_entries SET dedication = NULL, dedicated_to = NULL WHERE room_id = @room_id AND id = @id;
