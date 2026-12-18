CREATE TABLE ratings (
    user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    track_id INTEGER NOT NULL REFERENCES tracks (id) ON DELETE CASCADE,
    stars INTEGER NOT NULL CHECK (stars BETWEEN 1 AND 3),
    rated_at INTEGER NOT NULL,
    PRIMARY KEY (user_id, track_id)
) STRICT, WITHOUT ROWID;

CREATE INDEX ratings_track ON ratings (track_id);

ALTER TABLE users ADD COLUMN public_ratings INTEGER NOT NULL DEFAULT 0 CHECK (public_ratings IN (0, 1));
