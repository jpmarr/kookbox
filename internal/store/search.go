package store

import (
	"context"
	"database/sql"
	"strings"
)

// SearchHit is a library track matching a search.
type SearchHit struct {
	ID         int64
	Title      string
	ArtistID   sql.NullInt64
	AlbumID    sql.NullInt64
	DurationMs int64
}

// sqlc cannot model FTS5's table-name MATCH and hidden rowid, so this query is handwritten.
const searchTracks = `
SELECT t.id, t.title, t.artist_id, t.album_id, t.duration_ms
FROM tracks_fts
JOIN tracks t ON t.id = tracks_fts.rowid
WHERE tracks_fts MATCH ? AND t.removed_at IS NULL
ORDER BY bm25(tracks_fts)
LIMIT ?`

// SearchTracks finds tracks whose title, artist or album contain every word of query as a prefix.
func (s *Store) SearchTracks(ctx context.Context, query string, limit int) ([]SearchHit, error) {
	match := ftsQuery(query)
	if match == "" {
		return []SearchHit{}, nil
	}
	rows, err := s.DB.QueryContext(ctx, searchTracks, match, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	hits := []SearchHit{}
	for rows.Next() {
		var h SearchHit
		if err := rows.Scan(&h.ID, &h.Title, &h.ArtistID, &h.AlbumID, &h.DurationMs); err != nil {
			return nil, err
		}
		hits = append(hits, h)
	}
	return hits, rows.Err()
}

// ftsQuery turns free text into an FTS5 query of quoted prefix terms, so user input cannot inject FTS syntax.
func ftsQuery(text string) string {
	words := strings.Fields(text)
	terms := make([]string, 0, len(words))
	for _, w := range words {
		terms = append(terms, `"`+strings.ReplaceAll(w, `"`, `""`)+`"*`)
	}
	return strings.Join(terms, " ")
}
