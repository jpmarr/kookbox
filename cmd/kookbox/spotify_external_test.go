package main

import (
	"errors"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/room"
)

// spotifyClock is the device's playback position as the user moves it in the Spotify app.
type spotifyClock struct {
	mu    sync.Mutex
	base  time.Duration
	since time.Time
	run   bool
}

func (c *spotifyClock) ms() int64 {
	c.mu.Lock()
	defer c.mu.Unlock()
	pos := c.base
	if c.run {
		pos += time.Since(c.since)
	}
	return pos.Milliseconds()
}

func (c *spotifyClock) set(run bool, at time.Duration) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.base, c.since, c.run = at, time.Now(), run
}

func TestSpotifyAppControlsReachTheRoomThroughTheSegments(t *testing.T) {
	f := newSpotifyFixture(t)
	f.link()
	f.enable()
	id, err := f.svc.Admit(t.Context(), f.room, "spotify", testTrackID)
	if err != nil {
		t.Fatal(err)
	}
	clock := &spotifyClock{}
	vol := 50
	f.dev.mu.Lock()
	f.dev.progress, f.dev.volume = clock.ms, &vol
	f.dev.onPause = func() { clock.set(false, time.Duration(clock.ms())*time.Millisecond) }
	f.dev.mu.Unlock()
	f.svc.timings.PausedPoll, f.svc.timings.SeekTolerance = 50*time.Millisecond, 500*time.Millisecond

	evs := make(chan room.PlayerEvent, 16)
	p, stop, err := segmentPlayers(room.TimerPlayers, f.svc, 0)("main", func(ev room.PlayerEvent) { evs <- ev })
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(stop)
	p.SetVolume(50)
	clock.set(true, 0)
	p.Cue(&room.Item{EntryID: "e1", Track: room.Track{ID: id, Source: "spotify", Duration: 213560 * time.Millisecond}})
	next := func(kind room.PlayerEventKind) room.PlayerEvent {
		t.Helper()
		for {
			ev := waitEvent(t, evs)
			if ev.Kind == kind {
				return ev
			}
			if ev.Kind == room.Ended || ev.Kind == room.Failed {
				t.Fatalf("event %+v while waiting for %d", ev, kind)
			}
		}
	}
	next(room.Started)

	set := func(fn func()) {
		f.dev.mu.Lock()
		defer f.dev.mu.Unlock()
		fn()
	}
	set(func() { f.dev.playing = false })
	clock.set(false, 2*time.Second)
	if ev := next(room.HeldExternally); ev.EntryID != "e1" || ev.Via != "spotify" || ev.Elapsed != 2*time.Second {
		t.Fatalf("held %+v", ev)
	}
	p.(room.Follower).Follow(true)
	next(room.Paused)

	clock.set(false, 90*time.Second)
	if ev := next(room.Seeked); ev.Elapsed != 90*time.Second {
		t.Fatalf("seek while paused %+v", ev)
	}

	set(func() { f.dev.playing = true })
	clock.set(true, 90*time.Second)
	if ev := next(room.ReleasedExternally); ev.Elapsed < 90*time.Second {
		t.Fatalf("released %+v", ev)
	}
	p.(room.Follower).Follow(false)

	clock.set(true, 30*time.Second)
	if ev := next(room.Seeked); ev.Elapsed < 30*time.Second || ev.Elapsed > 31*time.Second {
		t.Fatalf("seek %+v", ev)
	}

	set(func() { v := 80; f.dev.volume = &v })
	if ev := next(room.VolumeReported); ev.Volume != 80 {
		t.Fatalf("volume %+v", ev)
	}
	pauses := 0
	for _, c := range f.dev.calls() {
		if c == "pause" {
			pauses++
		}
	}
	if pauses != 0 {
		t.Fatalf("kookbox paused the device %d times while following the Spotify app: %v", pauses, f.dev.calls())
	}
}

func TestSpotifyAppTakeoverHoldsTheRoomsNextTrack(t *testing.T) {
	f := newSpotifyFixture(t)
	f.link()
	f.enable()
	id, err := f.svc.Admit(t.Context(), f.room, "spotify", testTrackID)
	if err != nil {
		t.Fatal(err)
	}
	clock := &spotifyClock{}
	f.dev.mu.Lock()
	f.dev.progress = clock.ms
	f.dev.mu.Unlock()
	f.svc.timings.MidPoll = 50 * time.Millisecond

	evs := make(chan room.PlayerEvent, 16)
	p, stop, err := segmentPlayers(room.TimerPlayers, f.svc, 0)("main", func(ev room.PlayerEvent) { evs <- ev })
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(stop)
	clock.set(true, 0)
	p.Cue(&room.Item{EntryID: "e1", Track: room.Track{ID: id, Source: "spotify", Duration: 213560 * time.Millisecond}})
	if ev := waitEvent(t, evs); ev.Kind != room.Started || ev.EntryID != "e1" {
		t.Fatalf("event %+v, want e1 started", ev)
	}
	p.Cue(&room.Item{EntryID: "l1", Track: room.Track{Source: "local", Duration: time.Minute}})

	f.dev.mu.Lock()
	f.dev.uri = "spotify:track:" + strings.Repeat("9", 22)
	f.dev.mu.Unlock()
	clock.set(true, 0)
	plays := strings.Count(strings.Join(f.dev.calls(), ","), "play")
	ev := waitEvent(t, evs)
	if ev.Kind != room.Ended || ev.EntryID != "e1" || !errors.Is(ev.Err, room.ErrTakenOver) || ev.Via != "spotify" {
		t.Fatalf("event %+v, want e1 ended by a takeover via spotify", ev)
	}
	if ev := waitEvent(t, evs); ev.Kind != room.Paused {
		t.Fatalf("event %+v, want the stream paused", ev)
	}
	select {
	case ev := <-evs:
		t.Fatalf("event %+v while the host has the device", ev)
	case <-time.After(300 * time.Millisecond):
	}
	if got := strings.Count(strings.Join(f.dev.calls(), ","), "play"); got != plays {
		t.Fatalf("kookbox sent play to the host's device: %v", f.dev.calls())
	}
	p.Resume()
	for {
		ev := waitEvent(t, evs)
		if ev.Kind == room.Started {
			if ev.EntryID != "l1" {
				t.Fatalf("started %+v, want l1", ev)
			}
			return
		}
	}
}
