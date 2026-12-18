-- Also turns on Spotify tracks that were requested with non_autoplay; those can't be told apart.
UPDATE tracks SET autoplay = 1
WHERE source = 'spotify' AND admitted = 1 AND autoplay = 0 AND removed_at IS NULL;
