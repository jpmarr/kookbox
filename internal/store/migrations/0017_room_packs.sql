CREATE TABLE room_packs (
    room_id INTEGER NOT NULL REFERENCES rooms (id) ON DELETE CASCADE,
    pack TEXT NOT NULL,
    installed_at INTEGER NOT NULL,
    managed INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (room_id, pack)
) STRICT;
