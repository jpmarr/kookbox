CREATE TABLE tags (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL UNIQUE,
    seasonal INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL
) STRICT;

CREATE TABLE track_tags (
    track_id INTEGER NOT NULL REFERENCES tracks (id) ON DELETE CASCADE,
    tag_id INTEGER NOT NULL REFERENCES tags (id) ON DELETE CASCADE,
    PRIMARY KEY (track_id, tag_id)
) STRICT, WITHOUT ROWID;

CREATE INDEX track_tags_tag ON track_tags (tag_id, track_id);

INSERT INTO tags (name, seasonal, created_at)
SELECT DISTINCT tag, 1, CAST(unixepoch('subsec') * 1000 AS INTEGER) FROM room_track_seasons WHERE tag IS NOT NULL;

INSERT OR IGNORE INTO track_tags (track_id, tag_id)
SELECT s.track_id, g.id FROM room_track_seasons s JOIN tags g ON g.name = s.tag;

DROP TABLE room_track_seasons;
