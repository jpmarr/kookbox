package spotify

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"strconv"
	"sync"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/room"
)

const testDevice = "dev-1"

// fakeDevice simulates a Connect device: progress freezes freezeGap before the end, then it stops at 0.
type fakeDevice struct {
	mu        sync.Mutex
	device    string
	uri       string
	playing   bool
	base      time.Duration
	since     time.Time
	dur       time.Duration
	freezeGap time.Duration
	relink    map[string]string
	ignore    bool
	playErr   error
	pauses    int
	volumes   []int
}

func newFakeDevice() *fakeDevice {
	return &fakeDevice{device: testDevice, dur: 800 * time.Millisecond, freezeGap: 50 * time.Millisecond, relink: map[string]string{}}
}

func (d *fakeDevice) progress() time.Duration {
	if !d.playing {
		return d.base
	}
	return d.base + time.Since(d.since)
}

func (d *fakeDevice) State(context.Context) (*PlayerState, error) {
	d.mu.Lock()
	defer d.mu.Unlock()
	if d.uri == "" {
		return nil, nil
	}
	pr := d.progress()
	if pr >= d.dur {
		d.playing, d.base = false, 0
		pr = 0
	} else if pr >= d.dur-d.freezeGap {
		pr = d.dur - d.freezeGap
	}
	st := &PlayerState{Device: Device{ID: d.device}, IsPlaying: d.playing, ProgressMS: pr.Milliseconds()}
	st.Item = &struct {
		URI        string `json:"uri"`
		DurationMS int64  `json:"duration_ms"`
	}{URI: d.uri, DurationMS: d.dur.Milliseconds()}
	return st, nil
}

func (d *fakeDevice) Play(_ context.Context, device, uri string) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	if d.playErr != nil {
		return d.playErr
	}
	if d.ignore {
		return nil
	}
	if r, ok := d.relink[uri]; ok {
		uri = r
	}
	d.device, d.uri, d.playing, d.base, d.since = device, uri, true, 0, time.Now()
	return nil
}

func (d *fakeDevice) Resume(context.Context, string) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	if !d.playing && d.uri != "" {
		d.playing, d.since = true, time.Now()
	}
	return nil
}

func (d *fakeDevice) Pause(context.Context, string) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.pauses++
	if d.playing {
		d.base, d.playing = d.progress(), false
	}
	return nil
}

func (d *fakeDevice) RepeatOff(context.Context, string) error { return nil }

func (d *fakeDevice) SetVolume(_ context.Context, _ string, v int) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.volumes = append(d.volumes, v)
	return nil
}

func (d *fakeDevice) pauseCount() int {
	d.mu.Lock()
	defer d.mu.Unlock()
	return d.pauses
}

type events struct {
	ch chan room.PlayerEvent
}

func (e *events) emit(ev room.PlayerEvent) { e.ch <- ev }

func (e *events) next(t *testing.T, within time.Duration) room.PlayerEvent {
	t.Helper()
	select {
	case ev := <-e.ch:
		return ev
	case <-time.After(within):
		t.Fatalf("no player event within %v", within)
		return room.PlayerEvent{}
	}
}

func (e *events) none(t *testing.T, within time.Duration) {
	t.Helper()
	select {
	case ev := <-e.ch:
		t.Fatalf("unexpected event %+v", ev)
	case <-time.After(within):
	}
}

func spotifyID(n int) string { return fmt.Sprintf("%022d", n) }

func item(n int) *room.Item {
	return &room.Item{EntryID: "e" + strconv.Itoa(n), Track: room.Track{ID: int64(n), Source: ID}}
}

func newTestPlayer(t *testing.T, dev *fakeDevice) (*ConnectPlayer, *events) {
	t.Helper()
	ev := &events{ch: make(chan room.PlayerEvent, 16)}
	p := NewConnectPlayer(PlayerConfig{
		Remote:   dev,
		DeviceID: testDevice,
		TrackID:  func(_ context.Context, tr room.Track) (string, error) { return spotifyID(int(tr.ID)), nil },
		Emit:     ev.emit,
		Timings: Timings{
			StartPoll: 5 * time.Millisecond, StartTimeout: 300 * time.Millisecond,
			MidPoll: 200 * time.Millisecond, NearPoll: 50 * time.Millisecond, NearWindow: 600 * time.Millisecond,
			FinalPoll: 20 * time.Millisecond, FinalWindow: 300 * time.Millisecond,
		},
	})
	t.Cleanup(p.Stop)
	return p, ev
}

