CREATE TABLE room_packs (
    room_id INTEGER NOT NULL REFERENCES rooms (id) ON DELETE CASCADE,
    pack TEXT NOT NULL,
    installed_at INTEGER NOT NULL,
    PRIMARY KEY (room_id, pack)
) STRICT;
