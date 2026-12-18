package main

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/spotify"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type resolver struct {
	source.MusicSource
	id    string
	calls []string
	res   map[string]source.Track
	err   map[string]error
}

func (r *resolver) ID() string { return r.id }

func (r *resolver) Resolve(_ context.Context, ref source.TrackRef) (source.Track, error) {
	r.calls = append(r.calls, ref.ID)
	if err := r.err[ref.ID]; err != nil {
		return source.Track{}, err
	}
	t, ok := r.res[ref.ID]
	if !ok {
		return source.Track{}, source.ErrNotFound
	}
	return t, nil
}

type artFixture struct {
	st     *store.Store
	room   int64
	filler *artFiller
	src    *resolver
	sleeps []time.Duration
	denied map[int64]bool
	now    time.Time
	later  []time.Duration
	notes  int
}

func newArtFixture(t *testing.T) *artFixture {
	t.Helper()
	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	room, err := st.CreateRoom(t.Context(), db.CreateRoomParams{Slug: "main", Name: "Main", CreatedAt: 1})
	if err != nil {
		t.Fatal(err)
	}
	fx := &artFixture{st: st, room: room.ID, src: &resolver{id: "spotify", res: map[string]source.Track{}, err: map[string]error{}},
		denied: map[int64]bool{}, now: time.Now()}
	fx.filler = newArtFiller(st, func(_ context.Context, roomID int64, id string) source.MusicSource {
		if id == fx.src.id && !fx.denied[roomID] {
			return fx.src
		}
		return nil
	}, discard())
	fx.filler.now = func() time.Time { return fx.now }
	fx.filler.sleep = func(_ context.Context, d time.Duration) error {
		fx.sleeps = append(fx.sleeps, d)
		fx.now = fx.now.Add(d)
		return nil
	}
	fx.filler.later = func(d time.Duration, _ func()) { fx.later = append(fx.later, d) }
	fx.filler.notify = func() { fx.notes++ }
	return fx
}

func (fx *artFixture) track(t *testing.T, src, ref string, queued bool) int64 {
	t.Helper()
	return fx.queueIn(t, fx.room, src, ref, queued)
}

func (fx *artFixture) queueIn(t *testing.T, room int64, src, ref string, queued bool) int64 {
	t.Helper()
	id, err := admitPending(t.Context(), fx.st, source.Track{Ref: source.TrackRef{Source: src, ID: ref}, Title: ref})
	if err != nil {
		t.Fatal(err)
	}
	if queued {
		if _, err := fx.st.AppendQueueEntry(t.Context(), db.AppendQueueEntryParams{RoomID: room, TrackID: id, Kind: "request", CreatedAt: 1}); err != nil {
			t.Fatal(err)
		}
	}
	return id
}

func (fx *artFixture) art(t *testing.T, id int64) string {
	t.Helper()
	var art sql.NullString
	if err := fx.st.DB.QueryRowContext(t.Context(), `SELECT art_ref FROM tracks WHERE id = ?`, id).Scan(&art); err != nil {
		t.Fatal(err)
	}
	return art.String
}

func withArt(src, ref, art string) source.Track {
	return source.Track{Ref: source.TrackRef{Source: src, ID: ref}, Title: ref, Art: &source.ArtRef{Source: src, ID: art}}
}

func TestArtFillerResolvesQueuedTracksMissingArt(t *testing.T) {
	fx := newArtFixture(t)
	relinked := fx.track(t, "spotify", "old", true)
	gone := fx.track(t, "spotify", "gone", true)
	bare := fx.track(t, "spotify", "bare", true)
	unqueued := fx.track(t, "spotify", "idle", false)
	other := fx.track(t, "subsonic:home", "s1", true)
	fx.track(t, "local", "/music/a.mp3", true)
	fx.src.res["old"] = withArt("spotify", "new", "img-old")
	fx.src.res["idle"] = withArt("spotify", "idle", "img-idle")
	fx.src.res["bare"] = source.Track{Ref: source.TrackRef{Source: "spotify", ID: "bare"}}

	fx.filler.fill(t.Context())
	if fx.notes != 1 {
		t.Fatalf("notified %d times", fx.notes)
	}
	if got := fx.art(t, relinked); got != "img-old" {
		t.Fatalf("relinked track art %q", got)
	}
	for _, id := range []int64{gone, bare, unqueued, other} {
		if got := fx.art(t, id); got != "" {
			t.Fatalf("track %d art %q", id, got)
		}
	}
	if want := []string{"old", "gone", "bare"}; !slices.Equal(fx.src.calls, want) {
		t.Fatalf("resolved %v, want %v", fx.src.calls, want)
	}
	if len(fx.sleeps) != 2 || fx.sleeps[0] != artGap {
		t.Fatalf("spacing %v", fx.sleeps)
	}

	fx.filler.fill(t.Context())
	if len(fx.src.calls) != 3 {
		t.Fatalf("retried within the window: %v", fx.src.calls)
	}
	fx.now = fx.now.Add(artRetry)
	fx.filler.fill(t.Context())
	if want := []string{"old", "gone", "bare", "gone", "bare"}; !slices.Equal(fx.src.calls, want) {
		t.Fatalf("after the window resolved %v, want %v", fx.src.calls, want)
	}
}

