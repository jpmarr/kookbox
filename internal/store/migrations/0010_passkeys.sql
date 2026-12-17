CREATE TABLE passkeys (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    credential_id BLOB NOT NULL UNIQUE,
    public_key BLOB NOT NULL,
    attestation_type TEXT NOT NULL,
    attestation_format TEXT NOT NULL,
    aaguid BLOB,
    sign_count INTEGER NOT NULL DEFAULT 0,
    flags INTEGER NOT NULL,
    transports TEXT NOT NULL DEFAULT '',
    name TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    last_used_at INTEGER
) STRICT;

CREATE INDEX passkeys_user ON passkeys (user_id);

ALTER TABLE devices ADD COLUMN passkey_id TEXT REFERENCES passkeys (id) ON DELETE SET NULL;

ALTER TABLE auth_events RENAME TO auth_events_old;

CREATE TABLE auth_events (
    id INTEGER PRIMARY KEY,
    kind TEXT NOT NULL CHECK (kind IN (
        'bootstrap_issued', 'invite_created', 'invite_revoked', 'invite_redeemed',
        'device_revoked', 'role_changed', 'member_removed', 'stream_key_rotated',
        'join_settings_changed', 'join_requested', 'join_approved', 'join_denied',
        'handoff_created', 'handoff_redeemed', 'display_paired',
        'passkey_added', 'passkey_renamed', 'passkey_removed', 'passkey_signin'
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
