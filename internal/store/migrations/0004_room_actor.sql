ALTER TABLE rooms ADD COLUMN shuffle_cycle INTEGER NOT NULL DEFAULT 1;

UPDATE rooms SET shuffle_cycle = (SELECT max(b.cycle) FROM shuffle_bag b WHERE b.room_id = rooms.id)
WHERE EXISTS (SELECT 1 FROM shuffle_bag b WHERE b.room_id = rooms.id);

ALTER TABLE shuffle_bag ADD COLUMN reserved_entry_id INTEGER;

CREATE TABLE queue_entries_new (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    room_id INTEGER NOT NULL REFERENCES rooms (id) ON DELETE CASCADE,
    position INTEGER NOT NULL,
    track_id INTEGER NOT NULL REFERENCES tracks (id),
    kind TEXT NOT NULL CHECK (kind IN ('request', 'filler')),
    requested_by TEXT,
    dedication TEXT,
    locked INTEGER NOT NULL DEFAULT 0,
    non_autoplay INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    UNIQUE (room_id, position)
) STRICT;

INSERT INTO queue_entries_new (id, room_id, position, track_id, kind, requested_by, dedication, locked, created_at)
SELECT id, room_id, position, track_id, kind, CAST(requested_by AS TEXT), dedication, locked, created_at
FROM queue_entries;

DELETE FROM sqlite_sequence WHERE name = 'queue_entries_new';

INSERT INTO sqlite_sequence (name, seq)
SELECT 'queue_entries_new', seq FROM sqlite_sequence WHERE name = 'queue_entries';

DROP TABLE queue_entries;

ALTER TABLE queue_entries_new RENAME TO queue_entries;

CREATE INDEX queue_entries_track ON queue_entries (room_id, track_id);
