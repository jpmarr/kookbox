package library

import (
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/library/fixture"
)

func TestSummarize(t *testing.T) {
	for _, tc := range []struct {
		name   string
		albums map[int64]AlbumDelta
		want   Additions
	}{
		{"one album", map[int64]AlbumDelta{1: gain(3, "Lemonade", "Beyoncé")}, Additions{3, "Lemonade", "Beyoncé"}},
		{"one artist", map[int64]AlbumDelta{1: gain(2, "A", "Bjork"), 2: gain(1, "B", "Bjork")}, Additions{Tracks: 3, Artist: "Bjork"}},
		{"mixed", map[int64]AlbumDelta{1: gain(2, "A", "Bjork"), 2: gain(1, "B", "Blur")}, Additions{Tracks: 3}},
		{"renamed album", map[int64]AlbumDelta{1: gain(-4, "", ""), 2: gain(4, "New", "Blur")}, Additions{}},
		{"partly replaced", map[int64]AlbumDelta{1: gain(-1, "", ""), 2: gain(3, "New", "Blur")}, Additions{2, "New", "Blur"}},
		{"only removals", map[int64]AlbumDelta{1: gain(-2, "", "")}, Additions{}},
		{"mixed loose tracks", map[int64]AlbumDelta{0: {Tracks: 2, mixedArtists: true}}, Additions{Tracks: 2}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if got := summarize(tc.albums); got != tc.want {
				t.Errorf("got %+v, want %+v", got, tc.want)
			}
		})
	}
}

func gain(n int, album, artist string) AlbumDelta {
	return AlbumDelta{Tracks: n, Album: album, Artist: artist}
}

func released(quiet, limit time.Duration) *announcer {
	a := newAnnouncer(quiet, limit)
	a.release()
	return a
}

func nextAdditions(t *testing.T, ch <-chan Additions, within time.Duration) (Additions, bool) {
	t.Helper()
	select {
	case a := <-ch:
		return a, true
	case <-time.After(within):
		return Additions{}, false
	}
}

func TestAnnouncerWaitsForQuiet(t *testing.T) {
	a := released(200*time.Millisecond, time.Hour)
	defer a.stop()
	for range 4 {
		a.add(map[int64]AlbumDelta{1: gain(1, "Album", "Artist")})
		time.Sleep(30 * time.Millisecond)
	}
	if got, ok := nextAdditions(t, a.out, 100*time.Millisecond); ok {
		t.Fatalf("announced before quiet: %+v", got)
	}
	got, ok := nextAdditions(t, a.out, time.Second)
	if !ok || got != (Additions{4, "Album", "Artist"}) {
		t.Fatalf("got %+v %v", got, ok)
	}
}

func TestAnnouncerCapsTheWait(t *testing.T) {
	a := released(60*time.Millisecond, 150*time.Millisecond)
	defer a.stop()
	start := time.Now()
	deadline := start.Add(400 * time.Millisecond)
	var got Additions
	var ok bool
	for time.Now().Before(deadline) && !ok {
		a.add(map[int64]AlbumDelta{1: gain(1, "Album", "Artist")})
		got, ok = nextAdditions(t, a.out, 20*time.Millisecond)
	}
	if !ok || got.Tracks == 0 {
		t.Fatal("never announced while additions kept arriving")
	}
	if waited := time.Since(start); waited > 300*time.Millisecond {
		t.Errorf("announced after %v", waited)
	}
}

func TestAnnouncerMergesUnreadSummaries(t *testing.T) {
	a := released(10*time.Millisecond, time.Hour)
	defer a.stop()
	a.add(map[int64]AlbumDelta{1: gain(2, "A", "Blur")})
	time.Sleep(60 * time.Millisecond)
	a.add(map[int64]AlbumDelta{2: gain(1, "B", "Blur")})
	time.Sleep(60 * time.Millisecond)
	got, ok := nextAdditions(t, a.out, time.Second)
	if !ok || got != (Additions{Tracks: 3, Artist: "Blur"}) {
		t.Fatalf("got %+v %v", got, ok)
	}
}

