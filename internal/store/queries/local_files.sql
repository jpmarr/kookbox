-- name: ListLocalFilesInRange :many
SELECT path, track_id, size, mtime_ns FROM local_files WHERE path > @lo AND path < @hi;

-- name: UpsertLocalFile :exec
INSERT INTO local_files (path, track_id, size, mtime_ns, has_picture, needs_probe, scanned_at)
VALUES (@path, @track_id, @size, @mtime_ns, @has_picture, @needs_probe, @scanned_at)
ON CONFLICT (path) DO UPDATE SET
    track_id = excluded.track_id,
    size = excluded.size,
    mtime_ns = excluded.mtime_ns,
    has_picture = excluded.has_picture,
    needs_probe = excluded.needs_probe,
    scanned_at = excluded.scanned_at;

-- name: DeleteLocalFile :exec
DELETE FROM local_files WHERE path = ?;

-- name: GetLocalFile :one
SELECT path, track_id, size, mtime_ns, has_picture, needs_probe FROM local_files WHERE path = ?;

-- name: ListProbeQueue :many
SELECT path, track_id, size, mtime_ns FROM local_files WHERE needs_probe = 1 AND path > @after ORDER BY path LIMIT @lim;

-- name: SetProbedDuration :execrows
UPDATE tracks SET duration_ms = @duration_ms
WHERE removed_at IS NULL AND id = (
    SELECT track_id FROM local_files
    WHERE path = @path AND size = @size AND mtime_ns = @mtime_ns AND needs_probe = 1
);

-- name: ClearNeedsProbe :exec
UPDATE local_files SET needs_probe = 0 WHERE path = @path AND size = @size AND mtime_ns = @mtime_ns;

-- name: ListAlbumFiles :many
SELECT lf.path, lf.has_picture, lf.size, lf.mtime_ns
FROM tracks t
JOIN local_files lf ON lf.track_id = t.id
WHERE t.album_id = ? AND t.removed_at IS NULL
ORDER BY ifnull(t.disc_no, 0), ifnull(t.track_no, 0), lf.path;

-- name: ListAlbumsInRange :many
SELECT DISTINCT t.album_id
FROM local_files lf
JOIN tracks t ON t.id = lf.track_id
WHERE lf.path > @lo AND lf.path < @hi AND t.album_id IS NOT NULL AND t.removed_at IS NULL;

-- name: ListLocalFilePaths :many
SELECT path FROM local_files ORDER BY path;

-- name: HasLocalFiles :one
SELECT EXISTS (SELECT 1 FROM local_files);
