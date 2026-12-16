-- name: FillBag :exec
INSERT INTO shuffle_bag (room_id, track_id, cycle)
SELECT @room_id, t.id, @cycle FROM tracks t
WHERE t.autoplay = 1 AND t.removed_at IS NULL
ON CONFLICT (room_id, track_id) DO UPDATE SET cycle = excluded.cycle, drawn_at = NULL;

-- name: DrawRandomFromBag :one
SELECT track_id FROM shuffle_bag
WHERE room_id = ? AND drawn_at IS NULL
ORDER BY random()
LIMIT 1;

-- name: MarkDrawn :exec
UPDATE shuffle_bag SET drawn_at = ? WHERE room_id = ? AND track_id = ?;

-- name: CountUndrawn :one
SELECT count(*) FROM shuffle_bag WHERE room_id = ? AND drawn_at IS NULL;
