-- name: ListRoomTagFilter :many
SELECT g.name, f.exclude FROM room_tag_filters f JOIN tags g ON g.id = f.tag_id
WHERE f.room_id = ? ORDER BY g.name;

-- name: ClearRoomTagFilter :exec
DELETE FROM room_tag_filters WHERE room_id = ?;

-- name: AddRoomTagFilter :execrows
INSERT INTO room_tag_filters (room_id, tag_id, exclude)
SELECT @room_id, g.id, @exclude FROM tags g WHERE g.name = @name;

-- name: CountRoomFilterMatches :one
SELECT count(*) FROM tracks t
WHERE t.autoplay = 1 AND t.admitted = 1 AND t.removed_at IS NULL
    AND (CAST(@sources AS TEXT) = '[]' OR t.source IN (SELECT value FROM json_each(CAST(@sources AS TEXT))))
    AND t.source NOT IN (SELECT value FROM json_each(CAST(@skip_sources AS TEXT)))
    AND NOT EXISTS (SELECT 1 FROM bans x WHERE x.room_id = @room_id AND x.track_id = t.id
        AND (x.until IS NULL OR x.until > CAST(@now AS INTEGER)))
    AND (NOT EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id WHERE s.track_id = t.id AND g.seasonal = 1)
        OR EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id WHERE s.track_id = t.id AND g.seasonal = 1
            AND g.name IN (SELECT value FROM json_each(CAST(@season_tags AS TEXT)))))
    AND (CAST(@only_tags AS TEXT) = '[]' OR EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id
        WHERE s.track_id = t.id AND g.name IN (SELECT value FROM json_each(CAST(@only_tags AS TEXT)))))
    AND (CAST(@never_tags AS TEXT) = '[]' OR NOT EXISTS (SELECT 1 FROM track_tags s JOIN tags g ON g.id = s.tag_id
        WHERE s.track_id = t.id AND g.name IN (SELECT value FROM json_each(CAST(@never_tags AS TEXT)))));
