CREATE TABLE user_pictures (
    user_id TEXT PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    hash TEXT NOT NULL,
    mime TEXT NOT NULL,
    data BLOB NOT NULL,
    updated_at INTEGER NOT NULL
) STRICT;

CREATE INDEX user_pictures_hash ON user_pictures (hash);

ALTER TABLE auth_events RENAME TO auth_events_old;

CREATE TABLE auth_events (
    id INTEGER PRIMARY KEY,
    kind TEXT NOT NULL CHECK (kind IN (
        'bootstrap_issued', 'invite_created', 'invite_revoked', 'invite_redeemed',
        'device_revoked', 'role_changed', 'member_removed', 'stream_key_rotated',
        'join_settings_changed', 'join_requested', 'join_approved', 'join_denied',
        'handoff_created', 'handoff_redeemed', 'display_paired',
        'passkey_added', 'passkey_renamed', 'passkey_removed', 'passkey_signin',
        'profile_changed', 'picture_changed', 'picture_removed'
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
