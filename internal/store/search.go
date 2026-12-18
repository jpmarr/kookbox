package store

import (
	"context"
	"database/sql"
	"encoding/json"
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
	ISRC       string
	AddedAt    int64
}

// SearchOpts selects a page of library tracks. Source or Sources narrow it to some sources.
// With AddedSince set the query may be empty, and hits come newest first.
type SearchOpts struct {
	Query      string
	Source     string
	Sources    []string
	AddedSince int64
	Limit      int
	Offset     int
}

const searchColumns = `SELECT t.id, t.source, t.source_ref, t.title, t.artist_id, t.album_id, ar.name, al.title, t.duration_ms,
    al.art_path IS NOT NULL, ifnull(t.isrc, ''), t.added_at`

// SearchTracks finds tracks whose title, artist or album contain every word of the query as a prefix.
func (s *Store) SearchTracks(ctx context.Context, opts SearchOpts) ([]SearchHit, error) {
	match := ftsQuery(opts.Query)
	if match == "" && opts.AddedSince == 0 {
		return []SearchHit{}, nil
	}
	sources := opts.Sources
	if opts.Source != "" {
		sources = []string{opts.Source}
	}
	srcJSON, err := json.Marshal(append([]string{}, sources...))
	if err != nil {
		return nil, err
	}
	var q strings.Builder
	q.WriteString(searchColumns)
	if match != "" {
		q.WriteString(" FROM tracks_fts JOIN tracks t ON t.id = tracks_fts.rowid")
	} else {
		q.WriteString(" FROM tracks t")
	}
	q.WriteString(` LEFT JOIN artists ar ON ar.id = t.artist_id
LEFT JOIN albums al ON al.id = t.album_id
WHERE t.removed_at IS NULL AND t.admitted = 1
    AND (?2 = '[]' OR t.source IN (SELECT value FROM json_each(?2)))
    AND (?3 = 0 OR t.added_at >= ?3)`)
	if match != "" {
		q.WriteString(" AND tracks_fts MATCH ?1")
	}
	if opts.AddedSince != 0 {
		q.WriteString(" ORDER BY t.added_at DESC, t.id DESC")
	} else {
		q.WriteString(" ORDER BY bm25(tracks_fts), t.id")
	}
	q.WriteString(" LIMIT ?4 OFFSET ?5")
	rows, err := s.DB.QueryContext(ctx, q.String(), match, string(srcJSON), opts.AddedSince, opts.Limit, opts.Offset)
	if err != nil {
		return nil, err
	}
	return scanHits(rows)
}

func scanHits(rows *sql.Rows) ([]SearchHit, error) {
	defer rows.Close()
	hits := []SearchHit{}
	for rows.Next() {
		var h SearchHit
		if err := rows.Scan(&h.ID, &h.Source, &h.SourceRef, &h.Title, &h.ArtistID, &h.AlbumID, &h.ArtistName, &h.AlbumTitle,
			&h.DurationMs, &h.HasArt, &h.ISRC, &h.AddedAt); err != nil {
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
