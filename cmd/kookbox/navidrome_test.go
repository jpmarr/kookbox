package main

import (
	"cmp"
	"fmt"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"sync"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/mixer"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/local"
	"github.com/jpmarr/kookbox/internal/source/subsonic"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func TestNavidromeThroughTheMixer(t *testing.T) {
	raw, key := os.Getenv("KOOKBOX_NAVIDROME_URL"), os.Getenv("KOOKBOX_NAVIDROME_API_KEY")
	if raw == "" || key == "" {
		if os.Getenv("KOOKBOX_REQUIRE_NAVIDROME") == "1" {
			t.Fatal("KOOKBOX_NAVIDROME_URL and KOOKBOX_NAVIDROME_API_KEY are required")
		}
		t.Skip("no Navidrome; run scripts/navidrome-it.sh")
	}
	ffmpeg, err := exec.LookPath(cmp.Or(os.Getenv("KOOKBOX_FFMPEG"), "ffmpeg"))
	if err != nil {
		t.Fatal("ffmpeg is required")
	}
	u, err := url.Parse(raw)
	if err != nil {
		t.Fatal(err)
	}
	nav := subsonic.New(subsonic.Config{Name: "it", BaseURL: u, APIKey: subsonic.Secret(key), FFmpeg: ffmpeg})
	res, err := nav.Search(t.Context(), source.Query{Text: "Sine 1"}, source.Page{Limit: 1})
	if err != nil || len(res.Tracks) != 1 {
		t.Fatalf("search: %+v %v", res, err)
	}
	song := res.Tracks[0]

	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer st.Close()
	id, err := st.UpsertTrack(t.Context(), db.UpsertTrackParams{
		Source: nav.ID(), SourceRef: song.Ref.ID, Title: song.Title, DurationMs: song.Duration.Milliseconds(), Now: 1,
	})
	if err != nil {
		t.Fatal(err)
	}
	track, err := room.NewSQLStore(st).Track(t.Context(), id)
	if err != nil {
		t.Fatal(err)
	}

	set := newSourceSet(st, local.New(st, ffmpeg), nav)
	var mu sync.Mutex
	events := map[room.PlayerEventKind]room.PlayerEvent{}
	got := make(chan struct{}, 16)
	factory := mixerPlayers(t.Context(), discard(), mixer.NewStreams(), set.open, ffmpeg, 0, nil, nil, nil)
	player, stop, err := factory("it", func(e room.PlayerEvent) {
		mu.Lock()
		events[e.Kind] = e
		mu.Unlock()
		got <- struct{}{}
	})
	if err != nil {
		t.Fatal(err)
	}
	defer stop()
	player.Cue(&room.Item{EntryID: "e1", Track: track})

	deadline := time.After(30 * time.Second)
	for {
		mu.Lock()
		started, startedOK := events[room.Started]
		ended, endedOK := events[room.Ended]
		failed, failedOK := events[room.Failed]
		mu.Unlock()
		switch {
		case failedOK:
			t.Fatalf("playback failed: %v", failed.Err)
		case startedOK && endedOK:
			if ended.Err != nil {
				t.Fatalf("playback ended with %v", ended.Err)
			}
			if started.EntryID != "e1" || ended.EntryID != "e1" {
				t.Fatalf("events for %q/%q", started.EntryID, ended.EntryID)
			}
			if played := ended.Pos - started.Pos; played < 3500*time.Millisecond || played > 4500*time.Millisecond {
				t.Fatalf("a 4 s song played for %v", played)
			}
			return
		}
		select {
		case <-got:
		case <-deadline:
			mu.Lock()
			snapshot := fmt.Sprint(events)
			mu.Unlock()
			t.Fatalf("no Started/Ended within 30 s: %s", snapshot)
		}
	}
}
