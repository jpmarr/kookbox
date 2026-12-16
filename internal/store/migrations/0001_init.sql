CREATE TABLE rooms (
    id INTEGER PRIMARY KEY,
    slug TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL,
    created_at INTEGER NOT NULL
) STRICT;

CREATE TABLE artists (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    sort_name TEXT
) STRICT;

CREATE UNIQUE INDEX artists_name ON artists (name COLLATE NOCASE);

CREATE TABLE albums (
    id INTEGER PRIMARY KEY,
    artist_id INTEGER REFERENCES artists (id),
    title TEXT NOT NULL,
    year INTEGER
) STRICT;

CREATE UNIQUE INDEX albums_identity ON albums (ifnull(artist_id, 0), title COLLATE NOCASE);

CREATE TABLE tracks (
    id INTEGER PRIMARY KEY,
    source TEXT NOT NULL,
    source_ref TEXT NOT NULL,
    title TEXT NOT NULL,
    artist_id INTEGER REFERENCES artists (id),
    album_id INTEGER REFERENCES albums (id),
    disc_no INTEGER,
    track_no INTEGER,
    duration_ms INTEGER NOT NULL DEFAULT 0,
    year INTEGER,
    isrc TEXT,
    autoplay INTEGER NOT NULL DEFAULT 1,
    added_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    removed_at INTEGER,
    UNIQUE (source, source_ref)
) STRICT;

CREATE INDEX tracks_artist ON tracks (artist_id);
CREATE INDEX tracks_album ON tracks (album_id);

CREATE VIRTUAL TABLE tracks_fts USING fts5 (
    title,
    artist,
    album,
    tokenize = 'unicode61 remove_diacritics 2'
);

CREATE TRIGGER tracks_fts_insert AFTER INSERT ON tracks
WHEN new.removed_at IS NULL
BEGIN
    INSERT INTO tracks_fts (rowid, title, artist, album)
    VALUES (
        new.id,
        new.title,
        (SELECT name FROM artists WHERE id = new.artist_id),
        (SELECT title FROM albums WHERE id = new.album_id)
    );
END;

CREATE TRIGGER tracks_fts_update AFTER UPDATE OF title, artist_id, album_id, removed_at ON tracks
WHEN old.title IS NOT new.title
    OR old.artist_id IS NOT new.artist_id
    OR old.album_id IS NOT new.album_id
    OR (old.removed_at IS NULL) <> (new.removed_at IS NULL)
BEGIN
    DELETE FROM tracks_fts WHERE rowid = old.id;
    INSERT INTO tracks_fts (rowid, title, artist, album)
    SELECT
        new.id,
        new.title,
        (SELECT name FROM artists WHERE id = new.artist_id),
        (SELECT title FROM albums WHERE id = new.album_id)
    WHERE new.removed_at IS NULL;
END;

CREATE TRIGGER tracks_fts_delete AFTER DELETE ON tracks
BEGIN
    DELETE FROM tracks_fts WHERE rowid = old.id;
END;

CREATE TRIGGER artists_fts_rename AFTER UPDATE OF name ON artists
BEGIN
    UPDATE tracks_fts SET artist = new.name
    WHERE rowid IN (SELECT id FROM tracks WHERE artist_id = new.id AND removed_at IS NULL);
END;

CREATE TRIGGER albums_fts_rename AFTER UPDATE OF title ON albums
BEGIN
    UPDATE tracks_fts SET album = new.title
    WHERE rowid IN (SELECT id FROM tracks WHERE album_id = new.id AND removed_at IS NULL);
END;

CREATE TABLE queue_entries (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    room_id INTEGER NOT NULL REFERENCES rooms (id) ON DELETE CASCADE,
    position INTEGER NOT NULL,
    track_id INTEGER NOT NULL REFERENCES tracks (id),
    kind TEXT NOT NULL CHECK (kind IN ('request', 'filler')),
    requested_by INTEGER,
    dedication TEXT,
    locked INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    UNIQUE (room_id, position)
) STRICT;

CREATE TABLE shuffle_bag (
    room_id INTEGER NOT NULL REFERENCES rooms (id) ON DELETE CASCADE,
    track_id INTEGER NOT NULL REFERENCES tracks (id) ON DELETE CASCADE,
    cycle INTEGER NOT NULL,
    drawn_at INTEGER,
    PRIMARY KEY (room_id, track_id)
) STRICT;

CREATE INDEX shuffle_bag_undrawn ON shuffle_bag (room_id) WHERE drawn_at IS NULL;

CREATE TABLE play_events (
    id INTEGER PRIMARY KEY,
    room_id INTEGER NOT NULL REFERENCES rooms (id),
    track_id INTEGER REFERENCES tracks (id),
    user_id INTEGER,
    kind TEXT NOT NULL CHECK (kind IN ('played', 'requested', 'skipped', 'voted_off', 'rated', 'banned')),
    at INTEGER NOT NULL,
    data TEXT
) STRICT;

CREATE INDEX play_events_room_at ON play_events (room_id, at);
CREATE INDEX play_events_track_kind ON play_events (track_id, kind);

CREATE TRIGGER play_events_no_update BEFORE UPDATE ON play_events
BEGIN
    SELECT RAISE(ABORT, 'play_events is append-only');
END;

CREATE TRIGGER play_events_no_delete BEFORE DELETE ON play_events
BEGIN
    SELECT RAISE(ABORT, 'play_events is append-only');
END;
