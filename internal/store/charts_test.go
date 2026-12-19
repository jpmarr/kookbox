package store

import (
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"strconv"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/store/db"
)

type chartFixture struct {
	s                        *Store
	room, other              int64
	t1, t2, t3, t4, t5, t6   int64
	artistX, artistY, albumP int64
	ny                       *time.Location
	day1                     time.Time
}

func nullText(s string) sql.NullString { return sql.NullString{String: s, Valid: s != ""} }

func (f *chartFixture) log(t *testing.T, room int64, kind string, track int64, by, subject string, at time.Time, data map[string]any) {
	t.Helper()
	var raw sql.NullString
	if data != nil {
		b, _ := json.Marshal(data)
		raw = nullText(string(b))
	}
	if _, err := f.s.AppendPlayEvent(t.Context(), db.AppendPlayEventParams{
		RoomID: room, TrackID: sql.NullInt64{Int64: track, Valid: track != 0}, UserID: nullText(by), SubjectUserID: nullText(subject),
		Kind: kind, At: at.UnixMilli(), Data: raw,
	}); err != nil {
		t.Fatal(err)
	}
}

func (f *chartFixture) request(t *testing.T, room, track int64, by string, at time.Time) {
	t.Helper()
	f.log(t, room, "requested", track, by, by, at, map[string]any{"dedication": false, "locked": false})
}

func (f *chartFixture) played(t *testing.T, track int64, subject string, ms int64) {
	t.Helper()
	f.log(t, f.room, "played", track, "", subject, f.day1, map[string]any{"duration_ms": ms})
}

