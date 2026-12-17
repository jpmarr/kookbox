ALTER TABLE tracks ADD COLUMN added_by TEXT REFERENCES users (id) ON DELETE SET NULL;
ALTER TABLE tracks ADD COLUMN admitted INTEGER NOT NULL DEFAULT 1;

CREATE INDEX tracks_added ON tracks (added_at) WHERE removed_at IS NULL AND admitted = 1;
CREATE INDEX tracks_isrc ON tracks (isrc) WHERE isrc IS NOT NULL;