func TestArtFillerStopsOnSourceError(t *testing.T) {
	fx := newArtFixture(t)
	fx.track(t, "spotify", "a", true)
	b := fx.track(t, "spotify", "b", true)
	fx.src.err["a"] = errors.New("spotify: quota exceeded")
	fx.src.res["b"] = withArt("spotify", "b", "img-b")
	fx.filler.fill(t.Context())
	if !slices.Equal(fx.src.calls, []string{"a"}) || fx.art(t, b) != "" {
		t.Fatalf("kept going after an error: %v", fx.src.calls)
	}
	fx.filler.fill(t.Context())
	fx.filler.fill(t.Context())
	if len(fx.src.calls) != 1 || !slices.Equal(fx.later, []time.Duration{artBackoff}) {
		t.Fatalf("looked up again during the backoff: calls %v, timers %v", fx.src.calls, fx.later)
	}
	fx.now = fx.now.Add(artBackoff)
	fx.filler.fill(t.Context())
	if fx.art(t, b) != "img-b" {
		t.Fatal("did not carry on after the backoff")
	}
}

func TestArtFillerHonoursRetryAfter(t *testing.T) {
	fx := newArtFixture(t)
	fx.track(t, "spotify", "a", true)
	fx.src.err["a"] = &spotify.APIError{Status: 429, RetryAfter: time.Hour}
	fx.filler.fill(t.Context())
	fx.track(t, "spotify", "b", true)
	fx.filler.fill(t.Context())
	if len(fx.src.calls) != 1 || !slices.Equal(fx.later, []time.Duration{time.Hour}) {
		t.Fatalf("calls %v, timers %v", fx.src.calls, fx.later)
	}
}

func TestArtFillerRespectsRoomsAndBudget(t *testing.T) {
	fx := newArtFixture(t)
	other, err := fx.st.CreateRoom(t.Context(), db.CreateRoomParams{Slug: "venue", Name: "Venue", CreatedAt: 1})
	if err != nil {
		t.Fatal(err)
	}
	fx.denied[other.ID] = true
	blocked := fx.queueIn(t, other.ID, "spotify", "venue-only", true)
	fx.src.res["venue-only"] = withArt("spotify", "venue-only", "img-v")
	for i := range artBatch + 2 {
		fx.track(t, "spotify", fmt.Sprintf("none%02d", i), true)
	}
	last := fx.track(t, "spotify", "late", true)
	fx.src.res["late"] = withArt("spotify", "late", "img-late")
	fx.filler.fill(t.Context())
	if len(fx.src.calls) != artBatch {
		t.Fatalf("one wake made %d lookups", len(fx.src.calls))
	}
	fx.filler.fill(t.Context())
	if fx.art(t, last) != "img-late" {
		t.Fatal("tracks past the first batch were starved")
	}
	if fx.art(t, blocked) != "" || slices.Contains(fx.src.calls, "venue-only") {
		t.Fatal("looked up a track only queued in a room that may not use the source")
	}
	if _, err := fx.st.AppendQueueEntry(t.Context(), db.AppendQueueEntryParams{RoomID: fx.room, TrackID: blocked, Kind: "request", CreatedAt: 1}); err != nil {
		t.Fatal(err)
	}
	fx.filler.fill(t.Context())
	if fx.art(t, blocked) != "img-v" {
		t.Fatal("a track also queued in an allowed room got no art")
	}
}

func TestArtFillerHarvestsSearchResults(t *testing.T) {
	fx := newArtFixture(t)
	known := fx.track(t, "spotify", "k", false)
	has := fx.track(t, "spotify", "h", false)
	if _, err := fx.st.SetTrackArt(t.Context(), db.SetTrackArtParams{ArtRef: sql.NullString{String: "mine", Valid: true}, ID: has}); err != nil {
		t.Fatal(err)
	}
	notified := make(chan struct{}, 1)
	fx.filler.now = time.Now
	fx.filler.notify = func() { notified <- struct{}{} }
	ctx, cancel := context.WithCancel(t.Context())
	defer cancel()
	go fx.filler.run(ctx)
	fx.filler.harvest([]source.Track{
		withArt("spotify", "k", "img-k"),
		withArt("spotify", "h", "img-h"),
		withArt("spotify", "unknown", "img-u"),
		{Ref: source.TrackRef{Source: "spotify", ID: "none"}},
	})
	select {
	case <-notified:
	case <-time.After(5 * time.Second):
		t.Fatal("no notification after harvesting")
	}
	if fx.art(t, known) != "img-k" || fx.art(t, has) != "mine" {
		t.Fatalf("art %q %q", fx.art(t, known), fx.art(t, has))
	}
	if len(fx.src.calls) != 0 {
		t.Fatalf("harvest called the source: %v", fx.src.calls)
	}
}
