-- name: FillBag :exec
INSERT INTO shuffle_bag (room_id, track_id, cycle)
SELECT @room_id, t.id, @cycle FROM tracks t
WHERE t.autoplay = 1 AND t.removed_at IS NULL
    AND (CAST(@sources AS TEXT) = '[]' OR t.source IN (SELECT value FROM json_each(CAST(@sources AS TEXT))))
ON CONFLICT (room_id, track_id) DO UPDATE SET cycle = excluded.cycle, drawn_at = NULL
WHERE shuffle_bag.cycle <> excluded.cycle;

-- name: DrawRandomFromBag :one
SELECT b.track_id FROM shuffle_bag b
JOIN tracks t ON t.id = b.track_id
WHERE b.room_id = @room_id AND b.drawn_at IS NULL AND b.cycle = @cycle
    AND t.autoplay = 1 AND t.removed_at IS NULL
    AND (CAST(@sources AS TEXT) = '[]' OR t.source IN (SELECT value FROM json_each(CAST(@sources AS TEXT))))
ORDER BY random()
LIMIT 1;

-- name: MarkDrawn :exec
UPDATE shuffle_bag SET drawn_at = ? WHERE room_id = ? AND track_id = ?;

-- name: CountUndrawn :one
SELECT count(*) FROM shuffle_bag b
JOIN tracks t ON t.id = b.track_id
WHERE b.room_id = @room_id AND b.drawn_at IS NULL AND b.cycle = @cycle
    AND t.autoplay = 1 AND t.removed_at IS NULL
    AND (CAST(@sources AS TEXT) = '[]' OR t.source IN (SELECT value FROM json_each(CAST(@sources AS TEXT))))
    AND t.source NOT IN (SELECT value FROM json_each(CAST(@skip_sources AS TEXT)))
    AND NOT EXISTS (SELECT 1 FROM bans x WHERE x.room_id = b.room_id AND x.track_id = b.track_id
        AND (x.until IS NULL OR x.until > CAST(@now AS INTEGER)))
    AND (NOT EXISTS (SELECT 1 FROM room_track_seasons s WHERE s.room_id = b.room_id AND s.track_id = b.track_id)
        OR EXISTS (SELECT 1 FROM room_track_seasons s WHERE s.room_id = b.room_id AND s.track_id = b.track_id
            AND (s.tag IN (SELECT value FROM json_each(CAST(@season_tags AS TEXT)))
                OR (s.start_md <= s.end_md AND CAST(@today AS INTEGER) BETWEEN s.start_md AND s.end_md)
                OR (s.start_md > s.end_md AND (CAST(@today AS INTEGER) >= s.start_md OR CAST(@today AS INTEGER) <= s.end_md)))));

-- name: DrawFiller :one
SELECT b.track_id FROM shuffle_bag b
JOIN tracks t ON t.id = b.track_id
WHERE b.room_id = @room_id AND b.cycle = @cycle AND b.drawn_at IS NULL AND b.reserved_entry_id IS NULL
    AND t.autoplay = 1 AND t.removed_at IS NULL
    AND (CAST(@sources AS TEXT) = '[]' OR t.source IN (SELECT value FROM json_each(CAST(@sources AS TEXT))))
    AND t.source NOT IN (SELECT value FROM json_each(CAST(@skip_sources AS TEXT)))
    AND NOT EXISTS (SELECT 1 FROM queue_entries q WHERE q.room_id = b.room_id AND q.track_id = b.track_id)
    AND (CAST(@exclude_artist AS INTEGER) = 0 OR t.artist_id IS NOT @exclude_artist)
    AND b.track_id NOT IN (SELECT value FROM json_each(CAST(@exclude_tracks AS TEXT)))
    AND NOT EXISTS (SELECT 1 FROM bans x WHERE x.room_id = b.room_id AND x.track_id = b.track_id
        AND (x.until IS NULL OR x.until > CAST(@now AS INTEGER)))
    AND (NOT EXISTS (SELECT 1 FROM room_track_seasons s WHERE s.room_id = b.room_id AND s.track_id = b.track_id)
        OR EXISTS (SELECT 1 FROM room_track_seasons s WHERE s.room_id = b.room_id AND s.track_id = b.track_id
            AND (s.tag IN (SELECT value FROM json_each(CAST(@season_tags AS TEXT)))
                OR (s.start_md <= s.end_md AND CAST(@today AS INTEGER) BETWEEN s.start_md AND s.end_md)
                OR (s.start_md > s.end_md AND (CAST(@today AS INTEGER) >= s.start_md OR CAST(@today AS INTEGER) <= s.end_md)))))
    AND (CAST(@only_tags AS TEXT) = '[]' OR EXISTS (SELECT 1 FROM room_track_seasons s
        WHERE s.room_id = b.room_id AND s.track_id = b.track_id
            AND s.tag IN (SELECT value FROM json_each(CAST(@only_tags AS TEXT)))))
