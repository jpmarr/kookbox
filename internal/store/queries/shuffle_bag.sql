-- name: FillBag :exec
INSERT INTO shuffle_bag (room_id, track_id, cycle)
SELECT @room_id, t.id, @cycle FROM tracks t
WHERE t.autoplay = 1 AND t.removed_at IS NULL
    AND (CAST(@sources AS TEXT) = '[]' OR t.source IN (SELECT value FROM json_each(CAST(@sources AS TEXT))))
ON CONFLICT (room_id, track_id) DO UPDATE SET cycle = excluded.cycle, drawn_at = NULL
WHERE shuffle_bag.cycle <> excluded.cycle AND shuffle_bag.reserved_entry_id IS NULL;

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
WHERE b.room_id = @room_id AND b.drawn_at IS NULL AND b.cycle = @cycle AND b.reserved_entry_id IS NULL
    AND NOT EXISTS (SELECT 1 FROM queue_entries q WHERE q.room_id = b.room_id AND q.track_id = b.track_id)
    AND (t.isrc IS NULL OR t.isrc NOT IN (SELECT u.isrc FROM tracks u WHERE u.isrc IS NOT NULL
        AND u.id IN (SELECT q.track_id FROM queue_entries q WHERE q.room_id = @room_id)))
    AND t.autoplay = 1 AND t.removed_at IS NULL
    AND (CAST(@sources AS TEXT) = '[]' OR t.source IN (SELECT value FROM json_each(CAST(@sources AS TEXT))))
    AND t.source NOT IN (SELECT value FROM json_each(CAST(@skip_sources AS TEXT)))
    AND NOT EXISTS (SELECT 1 FROM bans x WHERE x.room_id = b.room_id AND x.track_id = b.track_id
        AND (x.until IS NULL OR x.until > CAST(@now AS INTEGER)))
    AND (NOT EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id WHERE s.track_id = b.track_id AND g.seasonal = 1)
        OR EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id WHERE s.track_id = b.track_id AND g.seasonal = 1
            AND g.name IN (SELECT value FROM json_each(CAST(@season_tags AS TEXT)))))
    AND (CAST(@only_tags AS TEXT) = '[]' OR EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id
        WHERE s.track_id = b.track_id AND g.name IN (SELECT value FROM json_each(CAST(@only_tags AS TEXT)))))
    AND (CAST(@never_tags AS TEXT) = '[]' OR NOT EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id
        WHERE s.track_id = b.track_id AND g.name IN (SELECT value FROM json_each(CAST(@never_tags AS TEXT)))));

-- name: DrawFiller :one
SELECT b.track_id FROM shuffle_bag b
JOIN tracks t ON t.id = b.track_id
WHERE b.room_id = @room_id AND b.cycle = @cycle AND b.drawn_at IS NULL AND b.reserved_entry_id IS NULL
    AND t.autoplay = 1 AND t.removed_at IS NULL
    AND (CAST(@sources AS TEXT) = '[]' OR t.source IN (SELECT value FROM json_each(CAST(@sources AS TEXT))))
    AND t.source NOT IN (SELECT value FROM json_each(CAST(@skip_sources AS TEXT)))
    AND NOT EXISTS (SELECT 1 FROM queue_entries q WHERE q.room_id = b.room_id AND q.track_id = b.track_id)
    AND (t.isrc IS NULL OR t.isrc NOT IN (SELECT u.isrc FROM tracks u WHERE u.isrc IS NOT NULL
        AND u.id IN (SELECT q.track_id FROM queue_entries q WHERE q.room_id = @room_id
            UNION SELECT value FROM json_each(CAST(@exclude_tracks AS TEXT)))))
    AND (CAST(@exclude_artist AS INTEGER) = 0 OR t.artist_id IS NOT @exclude_artist)
    AND b.track_id NOT IN (SELECT value FROM json_each(CAST(@exclude_tracks AS TEXT)))
    AND NOT EXISTS (SELECT 1 FROM bans x WHERE x.room_id = b.room_id AND x.track_id = b.track_id
        AND (x.until IS NULL OR x.until > CAST(@now AS INTEGER)))
    AND (NOT EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id WHERE s.track_id = b.track_id AND g.seasonal = 1)
        OR EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id WHERE s.track_id = b.track_id AND g.seasonal = 1
            AND g.name IN (SELECT value FROM json_each(CAST(@season_tags AS TEXT)))))
    AND (CAST(@boost_tags AS TEXT) = '[]' OR EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id
        WHERE s.track_id = b.track_id AND g.name IN (SELECT value FROM json_each(CAST(@boost_tags AS TEXT)))))
    AND (CAST(@only_tags AS TEXT) = '[]' OR EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id
        WHERE s.track_id = b.track_id AND g.name IN (SELECT value FROM json_each(CAST(@only_tags AS TEXT)))))
    AND (CAST(@never_tags AS TEXT) = '[]' OR NOT EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id
        WHERE s.track_id = b.track_id AND g.name IN (SELECT value FROM json_each(CAST(@never_tags AS TEXT)))))
