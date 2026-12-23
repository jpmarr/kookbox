package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"slices"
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
	ArtRef     string
	ArtRev     string
	ISRC       string
	AddedAt    int64
	Rating     int
}

// SearchOpts selects a page of library tracks. Source or Sources narrow it to some sources,
// and Within to some tags.
// With AddedSince set the query may be empty, and hits come newest first. With a rating filter it may also be
// empty, and hits come most stars first. With a Tag it may be empty too, and hits come by title.
type SearchOpts struct {
	Query      string
	Source     string
	Sources    []string
	AddedSince int64
	Ratings    Ratings
	Tag        string
	Within     TagLimit
	Limit      int
	Offset     int
}

const searchColumns = `SELECT t.id, t.source, t.source_ref, t.title, t.artist_id, t.album_id, ar.name, al.title, t.duration_ms,
    al.art_path IS NOT NULL, ifnull(t.isrc, ''), t.added_at, ` + ratingColumn + `, ifnull(t.art_ref, ''), ifnull(al.art_rev, '')`

// SearchTracks finds tracks whose title, artist or album contain every word of the query as a prefix.
func (s *Store) SearchTracks(ctx context.Context, opts SearchOpts) ([]SearchHit, error) {
	match := ftsQuery(opts.Query)
	if match == "" && opts.AddedSince == 0 && opts.Ratings.Min == 0 && opts.Tag == "" {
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
    AND (:sources = '[]' OR t.source IN (SELECT value FROM json_each(:sources)))
    AND (:since = 0 OR t.added_at >= :since)
    AND ` + ratingFilter + ` AND ` + tagFilter)
	if match != "" {
		q.WriteString(" AND tracks_fts MATCH :match")
	}
	switch {
	case opts.AddedSince != 0:
		q.WriteString(" ORDER BY t.added_at DESC, t.id DESC")
	case match == "" && opts.Ratings.Min == 0:
		q.WriteString(" ORDER BY t.title, t.id")
	case match == "":
		q.WriteString(` ORDER BY 13 DESC, (SELECT r.rated_at FROM ratings r WHERE ` + visibleRating + `) DESC, t.id`)
	default:
		q.WriteString(" ORDER BY bm25(tracks_fts), t.id")
	}
	q.WriteString(" LIMIT :limit OFFSET :offset")
	args := append([]any{sql.Named("match", match), sql.Named("sources", string(srcJSON)), sql.Named("since", opts.AddedSince),
		sql.Named("limit", opts.Limit), sql.Named("offset", opts.Offset), sql.Named("tag", opts.Tag)}, slices.Concat(opts.Within.args(), opts.Ratings.args())...)
	rows, err := s.DB.QueryContext(ctx, q.String(), args...)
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
			&h.DurationMs, &h.HasArt, &h.ISRC, &h.AddedAt, &h.Rating, &h.ArtRef, &h.ArtRev); err != nil {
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