ORDER BY random()
LIMIT 1;

-- name: MarkPlayed :exec
UPDATE shuffle_bag SET drawn_at = @at, reserved_entry_id = NULL WHERE room_id = @room_id AND track_id = @track_id;

-- name: ReserveTrack :exec
UPDATE shuffle_bag SET reserved_entry_id = @entry_id WHERE room_id = @room_id AND track_id = @track_id;

-- name: ReleaseReservation :exec
UPDATE shuffle_bag SET reserved_entry_id = NULL WHERE room_id = @room_id AND reserved_entry_id = @entry_id;

-- name: ReleaseOrphanReservations :exec
UPDATE shuffle_bag SET reserved_entry_id = NULL
WHERE shuffle_bag.room_id = @room_id AND reserved_entry_id IS NOT NULL
    AND NOT EXISTS (SELECT 1 FROM queue_entries q WHERE q.id = shuffle_bag.reserved_entry_id);

-- name: CountBag :one
SELECT count(*) FROM shuffle_bag b
JOIN tracks t ON t.id = b.track_id
WHERE b.room_id = @room_id AND b.cycle = @cycle
    AND t.autoplay = 1 AND t.removed_at IS NULL
    AND (CAST(@sources AS TEXT) = '[]' OR t.source IN (SELECT value FROM json_each(CAST(@sources AS TEXT))))
    AND t.source NOT IN (SELECT value FROM json_each(CAST(@skip_sources AS TEXT)))
    AND NOT EXISTS (SELECT 1 FROM bans x WHERE x.room_id = b.room_id AND x.track_id = b.track_id
        AND (x.until IS NULL OR x.until > CAST(@now AS INTEGER)))
    AND (NOT EXISTS (SELECT 1 FROM room_track_seasons s WHERE s.room_id = b.room_id AND s.track_id = b.track_id)
        OR EXISTS (SELECT 1 FROM room_track_seasons s WHERE s.room_id = b.room_id AND s.track_id = b.track_id
            AND (s.tag IN (SELECT value FROM json_each(CAST(@season_tags AS TEXT)))
                OR (s.start_md <= s.end_md AND CAST(@today AS INTEGER) BETWEEN s.start_md AND s.end_md)
                OR (s.start_md > s.end_md AND (CAST(@today AS INTEGER) >= s.start_md OR CAST(@today AS INTEGER) <= s.end_md)))));

-- name: AddToBag :exec
INSERT INTO shuffle_bag (room_id, track_id, cycle)
SELECT @room_id, t.id, @cycle FROM tracks t
WHERE t.id = @track_id AND t.autoplay = 1 AND t.admitted = 1 AND t.removed_at IS NULL
ON CONFLICT (room_id, track_id) DO UPDATE SET cycle = excluded.cycle, drawn_at = NULL
WHERE shuffle_bag.cycle <> excluded.cycle;
