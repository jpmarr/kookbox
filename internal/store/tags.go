package store

import (
	"cmp"
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"slices"
	"strconv"
	"strings"

	"github.com/jpmarr/kookbox/internal/store/db"
)

const (
	// MaxTrackTags is the most tags one track may carry.
	MaxTrackTags = 32
	// MaxTagTracks is the most tracks one ApplyTags or TagSummary may expand to.
	MaxTagTracks = 5000
)

// Tag write errors.
var (
	// ErrTooManyTracks: the targets cover more than MaxTagTracks tracks.
	ErrTooManyTracks = errors.New("store: too many tracks")
	// ErrTooManyTags: a track would carry more than MaxTrackTags tags.
	ErrTooManyTags = errors.New("store: too many tags on a track")
	ErrNoTag       = errors.New("store: unknown tag")
	ErrTagExists   = errors.New("store: tag exists")
)

// ErrTagInRoomFilter means the change would widen or invert a room's tag filter, or that of its event when Event is set.
type ErrTagInRoomFilter struct {
	Room  string
	Event string
	Tag   string
}

func (e ErrTagInRoomFilter) Error() string {
	if e.Event != "" {
		return "store: tag " + e.Tag + " is in the filter of event " + e.Event + " in room " + e.Room
	}
	return "store: tag " + e.Tag + " is in room " + e.Room + "'s filter"
}

// Tag is a library tag; Tracks counts its live library tracks.
type Tag struct {
	Name     string
	Seasonal bool
	Tracks   int
}

// TagCount is how many tracks of a selection carry a tag.
type TagCount struct {
	Name   string
	Tracks int
}

const tagFilter = `(:tag = '' OR EXISTS (SELECT 1 FROM track_tags tt JOIN tags tg ON tg.id = tt.tag_id
    WHERE tt.track_id = t.id AND tg.name = :tag))
    AND (:only = '[]' OR EXISTS (SELECT 1 FROM track_tags tt JOIN tags tg ON tg.id = tt.tag_id
    WHERE tt.track_id = t.id AND tg.name IN (SELECT value FROM json_each(:only))))
    AND (:never = '[]' OR NOT EXISTS (SELECT 1 FROM track_tags tt JOIN tags tg ON tg.id = tt.tag_id
    WHERE tt.track_id = t.id AND tg.name IN (SELECT value FROM json_each(:never))))`

// TagLimit keeps tracks with any of the Only tags, when there are some, and none of the Never tags.
type TagLimit struct {
	Only  []string
	Never []string
}

func (l TagLimit) args() []any {
	only, _ := json.Marshal(append([]string{}, l.Only...))
	never, _ := json.Marshal(append([]string{}, l.Never...))
	return []any{sql.Named("only", string(only)), sql.Named("never", string(never))}
}

