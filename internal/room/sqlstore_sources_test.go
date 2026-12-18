package room

import (
	"context"
	"database/sql"
	"slices"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/store/db"
)

func addRemote(t *testing.T, st interface {
	UpsertTrack(context.Context, db.UpsertTrackParams) (int64, error)
}, source, ref string) int64 {
	t.Helper()
	id, err := st.UpsertTrack(context.Background(), db.UpsertTrackParams{Source: source, SourceRef: ref, Title: ref, DurationMs: 1000, Now: 1})
	if err != nil {
		t.Fatal(err)
	}
	return id
}

func TestUnconfiguredSourcesNeverFill(t *testing.T) {
	st := openStore(t)
	ctx := t.Context()
	room := createRoom(t, st, "r")
	local := addTracks(t, st, 1, time.Second)[0]
	gone := addRemote(t, st, "subsonic:old", "x1")
	if _, _, err := NewSQLStore(st).Load(ctx, room); err != nil {
		t.Fatal(err)
	}
	s := NewSQLStore(st).WithSources([]string{"local"})
	now := time.UnixMilli(10)
	for range 3 {
		tr, ok, err := s.Draw(ctx, room, DrawOpts{}, now)
		if err != nil || !ok || tr.ID != local {
			t.Fatalf("draw = %+v %v %v, want only track %d", tr, ok, err, local)
		}
		if err := s.Commit(ctx, room, Change{Drawn: []int64{tr.ID}}, now); err != nil {
			t.Fatal(err)
		}
	}
	if cycleOf(t, st, room) < 3 {
		t.Fatalf("cycle %d: the shuffle stalled on track %d from an unconfigured source", cycleOf(t, st, room), gone)
	}
}

func TestLoadReportsEntriesFromUnconfiguredSources(t *testing.T) {
	st := openStore(t)
	ctx := t.Context()
	room := createRoom(t, st, "r")
	local := addTracks(t, st, 1, time.Second)[0]
	gone := addRemote(t, st, "subsonic:old", "x1")
	all := NewSQLStore(st)
	order := []*Entry{
		{Track: Track{ID: local}, Kind: Request, CreatedAt: time.UnixMilli(1)},
		{Track: Track{ID: gone}, Kind: Request, CreatedAt: time.UnixMilli(1)},
	}
	if err := all.Commit(ctx, room, Change{Order: order}, time.UnixMilli(1)); err != nil {
		t.Fatal(err)
	}
	q, dropped, err := all.WithSources([]string{"local"}).Load(ctx, room)
	if err != nil || len(q) != 2 || !slices.Equal(dropped, []int64{order[1].ID}) {
		t.Fatalf("load = %v, gone %v, %v; want the subsonic entry reported gone", q, dropped, err)
	}
	if _, dropped, _ := all.Load(ctx, room); len(dropped) != 0 {
		t.Fatalf("gone %v with every source configured", dropped)
	}
}

