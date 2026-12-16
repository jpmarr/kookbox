ALTER TABLE join_requests ADD COLUMN id TEXT NOT NULL DEFAULT '';

UPDATE join_requests SET id = 'r_' || lower(hex(randomblob(10)));
