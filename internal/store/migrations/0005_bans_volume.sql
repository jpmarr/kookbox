ALTER TABLE rooms ADD COLUMN volume INTEGER NOT NULL DEFAULT 50 CHECK (volume BETWEEN 0 AND 100);

CREATE TABLE bans (
    id INTEGER PRIMARY KEY,
    room_id INTEGER NOT NULL REFERENCES rooms (id) ON DELETE CASCADE,
    user_id TEXT,
    track_id INTEGER REFERENCES tracks (id) ON DELETE CASCADE,
    until INTEGER,
    by_user_id TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    CHECK ((user_id IS NULL) <> (track_id IS NULL))
) STRICT;

CREATE UNIQUE INDEX bans_user ON bans (room_id, user_id) WHERE user_id IS NOT NULL;
CREATE UNIQUE INDEX bans_track ON bans (room_id, track_id) WHERE track_id IS NOT NULL;
