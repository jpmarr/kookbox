package store

import (
	"cmp"
	"context"
	"database/sql"
	"errors"
	"fmt"
	"slices"
	"strconv"
	"strings"
	"time"
)

// Entity is what a chart ranks, or what a drill-down chart's parent is.
type Entity int

// Chart entities. EntityNone as a parent marks a top-level chart.
const (
	EntityNone Entity = iota
	EntityTrack
	EntityUser
	EntityAlbum
	EntityArtist
)

// Chart is a code-defined ranking over a room's play events. Name may hold {0}, filled with the parent's name.
type Chart struct {
	ID      string
	Name    string
	Entity  Entity
	Parent  Entity
	DrillTo []string
	Length  int
	run     func(ctx context.Context, s *Store, q chartQuery) ([]ChartEntry, error)
}

// ChartEntry is one ranked row; tracks carry their source and public ref.
type ChartEntry struct {
	Rank                               int
	ID                                 string
	Source                             string
	Ref                                string
	Name                               string
	Detail                             string
	Caption                            string
	Value                              float64
	Artist, Album, ArtID, ArtRev, Link string
}

type chartQuery struct {
	room   int64
	parent string
	loc    *time.Location
	limit  int
}

// Chart lookup errors.
var (
	ErrNoChart   = errors.New("store: unknown chart")
	ErrBadParent = errors.New("store: unknown chart parent")
)

const chartLength = 20

var charts = []Chart{
	{ID: "top-requesters", Name: "All Time Highest Requesters", Entity: EntityUser, DrillTo: []string{"user-requests"}, Length: chartLength,
		run: userCounts("requested", "", counted("request"))},
	{ID: "top-requested-tracks", Name: "Highest Requested Tracks", Entity: EntityTrack, DrillTo: []string{"track-requesters"}, Length: chartLength,
		run: trackCounts("requested", false, counted("request"))},
	{ID: "requests-in-a-day", Name: "Highest Requests In a Day", Entity: EntityUser, DrillTo: []string{"user-requests"}, Length: chartLength,
		run: busiestDays},
	{ID: "user-requests", Name: "{0}'s Requests", Entity: EntityTrack, Parent: EntityUser, DrillTo: []string{"track-requesters"}, Length: chartLength,
		run: trackCounts("requested", true, counted("request"))},
	{ID: "track-requesters", Name: "Users Requesting {0}", Entity: EntityUser, Parent: EntityTrack, DrillTo: []string{"user-requests"}, Length: chartLength,
		run: userCounts("requested", "pe.track_id = :parent", counted("request"))},
	{ID: "most-voted-off", Name: "Most Voted-Off Tracks", Entity: EntityTrack, DrillTo: []string{"track-requesters"}, Length: chartLength,
		run: trackCounts("voted_off", false, votedOff)},
	{ID: "narky", Name: "Narky Chart", Entity: EntityUser, DrillTo: []string{"user-requests"}, Length: chartLength,
		run: narky},
}

// Charts lists every chart in display order.
func Charts() []Chart { return slices.Clone(charts) }

// Chart ranks a room's play events for chartID, drilling into parentID.
func (s *Store) Chart(ctx context.Context, roomID int64, chartID, parentID string, loc *time.Location) (Chart, string, []ChartEntry, error) {
	i := slices.IndexFunc(charts, func(c Chart) bool { return c.ID == chartID })
	if i < 0 {
		return Chart{}, "", nil, ErrNoChart
	}
	c := charts[i]
	title := c.Name
	if c.Parent != EntityNone {
		name, err := s.parentName(ctx, roomID, c.Parent, parentID)
		if err != nil {
			return c, "", nil, err
		}
		title = strings.ReplaceAll(title, "{0}", name)
	}
	if loc == nil {
		loc = time.Local
	}
	entries, err := c.run(ctx, s, chartQuery{room: roomID, parent: parentID, loc: loc, limit: c.Length})
	if err != nil {
		return c, "", nil, err
	}
	rank(entries)
	return c, title, entries, nil
}

