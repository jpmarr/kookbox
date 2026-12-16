package main

import (
	"context"
	"path/filepath"
	"testing"
	"time"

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

	stop, err := startLibrary(context.Background(), discard(), st, nil)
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

func TestStartLibraryDisabledWithoutRoots(t *testing.T) {
	t.Setenv("KOOKBOX_MUSIC", "")
	stop, err := startLibrary(context.Background(), discard(), nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	stop()
}
