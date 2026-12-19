CREATE TABLE room_tag_filters (
    room_id INTEGER NOT NULL REFERENCES rooms (id) ON DELETE CASCADE,
    tag_id INTEGER NOT NULL REFERENCES tags (id) ON DELETE CASCADE,
    exclude INTEGER NOT NULL CHECK (exclude IN (0, 1)),
    PRIMARY KEY (room_id, tag_id)
) STRICT, WITHOUT ROWID;

CREATE INDEX room_tag_filters_tag ON room_tag_filters (tag_id, room_id);

-- Tracks a room's tag filter keeps out of its filler.
CREATE VIEW room_filtered_tracks AS
SELECT r.id AS room_id, t.id AS track_id FROM rooms r CROSS JOIN tracks t
WHERE (EXISTS (SELECT 1 FROM room_tag_filters f WHERE f.room_id = r.id AND f.exclude = 0)
        AND NOT EXISTS (SELECT 1 FROM room_tag_filters f JOIN track_tags s ON s.tag_id = f.tag_id
            WHERE f.room_id = r.id AND f.exclude = 0 AND s.track_id = t.id))
    OR EXISTS (SELECT 1 FROM room_tag_filters f JOIN track_tags s ON s.tag_id = f.tag_id
        WHERE f.room_id = r.id AND f.exclude = 1 AND s.track_id = t.id);