func TestLooseTracksByDifferentArtistsAreNotAttributed(t *testing.T) {
	var r Result
	r.album(0, gain(1, "", "Blur"))
	r.album(0, gain(1, "", "Oasis"))
	r.album(0, gain(1, "", "Blur"))
	if got := summarize(r.Albums); got != (Additions{Tracks: 3}) {
		t.Errorf("got %+v", got)
	}
}

func TestHeldAnnouncerWaitsForRelease(t *testing.T) {
	a := newAnnouncer(10*time.Millisecond, 20*time.Millisecond)
	defer a.stop()
	a.add(map[int64]AlbumDelta{1: gain(-3, "", "")})
	time.Sleep(60 * time.Millisecond)
	a.add(map[int64]AlbumDelta{2: gain(3, "Moved", "Blur")})
	a.release()
	if got, ok := nextAdditions(t, a.out, 200*time.Millisecond); ok {
		t.Fatalf("a moved collection was announced: %+v", got)
	}
}

func TestSupersededQuietTimerDoesNotFlush(t *testing.T) {
	a := released(time.Hour, time.Hour)
	defer a.stop()
	a.add(map[int64]AlbumDelta{1: gain(1, "A", "Blur")})
	a.mu.Lock()
	gen, stale := a.gen, a.quietGen
	a.mu.Unlock()
	a.add(map[int64]AlbumDelta{1: gain(1, "A", "Blur")})
	a.flush(gen, stale)
	if got, ok := nextAdditions(t, a.out, 50*time.Millisecond); ok {
		t.Fatalf("stale quiet timer flushed %+v", got)
	}
}

func TestScanCountsAlbumDeltas(t *testing.T) {
	root := t.TempDir()
	st := openStore(t)
	s := NewScanner(st, []string{root}, quiet)
	write(t, root, fixture.Track{Path: "Old/01.mp3", Title: "One", Artist: "Blur", Album: "Parklife"})
	write(t, root, fixture.Track{Path: "Old/02.mp3", Title: "Two", Artist: "Blur", Album: "Parklife"})
	write(t, root, fixture.Track{Path: "loose.mp3", Title: "Loose", Artist: "Blur"})

	r := scan(t, s, root)
	if got := summarize(r.Albums); got != (Additions{Tracks: 3, Artist: "Blur"}) {
		t.Fatalf("first scan %+v from %+v", got, r.Albums)
	}

	if err := os.Rename(filepath.Join(root, "Old"), filepath.Join(root, "New")); err != nil {
		t.Fatal(err)
	}
	r = scan(t, s, root)
	if r.Added != 2 || r.Removed != 2 {
		t.Fatalf("rename scan %+v", r)
	}
	if got := summarize(r.Albums); got.Tracks != 0 {
		t.Errorf("rename announced %+v from %+v", got, r.Albums)
	}

	if err := os.Remove(filepath.Join(root, "loose.mp3")); err != nil {
		t.Fatal(err)
	}
	if r := scan(t, s, root); r.Albums[0].Tracks != -1 {
		t.Errorf("loose removal %+v", r.Albums)
	}
}

func TestLibraryAnnouncesNewMusicButNotTheFirstImport(t *testing.T) {
	root := tempRoot(t)
	st := openStore(t)
	write(t, root, fixture.Track{Path: "Seed/01.mp3", Title: "Seed", Artist: "Blur", Album: "Seed"})
	opts := fastOptions(root, pollWatcher{interval: 30 * time.Millisecond})
	opts.AnnounceQuiet, opts.AnnounceMax = 80*time.Millisecond, time.Second
	lib := startLibrary(t, st, opts)
	<-lib.Ready()
	if got, ok := nextAdditions(t, lib.Additions(), 300*time.Millisecond); ok {
		t.Fatalf("first import announced %+v", got)
	}

	for i := range 3 {
		write(t, root, fixture.Track{Path: filepath.Join("Blur", "Parklife", string(rune('a'+i))+".mp3"), Title: "T", Artist: "Blur", Album: "Parklife"})
	}
	got, ok := nextAdditions(t, lib.Additions(), 5*time.Second)
	if !ok || got != (Additions{3, "Parklife", "Blur"}) {
		t.Fatalf("got %+v %v", got, ok)
	}
}
