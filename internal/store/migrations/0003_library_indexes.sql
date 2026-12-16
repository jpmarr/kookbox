CREATE UNIQUE INDEX artists_name_key ON artists (name_key);
CREATE UNIQUE INDEX albums_title_key ON albums (ifnull(artist_id, 0), title_key);
CREATE INDEX albums_artist ON albums (artist_id);