// Tags lists every tag by name.
func (s *Store) Tags(ctx context.Context) ([]Tag, error) {
	rows, err := s.DB.QueryContext(ctx, `SELECT g.name, g.seasonal, (SELECT count(*) FROM track_tags tt JOIN tracks t ON t.id = tt.track_id
    WHERE tt.tag_id = g.id AND t.removed_at IS NULL AND t.admitted = 1)
FROM tags g ORDER BY g.name`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []Tag{}
	for rows.Next() {
		var t Tag
		if err := rows.Scan(&t.Name, &t.Seasonal, &t.Tracks); err != nil {
			return nil, err
		}
		out = append(out, t)
	}
	return out, rows.Err()
}

// CreateTag adds a tag with no tracks.
func (s *Store) CreateTag(ctx context.Context, name string, seasonal bool, now int64) error {
	res, err := s.DB.ExecContext(ctx, `INSERT INTO tags (name, seasonal, created_at) VALUES (?, ?, ?) ON CONFLICT (name) DO NOTHING`,
		name, seasonal, now)
	if err != nil {
		return err
	}
	if n, err := res.RowsAffected(); err != nil || n == 0 {
		return cmpErr(err, ErrTagExists)
	}
	return nil
}

// SetTagSeasonal marks a tag seasonal or not.
func (s *Store) SetTagSeasonal(ctx context.Context, name string, seasonal bool) error {
	res, err := s.DB.ExecContext(ctx, `UPDATE tags SET seasonal = ? WHERE name = ?`, seasonal, name)
	if err != nil {
		return err
	}
	if n, err := res.RowsAffected(); err != nil || n == 0 {
		return cmpErr(err, ErrNoTag)
	}
	return nil
}

func cmpErr(err, fallback error) error {
	if err != nil {
		return err
	}
	return fallback
}

// DeleteTag removes a tag from every track, room filter and room event.
// It fails with ErrTagInRoomFilter when the tag is the last one a room's or event's filter keeps tracks to.
func (s *Store) DeleteTag(ctx context.Context, name string) error {
	return s.tagTx(ctx, func(tx *sql.Tx, q *db.Queries) error {
		var room string
		switch err := tx.QueryRowContext(ctx, `SELECT r.name FROM room_tag_filters f JOIN tags g ON g.id = f.tag_id JOIN rooms r ON r.id = f.room_id
WHERE g.name = ? AND f.exclude = 0
    AND NOT EXISTS (SELECT 1 FROM room_tag_filters o WHERE o.room_id = f.room_id AND o.exclude = 0 AND o.tag_id <> f.tag_id)
ORDER BY r.name LIMIT 1`, name).Scan(&room); {
		case err == nil:
			return ErrTagInRoomFilter{Room: room, Tag: name}
		case !errors.Is(err, sql.ErrNoRows):
			return err
		}
		res, err := tx.ExecContext(ctx, `DELETE FROM tags WHERE name = ?`, name)
		if err != nil {
			return err
		}
		if n, err := res.RowsAffected(); err != nil || n == 0 {
			return cmpErr(err, ErrNoTag)
		}
		return rewriteEventTags(ctx, q, name, "")
	})
}

// RenameTag renames a tag, merging it into to when that tag exists; to keeps its seasonal flag.
// Room events' tags follow the rename.
func (s *Store) RenameTag(ctx context.Context, from, to string) (merged bool, err error) {
	err = s.tagTx(ctx, func(tx *sql.Tx, q *db.Queries) error {
		var fromID int64
		if err := tx.QueryRowContext(ctx, `SELECT id FROM tags WHERE name = ?`, from).Scan(&fromID); err != nil {
			if errors.Is(err, sql.ErrNoRows) {
				return ErrNoTag
			}
			return err
		}
		var toID int64
		switch err := tx.QueryRowContext(ctx, `SELECT id FROM tags WHERE name = ?`, to).Scan(&toID); {
		case errors.Is(err, sql.ErrNoRows):
			if _, err := tx.ExecContext(ctx, `UPDATE tags SET name = ? WHERE id = ?`, to, fromID); err != nil {
				return err
			}
		case err != nil:
			return err
		default:
			merged = true
			if err := mergeRoomFilters(ctx, tx, fromID, toID, from); err != nil {
				return err
			}
			if _, err := tx.ExecContext(ctx, `INSERT OR IGNORE INTO track_tags (track_id, tag_id)
SELECT track_id, ? FROM track_tags WHERE tag_id = ?`, toID, fromID); err != nil {
				return err
			}
			if _, err := tx.ExecContext(ctx, `DELETE FROM tags WHERE id = ?`, fromID); err != nil {
				return err
			}
			if err := checkTrackTags(ctx, tx, `SELECT track_id FROM track_tags WHERE tag_id = :tagid`, sql.Named("tagid", toID)); err != nil {
				return err
			}
		}
		return rewriteEventTags(ctx, q, from, to)
	})
	return merged, err
}

// mergeRoomFilters points room filters at the merge target, refusing a room that keeps one tag to and the other out.
func mergeRoomFilters(ctx context.Context, tx *sql.Tx, fromID, toID int64, from string) error {
	var room string
	switch err := tx.QueryRowContext(ctx, `SELECT r.name FROM room_tag_filters a JOIN room_tag_filters b ON b.room_id = a.room_id
JOIN rooms r ON r.id = a.room_id
WHERE a.tag_id = ? AND b.tag_id = ? AND a.exclude <> b.exclude ORDER BY r.name LIMIT 1`, fromID, toID).Scan(&room); {
	case err == nil:
		return ErrTagInRoomFilter{Room: room, Tag: from}
	case !errors.Is(err, sql.ErrNoRows):
		return err
	}
	_, err := tx.ExecContext(ctx, `INSERT OR IGNORE INTO room_tag_filters (room_id, tag_id, exclude)
SELECT room_id, ?, exclude FROM room_tag_filters WHERE tag_id = ?`, toID, fromID)
	return err
}

// rewriteEventTags replaces from with to (or drops it when to is empty) in every room event's tags, refusing to empty an
// event's Only tags or to put a tag in both its Only and Never tags.
func rewriteEventTags(ctx context.Context, q *db.Queries, from, to string) error {
	rows, err := q.ListAllRoomEventTags(ctx)
	if err != nil {
		return err
	}
	for _, r := range rows {
		season, inSeason, err := rewriteTags(r.SeasonTags, from, to)
		if err != nil {
			return err
		}
		only, inOnly, err := rewriteTags(r.OnlyTags, from, to)
		if err != nil {
			return err
		}
		never, inNever, err := rewriteTags(r.NeverTags, from, to)
		if err != nil {
			return err
		}
		if !inSeason && !inOnly && !inNever {
			continue
		}
		both := slices.ContainsFunc(only, func(t string) bool { return slices.Contains(never, t) })
		if both || (inOnly && len(only) == 0) {
			return ErrTagInRoomFilter{Room: r.Room, Event: cmp.Or(r.Name, r.ID), Tag: from}
		}
		p := db.SetRoomEventTagsParams{RoomID: r.RoomID, ID: r.ID}
		for dst, tags := range map[*string][]string{&p.SeasonTags: season, &p.OnlyTags: only, &p.NeverTags: never} {
			b, err := json.Marshal(tags)
			if err != nil {
				return err
			}
			*dst = string(b)
		}
		if err := q.SetRoomEventTags(ctx, p); err != nil {
			return err
		}
	}
	return nil
}

func rewriteTags(list, from, to string) (tags []string, found bool, err error) {
	tags = []string{}
	if err := json.Unmarshal([]byte(list), &tags); err != nil {
		return nil, false, err
	}
	i := slices.Index(tags, from)
	if i < 0 {
		return tags, false, nil
	}
	tags = slices.Delete(tags, i, i+1)
	if to != "" {
		tags = append(tags, to)
	}
	slices.Sort(tags)
	return slices.Compact(tags), true, nil
}

func (s *Store) tagTx(ctx context.Context, fn func(*sql.Tx, *db.Queries) error) error {
	tx, err := s.DB.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()
	if err := fn(tx, s.WithTx(tx)); err != nil {
		return err
	}
	return tx.Commit()
}

// selection is the live library tracks the targets cover.
func selection(targets []RateTarget) (string, []any) {
	conds := make([]string, 0, len(targets))
	var args []any
	for i, t := range targets {
		c, a := t.condAs(strconv.Itoa(i))
		conds = append(conds, "("+c+")")
		args = append(args, a...)
	}
	return `SELECT t.id FROM tracks t WHERE (` + strings.Join(conds, " OR ") + `) AND t.removed_at IS NULL AND t.admitted = 1`, args
}

func countSelection(ctx context.Context, tx *sql.Tx, sel string, args []any) (int, error) {
	var n int
	if err := tx.QueryRowContext(ctx, `SELECT count(*) FROM (`+sel+`)`, args...).Scan(&n); err != nil {
		return 0, err
	}
	switch {
	case n == 0:
		return 0, ErrNoTracks
	case n > MaxTagTracks:
		return 0, ErrTooManyTracks
	}
	return n, nil
}

func checkTrackTags(ctx context.Context, tx *sql.Tx, sel string, args ...any) error {
	var over bool
	err := tx.QueryRowContext(ctx, `SELECT EXISTS (SELECT 1 FROM track_tags WHERE track_id IN (`+sel+`)
GROUP BY track_id HAVING count(*) > :maxtags)`, append(args, sql.Named("maxtags", MaxTrackTags))...).Scan(&over)
	if err == nil && over {
		return ErrTooManyTags
	}
	return err
}

// ApplyTags adds and removes tags on the targets' live library tracks, creating added tags that don't exist, and
// reports how many tracks the targets cover.
func (s *Store) ApplyTags(ctx context.Context, targets []RateTarget, add, remove []string, now int64) (int, error) {
	sel, args := selection(targets)
	var n int
	err := s.tagTx(ctx, func(tx *sql.Tx, _ *db.Queries) error {
		var err error
		if n, err = countSelection(ctx, tx, sel, args); err != nil {
			return err
		}
		for _, name := range remove {
			if _, err := tx.ExecContext(ctx, `DELETE FROM track_tags WHERE tag_id = (SELECT id FROM tags WHERE name = :name)
    AND track_id IN (`+sel+`)`, append(args, sql.Named("name", name))...); err != nil {
				return err
			}
		}
		for _, name := range add {
			if _, err := tx.ExecContext(ctx, `INSERT INTO tags (name, seasonal, created_at) VALUES (?, 0, ?) ON CONFLICT (name) DO NOTHING`,
				name, now); err != nil {
				return err
			}
			if _, err := tx.ExecContext(ctx, `INSERT OR IGNORE INTO track_tags (track_id, tag_id)
SELECT s.id, (SELECT id FROM tags WHERE name = :name) FROM (`+sel+`) s`, append(args, sql.Named("name", name))...); err != nil {
				return err
			}
		}
		if len(add) == 0 {
			return nil
		}
		return checkTrackTags(ctx, tx, sel, args...)
	})
	return n, err
}

// TagSummary reports how many live library tracks the targets cover, and how many of them carry each tag.
func (s *Store) TagSummary(ctx context.Context, targets []RateTarget) (int, []TagCount, error) {
	sel, args := selection(targets)
	rows, err := s.DB.QueryContext(ctx, `WITH sel(id) AS (`+sel+`)
SELECT NULL, (SELECT count(*) FROM sel)
UNION ALL
SELECT g.name, count(*) FROM track_tags tt JOIN tags g ON g.id = tt.tag_id
WHERE tt.track_id IN (SELECT id FROM sel) GROUP BY g.id
ORDER BY 1`, args...)
	if err != nil {
		return 0, nil, err
	}
	defer rows.Close()
	var (
		n      int
		counts = []TagCount{}
	)
	for rows.Next() {
		var (
			name  sql.NullString
			count int
		)
		if err := rows.Scan(&name, &count); err != nil {
			return 0, nil, err
		}
		if !name.Valid {
			n = count
			continue
		}
		counts = append(counts, TagCount{Name: name.String, Tracks: count})
	}
	if err := rows.Err(); err != nil {
		return 0, nil, err
	}
	switch {
	case n == 0:
		return 0, nil, ErrNoTracks
	case n > MaxTagTracks:
		return 0, nil, ErrTooManyTracks
	}
	return n, counts, nil
}

// TrackTags returns the tag names of each track, sorted.
func (s *Store) TrackTags(ctx context.Context, trackIDs []int64) (map[int64][]string, error) {
	out := map[int64][]string{}
	if len(trackIDs) == 0 {
		return out, nil
	}
	ids, err := json.Marshal(trackIDs)
	if err != nil {
		return nil, err
	}
	rows, err := s.DB.QueryContext(ctx, `SELECT tt.track_id, g.name FROM track_tags tt JOIN tags g ON g.id = tt.tag_id
WHERE tt.track_id IN (SELECT value FROM json_each(?)) ORDER BY tt.track_id, g.name`, string(ids))
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var (
			id   int64
			name string
		)
		if err := rows.Scan(&id, &name); err != nil {
			return nil, err
		}
		out[id] = append(out[id], name)
	}
	return out, rows.Err()
}
