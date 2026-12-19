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

-- name: Unfit :many
SELECT CAST(j.value AS INTEGER) AS track_id,
    CAST(EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id WHERE s.track_id = j.value AND g.seasonal = 1)
        AND NOT EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id WHERE s.track_id = j.value AND g.seasonal = 1
            AND g.name IN (SELECT value FROM json_each(CAST(@season_tags AS TEXT)))) AS INTEGER) AS out_of_season,
    CAST(EXISTS (SELECT 1 FROM room_filtered_tracks v WHERE v.room_id = @room_id AND v.track_id = j.value) AS INTEGER) AS filtered
FROM json_each(CAST(@tracks AS TEXT)) j;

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
