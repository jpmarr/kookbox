-- name: ListRoomEvents :many
SELECT e.id, e.name, e.priority, e.enabled, e.patch, e.fx, e.season_tags, e.season_share,
    e.starts_at, e.ends_at, e.start_md, e.end_md, CAST(COALESCE(p.managed, 0) AS INTEGER) AS managed
FROM room_events e LEFT JOIN room_packs p ON p.room_id = e.room_id AND p.pack = e.id
WHERE e.room_id = ? ORDER BY e.id;

-- name: UpsertRoomEvent :exec
INSERT INTO room_events (
    room_id, id, name, priority, enabled, patch, fx, season_tags, season_share,
    starts_at, ends_at, start_md, end_md, updated_at, updated_by
) VALUES (
    @room_id, @id, @name, @priority, @enabled, @patch, @fx, @season_tags, @season_share,
    @starts_at, @ends_at, @start_md, @end_md, @updated_at, @updated_by
)
ON CONFLICT (room_id, id) DO UPDATE SET
    name = excluded.name, priority = excluded.priority, enabled = excluded.enabled, patch = excluded.patch,
    fx = excluded.fx, season_tags = excluded.season_tags, season_share = excluded.season_share,
    starts_at = excluded.starts_at, ends_at = excluded.ends_at, start_md = excluded.start_md, end_md = excluded.end_md,
    updated_at = excluded.updated_at, updated_by = excluded.updated_by;

-- name: DeleteRoomEvent :execrows
DELETE FROM room_events WHERE room_id = ? AND id = ?;

-- name: OutOfSeason :many
SELECT DISTINCT s.track_id FROM track_tags s JOIN tags g ON g.id = s.tag_id
WHERE g.seasonal = 1 AND s.track_id IN (SELECT value FROM json_each(CAST(@tracks AS TEXT)))
    AND NOT EXISTS (SELECT 1 FROM track_tags x JOIN tags h ON h.id = x.tag_id WHERE x.track_id = s.track_id
        AND h.seasonal = 1 AND h.name IN (SELECT value FROM json_each(CAST(@season_tags AS TEXT))));

-- name: ListAllRoomEventTags :many
SELECT room_id, id, season_tags FROM room_events WHERE season_tags <> '[]';

-- name: SetRoomEventTags :exec
UPDATE room_events
SET season_tags = @season_tags,
    season_share = CASE WHEN @season_tags = '[]' THEN 0 ELSE season_share END
WHERE room_id = @room_id AND id = @id;

-- name: MarkPackInstalled :execrows
INSERT INTO room_packs (room_id, pack, installed_at) VALUES (?, ?, ?)
ON CONFLICT (room_id, pack) DO NOTHING;

-- name: InsertRoomEventIfAbsent :execrows
INSERT INTO room_events (
    room_id, id, name, priority, enabled, patch, fx, season_tags, season_share,
    starts_at, ends_at, start_md, end_md, updated_at, updated_by
) VALUES (
    @room_id, @id, @name, @priority, @enabled, @patch, @fx, @season_tags, @season_share,
    @starts_at, @ends_at, @start_md, @end_md, @updated_at, @updated_by
)
ON CONFLICT (room_id, id) DO NOTHING;

-- name: SetPackManaged :exec
UPDATE room_packs SET managed = ? WHERE room_id = ? AND pack = ?;
