CREATE TABLE saved_themes (
    name TEXT PRIMARY KEY COLLATE NOCASE NOT NULL,
    skin TEXT NOT NULL,
    tokens TEXT NOT NULL CHECK (json_valid(tokens))
) STRICT;