func (s *Store) parentName(ctx context.Context, roomID int64, e Entity, id string) (string, error) {
	var query string
	switch e {
	case EntityUser:
		query = `SELECT u.name FROM users u WHERE u.id = :parent AND (
    EXISTS (SELECT 1 FROM memberships m WHERE m.room_id = :room AND m.user_id = u.id)
    OR EXISTS (SELECT 1 FROM play_events pe WHERE pe.room_id = :room AND pe.kind <> 'rated'
        AND (pe.user_id = u.id OR pe.subject_user_id = u.id)))`
	case EntityTrack:
		n, err := strconv.ParseInt(id, 10, 64)
		if err != nil || n <= 0 {
			return "", ErrBadParent
		}
		query = `SELECT t.title FROM tracks t WHERE t.id = :parent AND t.admitted = 1
    AND EXISTS (SELECT 1 FROM play_events pe WHERE pe.room_id = :room AND pe.track_id = t.id AND pe.kind <> 'rated')`
	default:
		return "", ErrBadParent
	}
	var name string
	err := s.DB.QueryRowContext(ctx, query, sql.Named("parent", id), sql.Named("room", roomID)).Scan(&name)
	if errors.Is(err, sql.ErrNoRows) {
		return "", ErrBadParent
	}
	return name, err
}

func counted(noun string) func(n int) string {
	return func(n int) string { return plural(n, noun) }
}

func votedOff(n int) string {
	if n == 1 {
		return "voted off once"
	}
	return fmt.Sprintf("voted off %d times", n)
}

func plural(n int, noun string) string {
	if n == 1 {
		return "1 " + noun
	}
	return fmt.Sprintf("%d %ss", n, noun)
}

func userCounts(kind, cond string, caption func(int) string) func(context.Context, *Store, chartQuery) ([]ChartEntry, error) {
	if cond != "" {
		cond = " AND " + cond
	}
	query := `SELECT u.id, u.name, count(*) AS n FROM play_events pe JOIN users u ON u.id = pe.user_id
WHERE pe.room_id = :room AND pe.kind = :kind` + cond + `
GROUP BY u.id ORDER BY n DESC, u.name, u.id LIMIT :lim`
	return func(ctx context.Context, s *Store, q chartQuery) ([]ChartEntry, error) {
		rows, err := s.DB.QueryContext(ctx, query,
			sql.Named("room", q.room), sql.Named("kind", kind), sql.Named("parent", q.parent), sql.Named("lim", q.limit))
		if err != nil {
			return nil, err
		}
		defer rows.Close()
		var out []ChartEntry
		for rows.Next() {
			var e ChartEntry
			var n int
			if err := rows.Scan(&e.ID, &e.Name, &n); err != nil {
				return nil, err
			}
			e.Value, e.Caption = float64(n), caption(n)
			out = append(out, e)
		}
		return out, rows.Err()
	}
}

func trackCounts(kind string, byParent bool, caption func(int) string) func(context.Context, *Store, chartQuery) ([]ChartEntry, error) {
	cond := ""
	if byParent {
		cond = " AND pe.user_id = :parent"
	}
	query := `SELECT t.id, t.source, t.source_ref, t.title, coalesce(ar.name, ''), coalesce(al.title, ''),
    t.art_ref, t.album_id, al.art_path, al.art_rev, count(*) AS n
FROM play_events pe JOIN tracks t ON t.id = pe.track_id
LEFT JOIN artists ar ON ar.id = t.artist_id LEFT JOIN albums al ON al.id = t.album_id
WHERE pe.room_id = :room AND pe.kind = :kind AND t.admitted = 1` + cond + `
GROUP BY t.id ORDER BY n DESC, t.title, t.id LIMIT :lim`
	return func(ctx context.Context, s *Store, q chartQuery) ([]ChartEntry, error) {
		rows, err := s.DB.QueryContext(ctx, query,
			sql.Named("room", q.room), sql.Named("kind", kind), sql.Named("parent", q.parent), sql.Named("lim", q.limit))
		if err != nil {
			return nil, err
		}
		defer rows.Close()
		var out []ChartEntry
		for rows.Next() {
			var e ChartEntry
			var id int64
			var artRef, artPath, artRev sql.NullString
			var albumID sql.NullInt64
			var n int
			if err := rows.Scan(&id, &e.Source, &e.Ref, &e.Name, &e.Artist, &e.Album, &artRef, &albumID, &artPath, &artRev, &n); err != nil {
				return nil, err
			}
			e.ID = strconv.FormatInt(id, 10)
			e.Link = SourceLink(e.Source, e.Ref)
			if e.Source == localSource {
				e.Ref = e.ID
			}
			e.ArtID, e.ArtRev = TrackArtID(e.Source, artRef, albumID, artPath), TrackArtRev(e.Source, artRev)
			e.Detail = joinNonEmpty(" — ", e.Artist, e.Album)
			e.Value, e.Caption = float64(n), caption(n)
			out = append(out, e)
		}
		return out, rows.Err()
	}
}