-- Weighted shuffle: key -ln(u)/w, w = avg stars (unrated 2) / (1 + times voted off here).
ORDER BY -ln(((random() & 1073741823) + 1.0) / 1073741825.0)
    * (1 + (SELECT count(*) FROM play_events e WHERE e.room_id = b.room_id AND e.track_id = b.track_id AND e.kind = 'voted_off'))
    / coalesce((SELECT avg(r.stars) FROM ratings r WHERE r.track_id = b.track_id), 2.0)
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
WHERE b.room_id = @room_id AND b.cycle = @cycle AND b.reserved_entry_id IS NULL
    AND NOT EXISTS (SELECT 1 FROM queue_entries q WHERE q.room_id = b.room_id AND q.track_id = b.track_id)
    AND (t.isrc IS NULL OR t.isrc NOT IN (SELECT u.isrc FROM tracks u WHERE u.isrc IS NOT NULL
        AND u.id IN (SELECT q.track_id FROM queue_entries q WHERE q.room_id = @room_id)))
    AND t.autoplay = 1 AND t.removed_at IS NULL
    AND (CAST(@sources AS TEXT) = '[]' OR t.source IN (SELECT value FROM json_each(CAST(@sources AS TEXT))))
    AND t.source NOT IN (SELECT value FROM json_each(CAST(@skip_sources AS TEXT)))
    AND NOT EXISTS (SELECT 1 FROM bans x WHERE x.room_id = b.room_id AND x.track_id = b.track_id
        AND (x.until IS NULL OR x.until > CAST(@now AS INTEGER)))
    AND (NOT EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id WHERE s.track_id = b.track_id AND g.seasonal = 1)
        OR EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id WHERE s.track_id = b.track_id AND g.seasonal = 1
            AND g.name IN (SELECT value FROM json_each(CAST(@season_tags AS TEXT)))))
    AND (CAST(@only_tags AS TEXT) = '[]' OR EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id
        WHERE s.track_id = b.track_id AND g.name IN (SELECT value FROM json_each(CAST(@only_tags AS TEXT)))))
    AND (CAST(@never_tags AS TEXT) = '[]' OR NOT EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id
        WHERE s.track_id = b.track_id AND g.name IN (SELECT value FROM json_each(CAST(@never_tags AS TEXT)))));

-- name: AddToBag :exec
INSERT INTO shuffle_bag (room_id, track_id, cycle)
SELECT @room_id, t.id, @cycle FROM tracks t
WHERE t.id = @track_id AND t.autoplay = 1 AND t.admitted = 1 AND t.removed_at IS NULL
ON CONFLICT (room_id, track_id) DO UPDATE SET cycle = excluded.cycle, drawn_at = NULL
WHERE shuffle_bag.cycle <> excluded.cycle AND shuffle_bag.reserved_entry_id IS NULL;

-- name: ReleaseCarried :exec
UPDATE shuffle_bag SET cycle = @cycle, drawn_at = NULL
WHERE room_id = @room_id AND cycle < @cycle AND reserved_entry_id IS NULL
    AND track_id IN (SELECT id FROM tracks WHERE autoplay = 1 AND removed_at IS NULL);
