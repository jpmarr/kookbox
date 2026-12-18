-- Also turns on Spotify tracks requested with non_autoplay whose request has left the queue; those can't be told apart.
UPDATE tracks SET autoplay = 1
WHERE source = 'spotify' AND admitted = 1 AND autoplay = 0 AND removed_at IS NULL
    AND id NOT IN (SELECT track_id FROM queue_entries WHERE non_autoplay = 1);
