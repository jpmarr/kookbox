ALTER TABLE artists ADD COLUMN name_key TEXT NOT NULL DEFAULT '';
ALTER TABLE albums ADD COLUMN title_key TEXT NOT NULL DEFAULT '';
ALTER TABLE albums ADD COLUMN art_path TEXT;

DROP INDEX artists_name;
DROP INDEX albums_identity;

CREATE INDEX tracks_source_live ON tracks (source, removed_at);

CREATE TABLE local_files (
    path TEXT PRIMARY KEY,
    track_id INTEGER NOT NULL UNIQUE REFERENCES tracks (id),
    size INTEGER NOT NULL,
    mtime_ns INTEGER NOT NULL,
    has_picture INTEGER NOT NULL DEFAULT 0,
    needs_probe INTEGER NOT NULL DEFAULT 0,
    scanned_at INTEGER NOT NULL
) STRICT;

CREATE INDEX local_files_needs_probe ON local_files (path) WHERE needs_probe = 1;
