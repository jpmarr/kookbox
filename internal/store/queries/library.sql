-- name: UpsertArtist :one
INSERT INTO artists (name, name_key, sort_name) VALUES (@name, @name_key, @sort_name)
ON CONFLICT (name_key) DO UPDATE SET sort_name = coalesce(excluded.sort_name, artists.sort_name)
RETURNING id;

-- name: UpsertAlbum :one
INSERT INTO albums (artist_id, title, title_key, year) VALUES (@artist_id, @title, @title_key, @year)
ON CONFLICT (ifnull(artist_id, 0), title_key) DO UPDATE SET year = coalesce(excluded.year, albums.year)
RETURNING id;

-- name: RenameArtist :exec
UPDATE artists SET name = @name, name_key = @name_key WHERE id = @id;

-- name: RenameAlbum :exec
UPDATE albums SET title = @title, title_key = @title_key WHERE id = @id;

-- name: UpsertTrack :one
INSERT INTO tracks (
    source, source_ref, title, artist_id, album_id, disc_no, track_no, duration_ms, year, isrc, added_at, updated_at
) VALUES (
    @source, @source_ref, @title, @artist_id, @album_id, @disc_no, @track_no, @duration_ms, @year, @isrc, @now, @now
)
ON CONFLICT (source, source_ref) DO UPDATE SET
    title = excluded.title,
    artist_id = excluded.artist_id,
    album_id = excluded.album_id,
    disc_no = excluded.disc_no,
    track_no = excluded.track_no,
    duration_ms = excluded.duration_ms,
    year = excluded.year,
    isrc = excluded.isrc,
    updated_at = excluded.updated_at,
    removed_at = NULL
RETURNING id;

-- name: UpsertPendingTrack :one
INSERT INTO tracks (
    source, source_ref, title, artist_id, album_id, disc_no, track_no, duration_ms, isrc, art_ref, autoplay, admitted,
    added_at, updated_at
) VALUES (
    @source, @source_ref, @title, @artist_id, @album_id, @disc_no, @track_no, @duration_ms, @isrc, @art_ref, 0, 0,
    @now, @now
)
ON CONFLICT (source, source_ref) DO UPDATE SET
    title = excluded.title,
    artist_id = excluded.artist_id,
    album_id = excluded.album_id,
    disc_no = excluded.disc_no,
    track_no = excluded.track_no,
    duration_ms = excluded.duration_ms,
    isrc = coalesce(excluded.isrc, isrc),
    art_ref = excluded.art_ref,
    updated_at = excluded.updated_at,
    removed_at = NULL
RETURNING id;

-- name: AdmitTrack :exec
UPDATE tracks SET admitted = 1, added_by = @added_by, autoplay = @autoplay, added_at = @now
WHERE id = @id AND admitted = 0;

-- name: GetTrackIDBySourceRef :one
SELECT id FROM tracks WHERE source = @source AND source_ref = @source_ref;

-- name: GetTrack :one
SELECT * FROM tracks WHERE id = ?;

-- name: RemoveTrack :exec
UPDATE tracks SET updated_at = @now, removed_at = @now WHERE id = @id AND removed_at IS NULL;


-- name: GetTrackView :one
SELECT t.id, t.source, t.source_ref, t.title, t.artist_id, t.album_id, t.disc_no, t.track_no, t.duration_ms, t.year,
    t.isrc, t.removed_at, t.admitted, t.art_ref,
    ar.name AS artist_name, al.title AS album_title, al.art_path AS album_art_path, al.art_rev AS album_art_rev
FROM tracks t
LEFT JOIN artists ar ON ar.id = t.artist_id
LEFT JOIN albums al ON al.id = t.album_id
WHERE t.id = ?;

-- name: ListAlbumTrackViews :many
SELECT t.id, t.source, t.source_ref, t.title, t.artist_id, t.album_id, t.duration_ms, t.isrc, t.art_ref,
    ar.name AS artist_name, al.title AS album_title, al.art_path AS album_art_path, al.art_rev AS album_art_rev
FROM tracks t
LEFT JOIN artists ar ON ar.id = t.artist_id
LEFT JOIN albums al ON al.id = t.album_id
WHERE t.album_id = @album_id AND t.source = @source AND t.removed_at IS NULL AND t.admitted = 1
ORDER BY ifnull(t.disc_no, 0), ifnull(t.track_no, 0), t.title, t.id;

-- name: SetAlbumArt :execrows
UPDATE albums SET art_path = @art_path, art_rev = @art_rev
WHERE id = @id AND (art_path IS NOT @art_path OR art_rev IS NOT @art_rev);

-- name: GetAlbumArt :one
SELECT art_path, art_rev FROM albums WHERE id = ?;

-- name: SetTrackArt :execrows
UPDATE tracks SET art_ref = @art_ref WHERE id = @id AND art_ref IS NULL AND removed_at IS NULL;

-- name: SetTrackArtByRef :execrows
UPDATE tracks SET art_ref = @art_ref
WHERE source = @source AND source_ref = @source_ref AND art_ref IS NULL AND removed_at IS NULL;

-- name: ListQueuedTracksMissingArt :many
SELECT t.id, t.source, t.source_ref, q.room_id
FROM tracks t
JOIN queue_entries q ON q.track_id = t.id
WHERE t.source != 'local' AND t.art_ref IS NULL AND t.removed_at IS NULL
ORDER BY q.position, t.id;
