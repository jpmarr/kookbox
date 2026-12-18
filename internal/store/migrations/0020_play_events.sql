ALTER TABLE play_events RENAME TO play_events_old;

CREATE TABLE play_events (
    id INTEGER PRIMARY KEY,
    room_id INTEGER NOT NULL REFERENCES rooms (id),
    track_id INTEGER REFERENCES tracks (id),
    user_id TEXT,
    subject_user_id TEXT,
    entry_id INTEGER,
    kind TEXT NOT NULL CHECK (kind IN ('played', 'requested', 'skipped', 'voted_off', 'rated', 'banned')),
    at INTEGER NOT NULL,
    data TEXT
) STRICT;

INSERT INTO play_events (id, room_id, track_id, user_id, subject_user_id, kind, at, data)
SELECT id, room_id, track_id, CAST(user_id AS TEXT), CASE kind WHEN 'requested' THEN CAST(user_id AS TEXT) END, kind, at, data
FROM play_events_old;

DROP TABLE play_events_old;

CREATE INDEX play_events_room_at ON play_events (room_id, at);
CREATE INDEX play_events_room_kind ON play_events (room_id, kind, at);
CREATE INDEX play_events_room_track ON play_events (room_id, track_id, kind);
CREATE INDEX play_events_room_subject ON play_events (room_id, subject_user_id, kind);

CREATE TRIGGER play_events_no_update BEFORE UPDATE ON play_events
BEGIN
    SELECT RAISE(ABORT, 'play_events is append-only');
END;

CREATE TRIGGER play_events_no_delete BEFORE DELETE ON play_events
BEGIN
    SELECT RAISE(ABORT, 'play_events is append-only');
END;
