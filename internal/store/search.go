package store

import (
	"context"
	"database/sql"
	"strings"
	"unicode"
)

// SearchHit is a library track matching a search.
type SearchHit struct {
	ID         int64
	Source     string
	SourceRef  string
	Title      string
	ArtistID   sql.NullInt64
	AlbumID    sql.NullInt64
	ArtistName sql.NullString
	AlbumTitle sql.NullString
	DurationMs int64
	HasArt     bool
}

// SearchOpts selects a page of search results, optionally from a single source.
type SearchOpts struct {
	Query  string
	Source string
	Limit  int
	Offset int
}

const searchTracks = `
SELECT t.id, t.source, t.source_ref, t.title, t.artist_id, t.album_id, ar.name, al.title, t.duration_ms,
    al.art_path IS NOT NULL
FROM tracks_fts
JOIN tracks t ON t.id = tracks_fts.rowid
LEFT JOIN artists ar ON ar.id = t.artist_id
LEFT JOIN albums al ON al.id = t.album_id
WHERE tracks_fts MATCH ?1 AND t.removed_at IS NULL AND (?2 = '' OR t.source = ?2)
ORDER BY bm25(tracks_fts), t.id
LIMIT ?3 OFFSET ?4`

// SearchTracks finds tracks whose title, artist or album contain every word of the query as a prefix.
func (s *Store) SearchTracks(ctx context.Context, opts SearchOpts) ([]SearchHit, error) {
	match := ftsQuery(opts.Query)
	if match == "" {
		return []SearchHit{}, nil
	}
	rows, err := s.DB.QueryContext(ctx, searchTracks, match, opts.Source, opts.Limit, opts.Offset)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	hits := []SearchHit{}
	for rows.Next() {
		var h SearchHit
		if err := rows.Scan(&h.ID, &h.Source, &h.SourceRef, &h.Title, &h.ArtistID, &h.AlbumID, &h.ArtistName, &h.AlbumTitle, &h.DurationMs, &h.HasArt); err != nil {
			return nil, err
		}
		hits = append(hits, h)
	}
	return hits, rows.Err()
}

// ftsQuery quotes each unicode61-style word as a prefix term so user input cannot inject FTS syntax.
func ftsQuery(text string) string {
	words := strings.FieldsFunc(text, func(r rune) bool {
		return !unicode.IsLetter(r) && !unicode.IsNumber(r) && !unicode.IsMark(r)
	})
	terms := make([]string, 0, len(words))
	for _, w := range words {
		terms = append(terms, `"`+w+`"*`)
	}
	return strings.Join(terms, " ")
}
