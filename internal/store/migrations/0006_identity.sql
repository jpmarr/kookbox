CREATE TABLE users (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    server_owner INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL
) STRICT;

CREATE TABLE devices (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    token_hash BLOB NOT NULL UNIQUE,
    label TEXT NOT NULL,
    dev INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    last_seen_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL,
    revoked_at INTEGER
) STRICT;

CREATE INDEX devices_user ON devices (user_id);

CREATE TABLE memberships (
    room_id INTEGER NOT NULL REFERENCES rooms (id) ON DELETE CASCADE,
    user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    role TEXT NOT NULL CHECK (role IN ('listener', 'dj', 'moderator', 'owner')),
    created_at INTEGER NOT NULL,
    PRIMARY KEY (room_id, user_id)
) STRICT;

CREATE TABLE permission_overrides (
    room_id INTEGER NOT NULL,
    user_id TEXT NOT NULL,
    permission TEXT NOT NULL,
    allow INTEGER NOT NULL CHECK (allow IN (0, 1)),
    PRIMARY KEY (room_id, user_id, permission),
    FOREIGN KEY (room_id, user_id) REFERENCES memberships (room_id, user_id) ON DELETE CASCADE
) STRICT;

CREATE TABLE invites (
    id TEXT PRIMARY KEY,
    token_hash BLOB NOT NULL UNIQUE,
    room_id INTEGER NOT NULL REFERENCES rooms (id) ON DELETE CASCADE,
    role TEXT NOT NULL CHECK (role IN ('listener', 'dj', 'moderator', 'owner')),
    bootstrap INTEGER NOT NULL DEFAULT 0,
    forced INTEGER NOT NULL DEFAULT 0,
    max_uses INTEGER,
    uses INTEGER NOT NULL DEFAULT 0,
    expires_at INTEGER NOT NULL,
    created_by TEXT,
    created_at INTEGER NOT NULL,
    revoked_at INTEGER,
    CHECK (bootstrap = 1 OR created_by IS NOT NULL)
) STRICT;

CREATE INDEX invites_room ON invites (room_id);

CREATE TABLE room_stream_keys (
    room_id INTEGER PRIMARY KEY REFERENCES rooms (id) ON DELETE CASCADE,
    key_hash BLOB NOT NULL,
    rotated_at INTEGER NOT NULL
) STRICT;

CREATE TABLE auth_events (
    id INTEGER PRIMARY KEY,
    kind TEXT NOT NULL CHECK (kind IN (
        'bootstrap_issued', 'invite_created', 'invite_revoked', 'invite_redeemed',
        'device_revoked', 'role_changed', 'member_removed', 'stream_key_rotated'
    )),
    actor_id TEXT,
    target_id TEXT,
    room_id INTEGER,
    at INTEGER NOT NULL,
    data TEXT
) STRICT;

CREATE TRIGGER auth_events_no_update BEFORE UPDATE ON auth_events
BEGIN
    SELECT RAISE(ABORT, 'auth_events is append-only');
END;

CREATE TRIGGER auth_events_no_delete BEFORE DELETE ON auth_events
BEGIN
    SELECT RAISE(ABORT, 'auth_events is append-only');
END;
