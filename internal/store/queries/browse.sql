-- name: ListArtistsForSource :many
WITH live AS (
    SELECT DISTINCT CASE WHEN t.album_id IS NULL THEN t.artist_id ELSE al.artist_id END AS artist_id
    FROM tracks t
    LEFT JOIN albums al ON al.id = t.album_id
    WHERE t.source = @source AND t.removed_at IS NULL
)
SELECT ar.id, ar.name
FROM artists ar
JOIN live ON live.artist_id = ar.id
ORDER BY ar.name_key, ar.id
LIMIT @lim OFFSET @off;

-- name: HasUnknownArtist :one
SELECT EXISTS (
    SELECT 1 FROM tracks t LEFT JOIN albums al ON al.id = t.album_id
    WHERE t.source = @source AND t.removed_at IS NULL
        AND ((t.album_id IS NOT NULL AND al.artist_id IS NULL) OR (t.album_id IS NULL AND t.artist_id IS NULL))
);

-- name: ListAlbumsForArtist :many
SELECT al.id, al.title, al.year
FROM albums al
WHERE ifnull(al.artist_id, 0) = @artist_id AND EXISTS (
    SELECT 1 FROM tracks t WHERE t.album_id = al.id AND t.source = @source AND t.removed_at IS NULL
)
ORDER BY al.title_key, al.id
LIMIT @lim OFFSET @off;

-- name: HasLooseTracks :one
SELECT EXISTS (
    SELECT 1 FROM tracks t
    WHERE t.album_id IS NULL AND ifnull(t.artist_id, 0) = @artist_id AND t.source = @source AND t.removed_at IS NULL
);

-- name: ListTracksForAlbum :many
SELECT t.id, t.source_ref, t.title, t.disc_no, t.track_no, t.duration_ms, ar.name AS artist_name
FROM tracks t
LEFT JOIN artists ar ON ar.id = t.artist_id
WHERE t.album_id = @album_id AND t.source = @source AND t.removed_at IS NULL
ORDER BY ifnull(t.disc_no, 0), ifnull(t.track_no, 0), t.title, t.id
LIMIT @lim OFFSET @off;

-- name: ListLooseTracks :many
SELECT t.id, t.source_ref, t.title, t.disc_no, t.track_no, t.duration_ms, ar.name AS artist_name
FROM tracks t
LEFT JOIN artists ar ON ar.id = t.artist_id
WHERE t.album_id IS NULL AND ifnull(t.artist_id, 0) = @artist_id AND t.source = @source AND t.removed_at IS NULL
ORDER BY t.title, t.id
LIMIT @lim OFFSET @off;
