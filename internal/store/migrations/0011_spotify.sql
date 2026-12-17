CREATE TABLE spotify_account (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    generation INTEGER NOT NULL DEFAULT 0,
    refresh_token BLOB,
    scope TEXT NOT NULL DEFAULT '',
    linked_by TEXT REFERENCES users (id) ON DELETE SET NULL,
    consented_at INTEGER,
    relink_needed INTEGER NOT NULL DEFAULT 0,
    quota_until INTEGER NOT NULL DEFAULT 0,
    terms_ack TEXT NOT NULL DEFAULT ''
) STRICT;

INSERT INTO spotify_account (id) VALUES (1);

CREATE TABLE spotify_oauth_pending (
    state TEXT PRIMARY KEY,
    verifier BLOB NOT NULL,
    user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    device_id TEXT NOT NULL REFERENCES devices (id) ON DELETE CASCADE,
    generation INTEGER NOT NULL,
    created_at INTEGER NOT NULL
) STRICT;

CREATE TABLE room_spotify (
    room_id INTEGER PRIMARY KEY REFERENCES rooms (id) ON DELETE CASCADE,
    device_id TEXT NOT NULL DEFAULT '',
    device_name TEXT NOT NULL DEFAULT '',
    enabled INTEGER NOT NULL DEFAULT 0,
    venue_use INTEGER NOT NULL DEFAULT 0
) STRICT;

CREATE UNIQUE INDEX room_spotify_one_enabled ON room_spotify (enabled) WHERE enabled = 1;