func joinNonEmpty(sep string, parts ...string) string {
	return strings.Join(slices.DeleteFunc(parts, func(p string) bool { return p == "" }), sep)
}

func busiestDays(ctx context.Context, s *Store, q chartQuery) ([]ChartEntry, error) {
	rows, err := s.DB.QueryContext(ctx, `SELECT u.id, u.name, pe.at FROM play_events pe JOIN users u ON u.id = pe.user_id
WHERE pe.room_id = :room AND pe.kind = 'requested' ORDER BY pe.at, pe.id`, sql.Named("room", q.room))
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	type day struct {
		user string
		date string
	}
	type best struct {
		entry ChartEntry
		day   time.Time
		n     int
	}
	counts := map[day]int{}
	users := map[string]*best{}
	var order []string
	for rows.Next() {
		var id, name string
		var at int64
		if err := rows.Scan(&id, &name, &at); err != nil {
			return nil, err
		}
		local := time.UnixMilli(at).In(q.loc)
		d := day{id, local.Format(time.DateOnly)}
		counts[d]++
		b := users[id]
		if b == nil {
			b = &best{entry: ChartEntry{ID: id, Name: name}}
			users[id] = b
			order = append(order, id)
		}
		if counts[d] > b.n {
			b.n, b.day = counts[d], local
		}
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	out := make([]ChartEntry, 0, len(order))
	for _, id := range order {
		b := users[id]
		b.entry.Value = float64(b.n)
		b.entry.Caption = plural(b.n, "request") + " on " + b.day.Format("Mon 2 Jan 2006")
		out = append(out, b.entry)
	}
	return top(out, q.limit), nil
}

const minHeard = time.Second

// narky ranks requesters by tears per second: their requests someone else skipped or voted off, over the time
// their requests played.
func narky(ctx context.Context, s *Store, q chartQuery) ([]ChartEntry, error) {
	rows, err := s.DB.QueryContext(ctx, `WITH tears AS (
    SELECT subject_user_id AS uid, count(*) AS n FROM play_events
    WHERE room_id = :room AND kind IN ('skipped', 'voted_off') AND subject_user_id IS NOT NULL
        AND (user_id IS NULL OR user_id <> subject_user_id)
    GROUP BY subject_user_id
), heard AS (
    SELECT subject_user_id AS uid, sum(coalesce(json_extract(data, '$.duration_ms'), 0)) AS ms FROM play_events
    WHERE room_id = :room AND kind = 'played' AND subject_user_id IS NOT NULL
    GROUP BY subject_user_id
)
SELECT u.id, u.name, tears.n, coalesce(heard.ms, 0) FROM tears JOIN users u ON u.id = tears.uid
LEFT JOIN heard ON heard.uid = tears.uid`, sql.Named("room", q.room))
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []ChartEntry
	for rows.Next() {
		var e ChartEntry
		var n int
		var ms int64
		if err := rows.Scan(&e.ID, &e.Name, &n, &ms); err != nil {
			return nil, err
		}
		heard := max(time.Duration(ms)*time.Millisecond, minHeard)
		rate := sigFigs(float64(n) / heard.Seconds())
		e.Value = rate
		e.Caption = fmt.Sprintf("%s is shedding, on average, %s per second", e.Name, tears(rate))
		out = append(out, e)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return top(out, q.limit), nil
}

func sigFigs(v float64) float64 {
	r, _ := strconv.ParseFloat(strconv.FormatFloat(v, 'e', 1, 64), 64)
	return r
}

func tears(rate float64) string {
	s := strconv.FormatFloat(rate, 'f', -1, 64)
	if rate == 1 {
		return s + " tear"
	}
	return s + " tears"
}

func top(entries []ChartEntry, limit int) []ChartEntry {
	slices.SortStableFunc(entries, func(a, b ChartEntry) int {
		return cmp.Or(cmp.Compare(b.Value, a.Value), cmp.Compare(a.Name, b.Name), cmp.Compare(a.ID, b.ID))
	})
	return entries[:min(len(entries), limit)]
}

func rank(entries []ChartEntry) {
	for i := range entries {
		if i > 0 && entries[i].Value == entries[i-1].Value {
			entries[i].Rank = entries[i-1].Rank
		} else {
			entries[i].Rank = i + 1
		}
	}
}
