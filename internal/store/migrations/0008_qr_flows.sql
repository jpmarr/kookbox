ALTER TABLE users ADD COLUMN avatar TEXT;

ALTER TABLE devices ADD COLUMN display_room_id INTEGER REFERENCES rooms (id) ON DELETE CASCADE;

ALTER TABLE devices ADD COLUMN paired_by TEXT REFERENCES users (id);

ALTER TABLE invites ADD COLUMN display INTEGER NOT NULL DEFAULT 0
    CHECK (display = 0 OR (bootstrap = 0 AND role = 'listener'));

CREATE TABLE room_join_settings (
    room_id INTEGER PRIMARY KEY REFERENCES rooms (id) ON DELETE CASCADE,
    mode TEXT NOT NULL CHECK (mode IN ('rotating', 'frozen', 'hidden')),
    approval INTEGER NOT NULL CHECK (approval IN (0, 1)),
    updated_by TEXT,
    updated_at INTEGER NOT NULL
) STRICT;

CREATE TABLE handoffs (
    id TEXT PRIMARY KEY,
    token_hash BLOB NOT NULL UNIQUE,
    user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    device_id TEXT NOT NULL REFERENCES devices (id) ON DELETE CASCADE,
    created_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL,
    used_at INTEGER
) STRICT;

CREATE INDEX handoffs_device ON handoffs (device_id);

CREATE TABLE display_pairings (
    id TEXT PRIMARY KEY,
    code_hash BLOB NOT NULL UNIQUE,
    poll_hash BLOB NOT NULL UNIQUE,
    room_id INTEGER REFERENCES rooms (id) ON DELETE CASCADE,
    approved_by TEXT REFERENCES users (id) ON DELETE CASCADE,
    created_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL,
    claimed_at INTEGER
) STRICT;

CREATE TABLE join_requests (
    room_id INTEGER NOT NULL REFERENCES rooms (id) ON DELETE CASCADE,
    user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    status TEXT NOT NULL CHECK (status IN ('pending', 'approved', 'denied', 'expired')),
    created_at INTEGER NOT NULL,
    decided_at INTEGER,
    decided_by TEXT,
    PRIMARY KEY (room_id, user_id)
) STRICT;

CREATE INDEX join_requests_user ON join_requests (user_id);

ALTER TABLE auth_events RENAME TO auth_events_old;

CREATE TABLE auth_events (
    id INTEGER PRIMARY KEY,
    kind TEXT NOT NULL CHECK (kind IN (
        'bootstrap_issued', 'invite_created', 'invite_revoked', 'invite_redeemed',
        'device_revoked', 'role_changed', 'member_removed', 'stream_key_rotated',
        'join_settings_changed', 'join_requested', 'join_approved', 'join_denied',
        'handoff_created', 'handoff_redeemed', 'display_paired'
    )),
    actor_id TEXT,
    target_id TEXT,
    room_id INTEGER,
    at INTEGER NOT NULL,
    data TEXT
) STRICT;

INSERT INTO auth_events (id, kind, actor_id, target_id, room_id, at, data)
SELECT id, kind, actor_id, target_id, room_id, at, data FROM auth_events_old;

DROP TABLE auth_events_old;

CREATE TRIGGER auth_events_no_update BEFORE UPDATE ON auth_events
BEGIN
    SELECT RAISE(ABORT, 'auth_events is append-only');
END;

CREATE TRIGGER auth_events_no_delete BEFORE DELETE ON auth_events
BEGIN
    SELECT RAISE(ABORT, 'auth_events is append-only');
END;
