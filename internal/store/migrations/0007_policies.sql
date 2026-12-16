ALTER TABLE rooms ADD COLUMN time_zone TEXT NOT NULL DEFAULT '';

CREATE TABLE room_policies (
    room_id INTEGER NOT NULL REFERENCES rooms (id) ON DELETE CASCADE,
    role TEXT NOT NULL CHECK (role IN ('', 'listener', 'dj', 'moderator', 'owner')),
    permission TEXT NOT NULL CHECK (permission IN ('request_track', 'request_album', 'vote', 'skip')),
    policy TEXT NOT NULL,
    PRIMARY KEY (room_id, role, permission)
) STRICT;

CREATE TABLE member_policies (
    room_id INTEGER NOT NULL,
    user_id TEXT NOT NULL,
    permission TEXT NOT NULL CHECK (permission IN ('request_track', 'request_album', 'vote', 'skip')),
    policy TEXT NOT NULL,
    PRIMARY KEY (room_id, user_id, permission),
    FOREIGN KEY (room_id, user_id) REFERENCES memberships (room_id, user_id) ON DELETE CASCADE
) STRICT;

CREATE TABLE quota_uses (
    room_id INTEGER NOT NULL REFERENCES rooms (id) ON DELETE CASCADE,
    user_id TEXT NOT NULL,
    permission TEXT NOT NULL,
    at INTEGER NOT NULL
) STRICT;

CREATE INDEX quota_uses_room_at ON quota_uses (room_id, at);

CREATE TABLE default_room_policies (
    permission TEXT PRIMARY KEY,
    policy TEXT NOT NULL
) STRICT;

INSERT INTO default_room_policies (permission, policy) VALUES
    ('request_track', '{"rules":[{"effect":"allow"}]}'),
    ('request_album', '{"rules":[{"effect":"allow"}]}'),
    ('vote', '{"rules":[{"effect":"allow"}]}'),
    ('skip', '{"rules":[{"effect":"allow"}]}');

INSERT INTO room_policies (room_id, role, permission, policy)
SELECT r.id, '', d.permission, d.policy FROM rooms r CROSS JOIN default_room_policies d;

CREATE TRIGGER rooms_default_policies AFTER INSERT ON rooms
BEGIN
    INSERT INTO room_policies (room_id, role, permission, policy)
    SELECT new.id, '', permission, policy FROM default_room_policies;
END;
