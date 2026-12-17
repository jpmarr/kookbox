CREATE TABLE room_themes (
    room_id INTEGER PRIMARY KEY REFERENCES rooms (id) ON DELETE CASCADE,
    skin TEXT NOT NULL,
    tokens TEXT NOT NULL CHECK (json_valid(tokens)),
    updated_at INTEGER NOT NULL,
    updated_by TEXT REFERENCES users (id) ON DELETE SET NULL
) STRICT;