func TestPendingTrackIsAdmittedOnCommit(t *testing.T) {
	st := openStore(t)
	ctx := t.Context()
	room := createRoom(t, st, "r")
	if _, err := st.DB.ExecContext(ctx, `INSERT INTO users (id, name, created_at) VALUES ('u1', 'Amy', 1)`); err != nil {
		t.Fatal(err)
	}
	id, err := st.UpsertPendingTrack(ctx, db.UpsertPendingTrackParams{Source: "subsonic:home", SourceRef: "s1", Title: "Song", DurationMs: 1000, Now: 1})
	if err != nil {
		t.Fatal(err)
	}
	s := NewSQLStore(st)
	tr, err := s.Track(ctx, id)
	if err != nil || !tr.Pending || tr.Ref() != "s1" {
		t.Fatalf("pending track = %+v %v", tr, err)
	}
	if got, err := s.TrackID(ctx, "subsonic:home", "s1"); err != nil || got != id {
		t.Fatalf("TrackID = %d %v", got, err)
	}
	if _, ok, _ := s.Draw(ctx, room, DrawOpts{}, time.UnixMilli(2)); ok {
		t.Fatal("a pending track was drawn as filler")
	}
	entry := &Entry{Track: tr, Kind: Request, RequestedBy: "u1", CreatedAt: time.UnixMilli(2)}
	c := Change{Order: []*Entry{entry}, Admitted: []Admission{{TrackID: id, By: "u1", Autoplay: true}}}
	if err := s.Commit(ctx, room, c, time.UnixMilli(5)); err != nil {
		t.Fatal(err)
	}
	c.Admitted[0].By = ""
	if err := s.Commit(ctx, room, Change{Order: []*Entry{entry}, Admitted: c.Admitted}, time.UnixMilli(6)); err != nil {
		t.Fatal(err)
	}
	var admitted, autoplay, addedAt int64
	var by sql.NullString
	if err := st.DB.QueryRowContext(ctx, `SELECT admitted, autoplay, added_by, added_at FROM tracks WHERE id = ?`, id).Scan(&admitted, &autoplay, &by, &addedAt); err != nil {
		t.Fatal(err)
	}
	if admitted != 1 || autoplay != 1 || by.String != "u1" || addedAt != 5 {
		t.Fatalf("admitted %d autoplay %d by %v at %d", admitted, autoplay, by, addedAt)
	}
	var inBag int
	if err := st.DB.QueryRowContext(ctx, `SELECT count(*) FROM shuffle_bag WHERE room_id = ? AND track_id = ? AND cycle = ?`,
		room, id, cycleOf(t, st, room)).Scan(&inBag); err != nil || inBag != 1 {
		t.Fatalf("admitted track in the current cycle: %d %v", inBag, err)
	}
	again, err := st.UpsertPendingTrack(ctx, db.UpsertPendingTrackParams{Source: "subsonic:home", SourceRef: "s1", Title: "Song 2", DurationMs: 1000, Now: 9})
	if err != nil || again != id {
		t.Fatal(err)
	}
	if err := st.DB.QueryRowContext(ctx, `SELECT admitted, autoplay FROM tracks WHERE id = ?`, id).Scan(&admitted, &autoplay); err != nil || admitted != 1 || autoplay != 1 {
		t.Fatalf("re-fetch changed admission: %d %d %v", admitted, autoplay, err)
	}
}

func TestSkippedSourcesStayInTheCycle(t *testing.T) {
	st := openStore(t)
	ctx := t.Context()
	room := createRoom(t, st, "r")
	local := addTracks(t, st, 1, time.Second)[0]
	spot := addRemote(t, st, "spotify", "sp1")
	s := NewSQLStore(st).WithSources([]string{"local", "spotify"})
	if _, _, err := s.Load(ctx, room); err != nil {
		t.Fatal(err)
	}
	skip := DrawOpts{SkipSources: []string{"spotify"}}
	for i := range 3 {
		tr, ok, err := s.Draw(ctx, room, skip, time.UnixMilli(10))
		if err != nil || !ok || tr.ID != local {
			t.Fatalf("draw %d = %+v %v %v, want local track %d", i, tr, ok, err, local)
		}
		playOut(t, s, room, tr)
	}
	tr, ok, err := s.Draw(ctx, room, DrawOpts{}, time.UnixMilli(10))
	if err != nil || !ok || tr.ID != spot {
		t.Fatalf("draw with Spotify playable = %+v %v %v, want %d", tr, ok, err, spot)
	}
}

func TestOnlySkippedSourcesDrawNothing(t *testing.T) {
	st := openStore(t)
	ctx := t.Context()
	room := createRoom(t, st, "r")
	addRemote(t, st, "spotify", "sp1")
	s := NewSQLStore(st).WithSources([]string{"local", "spotify"})
	if _, _, err := s.Load(ctx, room); err != nil {
		t.Fatal(err)
	}
	before := cycleOf(t, st, room)
	if tr, ok, err := s.Draw(ctx, room, DrawOpts{SkipSources: []string{"spotify"}}, time.UnixMilli(10)); err != nil || ok {
		t.Fatalf("draw = %+v %v %v, want nothing", tr, ok, err)
	}
	if got := cycleOf(t, st, room); got != before {
		t.Fatalf("cycle rolled from %d to %d with nothing drawable", before, got)
	}
}
