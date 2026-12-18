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

-- name: ClearTrackSeasons :exec
DELETE FROM room_track_seasons WHERE room_id = ? AND track_id = ?;

-- name: InsertTrackSeason :exec
INSERT INTO room_track_seasons (room_id, track_id, tag, start_md, end_md) VALUES (?, ?, ?, ?, ?);

-- name: ListTrackSeasons :many
SELECT tag, start_md, end_md FROM room_track_seasons WHERE room_id = ? AND track_id = ? ORDER BY id;

-- name: HasSeasonWindows :one
SELECT EXISTS (SELECT 1 FROM room_track_seasons WHERE room_id = ? AND start_md IS NOT NULL);

-- name: OutOfSeason :many
SELECT DISTINCT s.track_id FROM room_track_seasons s
WHERE s.room_id = @room_id AND s.track_id IN (SELECT value FROM json_each(CAST(@tracks AS TEXT)))
    AND NOT EXISTS (SELECT 1 FROM room_track_seasons x WHERE x.room_id = s.room_id AND x.track_id = s.track_id
        AND (x.tag IN (SELECT value FROM json_each(CAST(@season_tags AS TEXT)))
            OR (x.start_md <= x.end_md AND CAST(@today AS INTEGER) BETWEEN x.start_md AND x.end_md)
            OR (x.start_md > x.end_md AND (CAST(@today AS INTEGER) >= x.start_md OR CAST(@today AS INTEGER) <= x.end_md))));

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
