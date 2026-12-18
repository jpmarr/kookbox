package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
)

// BrowseOpts narrows library browsing to some sources (none: all) and to tracks added at or after AddedSince.
type BrowseOpts struct {
	Sources    []string
	AddedSince int64
	Limit      int
	Offset     int
}

// BrowseArtist is an artist with live tracks; ID 0 is the unknown artist. An album's artist is the album's.
type BrowseArtist struct {
	ID          int64
	Name        string
	NewestAdded int64
}

// BrowseAlbum is an album with live tracks. Source is set when every live track is from that one source.
type BrowseAlbum struct {
	ID          int64
	Title       string
	Year        int64
	NewestAdded int64
	Source      string
}

const liveTracks = `t.removed_at IS NULL AND t.admitted = 1
    AND (?1 = '[]' OR t.source IN (SELECT value FROM json_each(?1)))
    AND t.added_at >= ?2`

const (
	looseLive = `SELECT %s FROM tracks t WHERE t.artist_id %s AND t.album_id IS NULL AND ` + liveTracks
	albumLive = `SELECT %s FROM albums al JOIN tracks t ON t.album_id = al.id WHERE al.artist_id %s AND ` + liveTracks
)

// albumSource ignores AddedSince: an album is requested whole, however much of it the filter shows.
const albumSource = `SELECT CASE WHEN min(s.source) = max(s.source) THEN min(s.source) ELSE '' END
    FROM tracks s WHERE s.album_id = al.id AND s.removed_at IS NULL AND s.admitted = 1
    AND (?1 = '[]' OR s.source IN (SELECT value FROM json_each(?1)))`

func liveArtist(match string) string {
	return "(EXISTS (" + fmt.Sprintf(looseLive, "1", match) + ") OR EXISTS (" + fmt.Sprintf(albumLive, "1", match) + "))"
}

func newestFor(match string) string {
	return "max(ifnull((" + fmt.Sprintf(looseLive, "max(t.added_at)", match) + "), 0), ifnull((" +
		fmt.Sprintf(albumLive, "max(t.added_at)", match) + "), 0))"
}

func sourcesJSON(sources []string) (string, error) {
	b, err := json.Marshal(append([]string{}, sources...))
	return string(b), err
}

// BrowseArtists lists artists by name, the unknown artist last.
func (s *Store) BrowseArtists(ctx context.Context, opts BrowseOpts) ([]BrowseArtist, error) {
	src, err := sourcesJSON(opts.Sources)
	if err != nil {
		return nil, err
	}
	rows, err := s.DB.QueryContext(ctx, `SELECT ar.id, ar.name, `+newestFor("= ar.id")+`
FROM artists ar INDEXED BY artists_name_key
WHERE `+liveArtist("= ar.id")+`
ORDER BY ar.name_key
LIMIT ?3 OFFSET ?4`, src, opts.AddedSince, opts.Limit, opts.Offset)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []BrowseArtist{}
	for rows.Next() {
		var a BrowseArtist
		if err := rows.Scan(&a.ID, &a.Name, &a.NewestAdded); err != nil {
			return nil, err
		}
		out = append(out, a)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	if len(out) >= opts.Limit {
		return out, nil
	}
	pos := opts.Offset + len(out)
	if len(out) == 0 && opts.Offset > 0 {
		if pos, err = s.countArtists(ctx, src, opts.AddedSince, ""); err != nil {
			return nil, err
		}
	}
	if pos != opts.Offset+len(out) {
		return out, nil
	}
	var newest int64
	err = s.DB.QueryRowContext(ctx, `SELECT `+newestFor("IS NULL"), src, opts.AddedSince).Scan(&newest)
	if err != nil || newest == 0 {
		return out, err
	}
	return append(out, BrowseArtist{NewestAdded: newest}), nil
}

func (s *Store) countArtists(ctx context.Context, src string, since int64, below string) (int, error) {
	var n int
	err := s.DB.QueryRowContext(ctx, `SELECT count(*) FROM artists ar INDEXED BY artists_name_key
WHERE (?3 = '' OR ar.name_key < ?3) AND `+liveArtist("= ar.id"), src, since, below).Scan(&n)
	return n, err
}

// SeekArtist returns the position of the first artist whose name key sorts at or after NameKey(prefix), and whether
// that artist's name starts with the prefix.
func (s *Store) SeekArtist(ctx context.Context, opts BrowseOpts, prefix string) (int, bool, error) {
	src, err := sourcesJSON(opts.Sources)
	if err != nil {
		return 0, false, err
	}
	key := NameKey(prefix)
	if key == "" {
		return 0, false, nil
	}
	pos, err := s.countArtists(ctx, src, opts.AddedSince, key)
	if err != nil {
		return 0, false, err
	}
	var next string
	err = s.DB.QueryRowContext(ctx, `SELECT ar.name_key FROM artists ar INDEXED BY artists_name_key
WHERE ar.name_key >= ?3 AND `+liveArtist("= ar.id")+` ORDER BY ar.name_key LIMIT 1`, src, opts.AddedSince, key).Scan(&next)
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		return 0, false, err
	}
	return pos, strings.HasPrefix(next, key), nil
}

