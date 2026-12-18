CREATE TABLE room_events (
    room_id INTEGER NOT NULL REFERENCES rooms (id) ON DELETE CASCADE,
    id TEXT NOT NULL,
    name TEXT NOT NULL,
    priority INTEGER NOT NULL,
    enabled INTEGER NOT NULL,
    patch TEXT NOT NULL CHECK (json_valid(patch)),
    fx TEXT NOT NULL CHECK (json_valid(fx)),
    season_tags TEXT NOT NULL CHECK (json_valid(season_tags)),
    season_share INTEGER NOT NULL CHECK (season_share BETWEEN 0 AND 100),
    starts_at INTEGER,
    ends_at INTEGER,
    start_md INTEGER,
    end_md INTEGER,
    updated_at INTEGER NOT NULL,
    updated_by TEXT REFERENCES users (id) ON DELETE SET NULL,
    PRIMARY KEY (room_id, id),
    CHECK (
        (starts_at IS NOT NULL AND ends_at > starts_at AND start_md IS NULL AND end_md IS NULL)
        OR (starts_at IS NULL AND ends_at IS NULL
            AND start_md BETWEEN 101 AND 1231 AND end_md BETWEEN 101 AND 1231)
    )
) STRICT;

CREATE TABLE room_track_seasons (
    id INTEGER PRIMARY KEY,
    room_id INTEGER NOT NULL REFERENCES rooms (id) ON DELETE CASCADE,
    track_id INTEGER NOT NULL REFERENCES tracks (id) ON DELETE CASCADE,
    tag TEXT,
    start_md INTEGER,
    end_md INTEGER,
    CHECK ((start_md IS NULL) = (end_md IS NULL)),
    CHECK (tag IS NOT NULL OR start_md IS NOT NULL)
) STRICT;

CREATE INDEX room_track_seasons_track ON room_track_seasons (room_id, track_id);
