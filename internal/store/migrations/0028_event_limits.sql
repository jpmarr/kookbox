ALTER TABLE room_events ADD COLUMN only_tags TEXT NOT NULL DEFAULT '[]' CHECK (json_valid(only_tags));
ALTER TABLE room_events ADD COLUMN never_tags TEXT NOT NULL DEFAULT '[]' CHECK (json_valid(never_tags));
ALTER TABLE room_events ADD COLUMN limit_library INTEGER NOT NULL DEFAULT 0 CHECK (limit_library IN (0, 1));
ALTER TABLE room_events ADD COLUMN library_search_only INTEGER NOT NULL DEFAULT 0 CHECK (library_search_only IN (0, 1));

DROP VIEW room_filtered_tracks;
