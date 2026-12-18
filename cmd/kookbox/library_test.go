package main

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/library"
	"github.com/jpmarr/kookbox/internal/library/fixture"
	"github.com/jpmarr/kookbox/internal/store"
)

func TestStartLibraryScansAndStops(t *testing.T) {
	music := t.TempDir()
	if err := fixture.Write(music, fixture.Track{Path: "A/B/01.mp3", Title: "Wired", Duration: time.Minute}); err != nil {
		t.Fatal(err)
	}
	t.Setenv("KOOKBOX_MUSIC", music)
	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer st.Close()

	stop, err := startLibrary(context.Background(), discard(), st, nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	deadline := time.Now().Add(5 * time.Second)
	for {
		hits, err := st.SearchTracks(t.Context(), store.SearchOpts{Query: "wired", Limit: 1})
		if err != nil {
			t.Fatal(err)
		}
		if len(hits) == 1 {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("library never indexed the file")
		}
		time.Sleep(10 * time.Millisecond)
	}
	stopped := make(chan struct{})
	go func() { stop(); close(stopped) }()
	select {
	case <-stopped:
	case <-time.After(5 * time.Second):
		t.Fatal("stop did not return")
	}
}

func TestStartLibraryWithoutRootsHidesLocalTracks(t *testing.T) {
	music := t.TempDir()
	if err := fixture.Write(music, fixture.Track{Path: "A/B/01.mp3", Title: "Wired", Duration: time.Minute}); err != nil {
		t.Fatal(err)
	}
	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer st.Close()
	lib, err := library.New(st, library.Options{Roots: []string{music}, Logger: discard()})
	if err != nil {
		t.Fatal(err)
	}
	root, err := filepath.EvalSymlinks(music)
	if err != nil {
		t.Fatal(err)
	}
	if res, err := lib.Scanner().Scan(t.Context(), root); err != nil || res.Added != 1 {
		t.Fatalf("scan %+v, %v", res, err)
	}

	t.Setenv("KOOKBOX_MUSIC", "")
	changed := 0
	stop, err := startLibrary(context.Background(), discard(), st, func() { changed++ }, nil)
	if err != nil {
		t.Fatal(err)
	}
	stop()
	hits, err := st.SearchTracks(t.Context(), store.SearchOpts{Query: "wired", Limit: 1})
	if err != nil || len(hits) != 0 || changed != 1 {
		t.Fatalf("hits %v, changes %d, err %v; want the track hidden and one change", hits, changed, err)
	}
}