func expect(t *testing.T, ev room.PlayerEvent, kind room.PlayerEventKind, entry string, wantErr error) {
	t.Helper()
	if ev.Kind != kind || ev.EntryID != entry || !errors.Is(ev.Err, wantErr) || (wantErr == nil && ev.Err != nil) {
		t.Fatalf("event = %+v, want kind %d entry %s err %v", ev, kind, entry, wantErr)
	}
}

func TestPlaysToTheEndAndFollowsRelinking(t *testing.T) {
	dev := newFakeDevice()
	dev.relink[URI(spotifyID(1))] = URI(spotifyID(99))
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	start := time.Now()
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	p.Cue(item(2))
	expect(t, ev.next(t, 2*time.Second), room.Ended, "e1", nil)
	if took := time.Since(start); took < 700*time.Millisecond || took > 1200*time.Millisecond {
		t.Fatalf("end detected after %v for an 800ms track", took)
	}
	if dev.pauseCount() == 0 {
		t.Fatal("no safety-net pause after the end")
	}
	expect(t, ev.next(t, time.Second), room.Started, "e2", nil)
}

func TestSkip(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	p.Skip("other")
	p.Skip("e1")
	expect(t, ev.next(t, time.Second), room.Ended, "e1", nil)
	if dev.pauseCount() != 1 {
		t.Fatalf("pauses = %d", dev.pauseCount())
	}
}

func TestHostPauseIsAStallNotAnEnd(t *testing.T) {
	dev := newFakeDevice()
	dev.dur = 3 * time.Second
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	_ = dev.Pause(context.Background(), testDevice)
	expect(t, ev.next(t, 2*time.Second), room.Stalled, "e1", nil)
	ev.none(t, 300*time.Millisecond)
	_ = dev.Resume(context.Background(), testDevice)
	expect(t, ev.next(t, 2*time.Second), room.Unstalled, "e1", nil)
}

func TestTakeoverEndsWithError(t *testing.T) {
	dev := newFakeDevice()
	dev.dur = 3 * time.Second
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	_ = dev.Play(context.Background(), testDevice, URI(spotifyID(50)))
	pauses := dev.pauseCount()
	expect(t, ev.next(t, 2*time.Second), room.Ended, "e1", ErrInterrupted)
	if dev.pauseCount() != pauses {
		t.Fatal("paused the host's own playback")
	}
}

func TestStartFailures(t *testing.T) {
	dev := newFakeDevice()
	dev.ignore = true
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Failed, "e1", ErrStartTimeout)
	if dev.pauseCount() == 0 {
		t.Fatal("no pause after an ambiguous start")
	}

	dev = newFakeDevice()
	dev.playErr = ErrPremiumRequired
	p, ev = newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Failed, "e1", ErrPremiumRequired)
}

func TestRoomPauseHoldsTheCue(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	p.Pause()
	p.Cue(item(1))
	ev.none(t, 100*time.Millisecond)
	p.Resume()
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
}

func TestRoomPauseStopsEndDetection(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	p.Pause()
	ev.none(t, time.Second)
	p.Resume()
	expect(t, ev.next(t, 2*time.Second), room.Ended, "e1", nil)
}

func TestVolumeAppliedOnStart(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	p.SetVolume(40)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	p.SetVolume(60)
	time.Sleep(50 * time.Millisecond)
	dev.mu.Lock()
	defer dev.mu.Unlock()
	if !slices.Equal(dev.volumes, []int{40, 60}) {
		t.Fatalf("volumes = %v", dev.volumes)
	}
}

func TestStopIsSilent(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	p.Stop()
	if dev.pauseCount() != 1 {
		t.Fatalf("pauses = %d", dev.pauseCount())
	}
	ev.none(t, time.Second)
}
