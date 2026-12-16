-- name: UpsertArtist :one
INSERT INTO artists (name, sort_name) VALUES (?, ?)
ON CONFLICT (name COLLATE NOCASE) DO UPDATE SET sort_name = coalesce(excluded.sort_name, artists.sort_name)
RETURNING id;

-- name: UpsertAlbum :one
INSERT INTO albums (artist_id, title, year) VALUES (?, ?, ?)
ON CONFLICT (ifnull(artist_id, 0), title COLLATE NOCASE) DO UPDATE SET year = coalesce(excluded.year, albums.year)
RETURNING id;

-- name: RenameArtist :exec
UPDATE artists SET name = ? WHERE id = ?;

-- name: RenameAlbum :exec
UPDATE albums SET title = ? WHERE id = ?;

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

-- name: GetTrack :one
SELECT * FROM tracks WHERE id = ?;

-- name: RemoveTrack :exec
UPDATE tracks SET updated_at = @now, removed_at = @now WHERE id = @id AND removed_at IS NULL;

