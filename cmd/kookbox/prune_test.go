package main

import (
	"context"
	"path/filepath"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/library/fixture"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/store"
)

type cueRecorder struct {
	mu   sync.Mutex
	cued []int64
	seen chan struct{}
}

type recordingPlayer struct {
	room.Player
	rec *cueRecorder
}

func (p recordingPlayer) Cue(it *room.Item) {
	if it != nil {
		p.rec.mu.Lock()
		p.rec.cued = append(p.rec.cued, it.Track.ID)
		p.rec.mu.Unlock()
		select {
		case p.rec.seen <- struct{}{}:
		default:
		}
	}
	p.Player.Cue(it)
}

func (r *cueRecorder) players(slug string, emit func(room.PlayerEvent)) (room.Player, func(), error) {
	p, stop, err := room.TimerPlayers(slug, emit)
	return recordingPlayer{p, r}, stop, err
}

func (r *cueRecorder) ids() []int64 {
	r.mu.Lock()
	defer r.mu.Unlock()
	return append([]int64(nil), r.cued...)
}

func boot(t *testing.T, st *store.Store, music string, until func(*cueRecorder) bool) []int64 {
	t.Helper()
	t.Setenv("KOOKBOX_MUSIC", music)
	ctx, cancel := context.WithCancel(t.Context())
	defer cancel()
	var reg atomic.Pointer[room.Registry]
	stopLibrary, err := startLibrary(ctx, discard(), st, func() {
		if r := reg.Load(); r != nil {
			r.LibraryChanged()
		}
	}, nil)
	if err != nil {
		t.Fatal(err)
	}
	defer stopLibrary()
	rec := &cueRecorder{seen: make(chan struct{}, 1)}
	r := room.NewRegistry(room.RegistryConfig{Rooms: st, Store: room.NewSQLStore(st), Players: rec.players, Logger: discard()})
	if err := r.Start(ctx); err != nil {
		t.Fatal(err)
	}
	reg.Store(r)
	r.LibraryChanged()
	deadline := time.After(10 * time.Second)
	for !until(rec) {
		select {
		case <-rec.seen:
		case <-deadline:
			t.Fatalf("gave up waiting; cued %v", rec.ids())
		}
	}
	cancel()
	r.Wait()
	return rec.ids()
}

func TestRemovedRootIsNeverCuedAfterRestart(t *testing.T) {
	a, b := t.TempDir(), t.TempDir()
	for _, f := range []struct {
		root string
		tr   fixture.Track
	}{
		{a, fixture.Track{Path: "A/01.mp3", Title: "Old One", Duration: time.Minute}},
		{a, fixture.Track{Path: "A/02.mp3", Title: "Old Two", Duration: time.Minute}},
		{b, fixture.Track{Path: "B/01.mp3", Title: "New One", Duration: time.Minute}},
	} {
		if err := fixture.Write(f.root, f.tr); err != nil {
			t.Fatal(err)
		}
	}
	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer st.Close()
	underA := func(id int64) bool {
		var ref string
		if err := st.DB.QueryRow("SELECT source_ref FROM tracks WHERE id = ?", id).Scan(&ref); err != nil {
			t.Fatal(err)
		}
		return strings.Contains(filepath.ToSlash(ref), "/A/")
	}

	first := boot(t, st, a, func(r *cueRecorder) bool { return len(r.ids()) > 0 })
	if !underA(first[0]) {
		t.Fatalf("first boot cued %v, want a track from the old root", first)
	}

	second := boot(t, st, b, func(r *cueRecorder) bool { return len(r.ids()) > 0 })
	for _, id := range second {
		if underA(id) {
			t.Fatalf("cued track %d from the removed root; cued %v", id, second)
		}
	}
}