func newChartFixture(t *testing.T) *chartFixture {
	t.Helper()
	s := openTemp(t)
	ctx := t.Context()
	f := &chartFixture{s: s}
	var err error
	if f.ny, err = time.LoadLocation("America/New_York"); err != nil {
		t.Fatal(err)
	}
	f.day1 = time.Date(2026, 1, 5, 12, 0, 0, 0, f.ny)
	day2 := f.day1.AddDate(0, 0, 1)
	for _, slug := range []string{"lounge", "attic"} {
		r, err := s.CreateRoom(ctx, db.CreateRoomParams{Slug: slug, Name: slug, CreatedAt: 1})
		if err != nil {
			t.Fatal(err)
		}
		if slug == "lounge" {
			f.room = r.ID
		} else {
			f.other = r.ID
		}
	}
	for _, u := range []string{"amy", "bob", "cat", "dan", "eve"} {
		if _, err := s.DB.ExecContext(ctx, `INSERT INTO users (id, name, created_at) VALUES (?, ?, 1)`, u, string(u[0]-32)+u[1:]); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := s.DB.ExecContext(ctx, `INSERT INTO memberships (room_id, user_id, role, created_at) VALUES (?, 'dan', 'listener', 1)`, f.room); err != nil {
		t.Fatal(err)
	}
	f.t1 = seedTrack(t, s, "/m/a.mp3", "Alpha", "X", "P")
	f.t2 = seedTrack(t, s, "/m/b.mp3", "Beta", "X", "P")
	f.t3 = seedTrack(t, s, "/m/c.mp3", "Gamma", "Y", "Q")
	f.t5 = seedTrack(t, s, "/m/e.mp3", "Epsilon", "Y", "Q")
	f.t6 = seedTrack(t, s, "/m/f.mp3", "Zeta", "Y", "Q")
	if _, err := s.DB.ExecContext(ctx, `UPDATE tracks SET admitted = 0 WHERE id = ?`, f.t6); err != nil {
		t.Fatal(err)
	}
	if err := s.DB.QueryRowContext(ctx, `SELECT artist_id, album_id FROM tracks WHERE id = ?`, f.t1).Scan(&f.artistX, &f.albumP); err != nil {
		t.Fatal(err)
	}
	if err := s.DB.QueryRowContext(ctx, `SELECT artist_id FROM tracks WHERE id = ?`, f.t3).Scan(&f.artistY); err != nil {
		t.Fatal(err)
	}
	if f.t4, err = s.UpsertTrack(ctx, db.UpsertTrackParams{Source: "spotify", SourceRef: "spotify:track:4", Title: "Delta",
		ArtistID: valid(f.artistY), Now: 1}); err != nil {
		t.Fatal(err)
	}

	f.request(t, f.room, f.t1, "amy", f.day1)
	f.request(t, f.room, f.t1, "amy", f.day1.Add(time.Hour))
	f.request(t, f.room, f.t2, "amy", f.day1.Add(2*time.Hour))
	f.request(t, f.room, f.t1, "amy", day2)
	f.request(t, f.room, f.t6, "amy", day2)
	f.request(t, f.room, f.t3, "bob", time.Date(2026, 1, 5, 23, 30, 0, 0, f.ny))
	f.request(t, f.room, f.t3, "bob", time.Date(2026, 1, 6, 0, 30, 0, 0, f.ny))
	f.request(t, f.room, f.t4, "bob", day2.Add(-2*time.Hour))
	f.request(t, f.room, f.t2, "cat", f.day1)
	f.request(t, f.room, f.t2, "cat", day2)

	f.played(t, f.t1, "amy", 200_000)
	f.log(t, f.room, "skipped", f.t1, "bob", "amy", f.day1, map[string]any{"current": true})
	f.played(t, f.t2, "cat", 100_000)
	f.log(t, f.room, "voted_off", f.t2, "amy", "cat", f.day1, nil)
	f.log(t, f.room, "voted_off", f.t2, "cat", "cat", f.day1, nil)
	f.log(t, f.room, "skipped", f.t3, "bob", "bob", f.day1, nil)
	f.log(t, f.room, "voted_off", f.t3, "cat", "bob", f.day1, nil)
	f.played(t, f.t4, "", 90_000)
	f.log(t, f.room, "rated", f.t1, "amy", "amy", f.day1, map[string]any{"stars": 3})

	for range 5 {
		f.request(t, f.other, f.t3, "amy", f.day1)
	}
	f.request(t, f.other, f.t5, "eve", f.day1)
	f.log(t, f.other, "voted_off", f.t5, "amy", "eve", f.day1, nil)
	f.log(t, f.room, "rated", f.t5, "eve", "eve", f.day1, map[string]any{"stars": 1})
	return f
}

func (f *chartFixture) chart(t *testing.T, id, parent string) (string, []ChartEntry) {
	t.Helper()
	_, title, entries, err := f.s.Chart(t.Context(), f.room, id, parent, f.ny)
	if err != nil {
		t.Fatalf("chart %s(%s): %v", id, parent, err)
	}
	return title, entries
}

func row(rank int, id, name, caption string) string {
	return fmt.Sprintf("%d %s %s: %s", rank, id, name, caption)
}

func rows(entries []ChartEntry) []string {
	out := make([]string, len(entries))
	for i, e := range entries {
		out[i] = row(e.Rank, e.ID, e.Name, e.Caption)
	}
	return out
}

func wantRows(t *testing.T, title string, got []ChartEntry, want ...string) {
	t.Helper()
	g := rows(got)
	if len(g) != len(want) {
		t.Fatalf("%s:\n got %q\nwant %q", title, g, want)
	}
	for i := range g {
		if g[i] != want[i] {
			t.Fatalf("%s row %d:\n got %q\nwant %q", title, i, g[i], want[i])
		}
	}
}

func id(n int64) string { return strconv.FormatInt(n, 10) }

func TestTopRequesters(t *testing.T) {
	f := newChartFixture(t)
	title, got := f.chart(t, "top-requesters", "")
	if title != "All Time Highest Requesters" {
		t.Errorf("title %q", title)
	}
	wantRows(t, title, got,
		row(1, "amy", "Amy", "5 requests"),
		row(2, "bob", "Bob", "3 requests"),
		row(3, "cat", "Cat", "2 requests"))
}

func TestHighestRequestedTracksRankTies(t *testing.T) {
	f := newChartFixture(t)
	title, got := f.chart(t, "top-requested-tracks", "")
	wantRows(t, title, got,
		row(1, id(f.t1), "Alpha", "3 requests"),
		row(1, id(f.t2), "Beta", "3 requests"),
		row(3, id(f.t3), "Gamma", "2 requests"),
		row(4, id(f.t4), "Delta", "1 request"))
	if e := got[0]; e.Source != "local" || e.Ref != id(f.t1) || e.Detail != "X — P" {
		t.Errorf("local entry %+v: want the library id as ref, never the file path", e)
	}
	if e := got[3]; e.Source != "spotify" || e.Ref != "spotify:track:4" || e.Detail != "Y" {
		t.Errorf("remote entry %+v", e)
	}
}

func TestHighestRequestsInADayUsesTheRoomZone(t *testing.T) {
	f := newChartFixture(t)
	title, got := f.chart(t, "requests-in-a-day", "")
	wantRows(t, title, got,
		row(1, "amy", "Amy", "3 requests on Mon 5 Jan 2026"),
		row(2, "bob", "Bob", "2 requests on Tue 6 Jan 2026"),
		row(3, "cat", "Cat", "1 request on Mon 5 Jan 2026"))

	_, _, utc, err := f.s.Chart(t.Context(), f.room, "requests-in-a-day", "", time.UTC)
	if err != nil {
		t.Fatal(err)
	}
	if utc[1].ID != "bob" || utc[1].Value != 3 {
		t.Fatalf("in UTC bob's requests share one day: %q", rows(utc))
	}
}

func TestDrillDowns(t *testing.T) {
	f := newChartFixture(t)
	title, got := f.chart(t, "user-requests", "amy")
	if title != "Amy's Requests" {
		t.Errorf("title %q", title)
	}
	wantRows(t, title, got,
		row(1, id(f.t1), "Alpha", "3 requests"),
		row(2, id(f.t2), "Beta", "1 request"))

	title, got = f.chart(t, "track-requesters", id(f.t2))
	if title != "Users Requesting Beta" {
		t.Errorf("title %q", title)
	}
	wantRows(t, title, got,
		row(1, "cat", "Cat", "2 requests"),
		row(2, "amy", "Amy", "1 request"))

	title, got = f.chart(t, "user-requests", "dan")
	if title != "Dan's Requests" || len(got) != 0 {
		t.Errorf("a member with no requests: %q %q", title, rows(got))
	}
}

func TestMostVotedOff(t *testing.T) {
	f := newChartFixture(t)
	title, got := f.chart(t, "most-voted-off", "")
	wantRows(t, title, got,
		row(1, id(f.t2), "Beta", "voted off 2 times"),
		row(2, id(f.t3), "Gamma", "voted off once"))
}

func TestNarkyChart(t *testing.T) {
	f := newChartFixture(t)
	title, got := f.chart(t, "narky", "")
	wantRows(t, title, got,
		row(1, "bob", "Bob", "Bob is shedding, on average, 1 tear per second"),
		row(2, "cat", "Cat", "Cat is shedding, on average, 0.01 tears per second"),
		row(3, "amy", "Amy", "Amy is shedding, on average, 0.005 tears per second"))
}

func TestNarkyRoundsToTwoFigures(t *testing.T) {
	for _, c := range []struct {
		rate float64
		want string
	}{
		{1, "1 tear"}, {2, "2 tears"}, {1.04, "1 tear"}, {0.000049999, "0.00005 tears"}, {12.345, "12 tears"}, {0.00028123, "0.00028 tears"},
	} {
		if got := tears(sigFigs(c.rate)); got != c.want {
			t.Errorf("tears(%v) = %q, want %q", c.rate, got, c.want)
		}
	}
}

func TestChartErrors(t *testing.T) {
	f := newChartFixture(t)
	ctx := t.Context()
	for name, c := range map[string]struct {
		chart, parent string
		want          error
	}{
		"unknown chart":             {"nope", "", ErrNoChart},
		"missing parent":            {"user-requests", "", ErrBadParent},
		"user from another room":    {"user-requests", "eve", ErrBadParent},
		"unknown user":              {"user-requests", "zed", ErrBadParent},
		"track never seen here":     {"track-requesters", id(f.t5), ErrBadParent},
		"pending track":             {"track-requesters", id(f.t6), ErrBadParent},
		"track parent not a number": {"track-requesters", "/m/a.mp3", ErrBadParent},
	} {
		if _, _, _, err := f.s.Chart(ctx, f.room, c.chart, c.parent, f.ny); !errors.Is(err, c.want) {
			t.Errorf("%s: %v, want %v", name, err, c.want)
		}
	}
}

func TestChartsCatalogue(t *testing.T) {
	ids := map[string]Chart{}
	for _, c := range Charts() {
		ids[c.ID] = c
	}
	for _, c := range Charts() {
		for _, d := range c.DrillTo {
			target, ok := ids[d]
			if !ok || target.Parent != c.Entity {
				t.Errorf("%s drills to %s, whose parent is not a %v", c.ID, d, c.Entity)
			}
		}
	}
}

func TestStatsRollUps(t *testing.T) {
	f := newChartFixture(t)
	ctx := t.Context()
	for name, c := range map[string]struct {
		get  func() (Stats, error)
		want Stats
	}{
		"track":      {func() (Stats, error) { return f.s.TrackStats(ctx, f.room, f.t2) }, Stats{Played: 1, Requested: 3, VotedOff: 2}},
		"album":      {func() (Stats, error) { return f.s.AlbumStats(ctx, f.room, f.albumP) }, Stats{Played: 2, Requested: 6, Skipped: 1, VotedOff: 2}},
		"artist":     {func() (Stats, error) { return f.s.ArtistStats(ctx, f.room, f.artistY) }, Stats{Played: 1, Requested: 4, Skipped: 1, VotedOff: 1}},
		"user":       {func() (Stats, error) { return f.s.UserStats(ctx, f.room, "amy") }, Stats{Played: 1, Requested: 5, Skipped: 1}},
		"other room": {func() (Stats, error) { return f.s.UserStats(ctx, f.other, "amy") }, Stats{Requested: 5}},
	} {
		got, err := c.get()
		if err != nil || got != c.want {
			t.Errorf("%s: %+v, %v; want %+v", name, got, err, c.want)
		}
	}
}

func TestTrackChartArt(t *testing.T) {
	f := newChartFixture(t)
	ctx := t.Context()
	if _, err := f.s.DB.ExecContext(ctx, `UPDATE albums SET art_path = '/m/p.jpg', art_rev = 'r1' WHERE id = ?`, f.albumP); err != nil {
		t.Fatal(err)
	}
	if _, err := f.s.DB.ExecContext(ctx, `UPDATE tracks SET art_ref = 'img4' WHERE id = ?`, f.t4); err != nil {
		t.Fatal(err)
	}
	_, got := f.chart(t, "top-requested-tracks", "")
	type art struct{ artist, album, id, rev, link string }
	want := map[string]art{
		id(f.t1): {"X", "P", id(f.albumP), "r1", ""},
		id(f.t3): {"Y", "Q", "", "", ""},
		id(f.t4): {"Y", "", "img4", "", "https://open.spotify.com/track/spotify:track:4"},
	}
	for _, e := range got {
		w, ok := want[e.ID]
		if !ok {
			continue
		}
		if g := (art{e.Artist, e.Album, e.ArtID, e.ArtRev, e.Link}); g != w {
			t.Errorf("%s: got %+v, want %+v", e.Name, g, w)
		}
	}
}