func artistMatch(column string, artistID int64) (string, []any) {
	if artistID == 0 {
		return column + " IS NULL", nil
	}
	return column + " = ?5", []any{artistID}
}

// BrowseAlbums lists an artist's albums by title.
func (s *Store) BrowseAlbums(ctx context.Context, artistID int64, opts BrowseOpts) ([]BrowseAlbum, error) {
	src, err := sourcesJSON(opts.Sources)
	if err != nil {
		return nil, err
	}
	cond, extra := artistMatch("al.artist_id", artistID)
	rows, err := s.DB.QueryContext(ctx, `
SELECT al.id, al.title, ifnull(al.year, 0), max(t.added_at), (`+albumSource+`)
FROM albums al JOIN tracks t ON t.album_id = al.id
WHERE `+cond+` AND `+liveTracks+`
GROUP BY al.id
ORDER BY al.title_key, al.id
LIMIT ?3 OFFSET ?4`, append([]any{src, opts.AddedSince, opts.Limit, opts.Offset}, extra...)...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []BrowseAlbum{}
	for rows.Next() {
		var a BrowseAlbum
		if err := rows.Scan(&a.ID, &a.Title, &a.Year, &a.NewestAdded, &a.Source); err != nil {
			return nil, err
		}
		out = append(out, a)
	}
	return out, rows.Err()
}

// LooseNewest reports when an artist's newest track without an album was added, or false when it has none.
func (s *Store) LooseNewest(ctx context.Context, artistID int64, opts BrowseOpts) (int64, bool, error) {
	src, err := sourcesJSON(opts.Sources)
	if err != nil {
		return 0, false, err
	}
	cond, extra := artistMatch("t.artist_id", artistID)
	var newest sql.NullInt64
	err = s.DB.QueryRowContext(ctx, `
SELECT max(t.added_at) FROM tracks t WHERE t.album_id IS NULL AND `+cond+` AND `+liveTracks,
		append([]any{src, opts.AddedSince, nil, nil}, extra...)...).Scan(&newest)
	return newest.Int64, newest.Valid, err
}

// BrowseAlbumTracks lists an album's tracks in disc and track order.
func (s *Store) BrowseAlbumTracks(ctx context.Context, albumID int64, opts BrowseOpts) ([]SearchHit, error) {
	return s.browseTracks(ctx, "t.album_id = ?5", "ifnull(t.disc_no, 0), ifnull(t.track_no, 0), t.title, t.id", opts, albumID)
}

// BrowseLooseTracks lists an artist's tracks without an album by title.
func (s *Store) BrowseLooseTracks(ctx context.Context, artistID int64, opts BrowseOpts) ([]SearchHit, error) {
	cond, extra := artistMatch("t.artist_id", artistID)
	return s.browseTracks(ctx, "t.album_id IS NULL AND "+cond, "t.title, t.id", opts, extra...)
}

func (s *Store) browseTracks(ctx context.Context, cond, order string, opts BrowseOpts, extra ...any) ([]SearchHit, error) {
	src, err := sourcesJSON(opts.Sources)
	if err != nil {
		return nil, err
	}
	rows, err := s.DB.QueryContext(ctx, searchColumns+`
FROM tracks t
LEFT JOIN artists ar ON ar.id = t.artist_id
LEFT JOIN albums al ON al.id = t.album_id
WHERE `+cond+` AND `+liveTracks+`
ORDER BY `+order+`
LIMIT ?3 OFFSET ?4`, append([]any{src, opts.AddedSince, opts.Limit, opts.Offset}, extra...)...)
	if err != nil {
		return nil, err
	}
	return scanHits(rows)
}
