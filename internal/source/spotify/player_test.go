package spotify

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"strconv"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/room"
)

const testDevice = "dev-1"

// fakeDevice simulates a Connect device: progress freezes freezeGap before the end, then it stops at 0.
type fakeDevice struct {
	mu         sync.Mutex
	device     string
	uri        string
	playing    bool
	base       time.Duration
	since      time.Time
	dur        time.Duration
	freezeGap  time.Duration
	relink     map[string]string
	ignore     bool
	playErr    error
	pauses     int
	volumes    []int
	deafTo     int
	repeat     bool
	slowStart  bool
	playDelay  time.Duration
	stateErr   error
	volumeErr  error
	resumes    int
	plays      int
	startAt    time.Duration
	vol        *int
	states     int
	noProgress bool
	blank      bool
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
	d.states++
	if d.stateErr != nil {
		return nil, d.stateErr
	}
	if d.blank {
		return &PlayerState{Device: Device{ID: d.device}, IsPlaying: d.playing}, nil
	}
	if d.uri == "" {
		return nil, nil
	}
	pr := d.progress()
	if d.repeat && pr >= d.dur {
		d.base, d.since = 0, time.Now()
		pr = 0
	}
	if pr >= d.dur {
		d.playing, d.base = false, 0
		pr = 0
	} else if pr >= d.dur-d.freezeGap {
		pr = d.dur - d.freezeGap
	}
	st := &PlayerState{Device: Device{ID: d.device, Volume: d.vol}, IsPlaying: d.playing, ProgressMS: pr.Milliseconds(), noProgress: d.noProgress}
	st.Item = &struct {
		URI        string `json:"uri"`
		DurationMS int64  `json:"duration_ms"`
	}{URI: d.uri, DurationMS: d.dur.Milliseconds()}
	return st, nil
}

func (d *fakeDevice) Play(_ context.Context, device, uri string, from time.Duration) error {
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
	d.plays++
	if d.playDelay > 0 {
		time.AfterFunc(d.playDelay, func() {
			d.mu.Lock()
			defer d.mu.Unlock()
			d.device, d.uri, d.playing, d.base, d.since = device, uri, true, from, time.Now()
		})
		return nil
	}
	d.device, d.uri, d.playing, d.base, d.since = device, uri, true, max(from, d.startAt), time.Now()
	return nil
}

func (d *fakeDevice) Resume(context.Context, string) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.resumes++
	if d.slowStart {
		time.AfterFunc(150*time.Millisecond, func() {
			d.mu.Lock()
			d.slowStart = false
			d.mu.Unlock()
			_ = d.Resume(context.Background(), "")
		})
		return nil
	}
	if !d.playing && d.uri != "" {
		d.playing, d.since = true, time.Now()
	}
	return nil
}

func (d *fakeDevice) Pause(context.Context, string) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.pauses++
	if d.pauses <= d.deafTo {
		return nil
	}
	if d.playing {
		d.base, d.playing = d.progress(), false
	}
	return nil
}

func (d *fakeDevice) RepeatOff(context.Context, string) error { return nil }

func (d *fakeDevice) SetVolume(_ context.Context, _ string, v int) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	if d.volumeErr != nil {
		return d.volumeErr
	}
	d.volumes = append(d.volumes, v)
	d.vol = &v
	return nil
}

func (d *fakeDevice) set(f func(*fakeDevice)) {
	d.mu.Lock()
	defer d.mu.Unlock()
	f(d)
}

func (d *fakeDevice) seek(to time.Duration) {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.base, d.since = to, time.Now()
}

func (d *fakeDevice) setVolume(v int) {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.vol = &v
}

func (d *fakeDevice) counts() (states, pauses, resumes int) {
	d.mu.Lock()
	defer d.mu.Unlock()
	return d.states, d.pauses, d.resumes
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
	return newAllowedPlayer(t, dev, nil)
}

func newAllowedPlayer(t *testing.T, dev *fakeDevice, allowed func(context.Context) error) (*ConnectPlayer, *events) {
	t.Helper()
	return newTimedPlayer(t, dev, allowed, nil)
}

func newTimedPlayer(t *testing.T, dev *fakeDevice, allowed func(context.Context) error, tune func(*Timings)) (*ConnectPlayer, *events) {
	t.Helper()
	ev := &events{ch: make(chan room.PlayerEvent, 16)}
	tm := Timings{
		StartPoll: 5 * time.Millisecond, StartTimeout: 300 * time.Millisecond,
		MidPoll: 200 * time.Millisecond, NearPoll: 50 * time.Millisecond, NearWindow: 600 * time.Millisecond,
		FinalPoll: 20 * time.Millisecond, FinalWindow: 300 * time.Millisecond, StopSettle: 30 * time.Millisecond,
		PausedPoll: 50 * time.Millisecond, PausedSlowPoll: time.Second, PausedBackoffAfter: time.Minute,
		SeekTolerance: 250 * time.Millisecond,
	}
	if tune != nil {
		tune(&tm)
	}
	p := NewConnectPlayer(PlayerConfig{
		Allowed:  allowed,
		Remote:   dev,
		DeviceID: testDevice,
		TrackID:  func(_ context.Context, tr room.Track) (string, error) { return spotifyID(int(tr.ID)), nil },
		Emit:     ev.emit,
		Timings:  tm,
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

func TestStartedReportsTheDevicesProgress(t *testing.T) {
	dev := newFakeDevice()
	dev.startAt = 400 * time.Millisecond
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	got := ev.next(t, time.Second)
	expect(t, got, room.Started, "e1", nil)
	if got.Elapsed < dev.startAt || got.Elapsed >= dev.dur {
		t.Fatalf("Started elapsed %v, device started at %v", got.Elapsed, dev.startAt)
	}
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

func near(t *testing.T, got, want time.Duration) {
	t.Helper()
	if d := got - want; d < -100*time.Millisecond || d > 300*time.Millisecond {
		t.Fatalf("elapsed %v, want about %v", got, want)
	}
}

func startLong(t *testing.T, dev *fakeDevice, p *ConnectPlayer, ev *events) {
	t.Helper()
	dev.dur = 5 * time.Second
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
}

func TestPauseAndPlayInSpotifyAreReported(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	startLong(t, dev, p, ev)
	time.Sleep(300 * time.Millisecond)
	_ = dev.Pause(context.Background(), testDevice)
	held := ev.next(t, time.Second)
	expect(t, held, room.HeldExternally, "e1", nil)
	if held.Via != ID {
		t.Fatalf("via %q", held.Via)
	}
	near(t, held.Elapsed, 300*time.Millisecond)
	p.Pause()
	ev.none(t, 300*time.Millisecond)
	_ = dev.Resume(context.Background(), testDevice)
	released := ev.next(t, time.Second)
	expect(t, released, room.ReleasedExternally, "e1", nil)
	near(t, released.Elapsed, held.Elapsed)
	_, pauses, resumes := dev.counts()
	p.Resume()
	ev.none(t, 300*time.Millisecond)
	if _, pp, rr := dev.counts(); pp != pauses || rr != resumes {
		t.Fatalf("echoed the device's own change: pauses %d→%d resumes %d→%d", pauses, pp, resumes, rr)
	}
}

func TestPlayInSpotifyReleasesARoomPause(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	startLong(t, dev, p, ev)
	p.Pause()
	time.Sleep(200 * time.Millisecond)
	_ = dev.Resume(context.Background(), testDevice)
	expect(t, ev.next(t, time.Second), room.ReleasedExternally, "e1", nil)
	time.Sleep(200 * time.Millisecond)
	if _, _, playing := dev.stats(); !playing {
		t.Fatal("paused the device again after a play in Spotify")
	}
}

func TestPlayInSpotifyIsCheckedAgainstTheRoomsAccess(t *testing.T) {
	dev := newFakeDevice()
	var mu sync.Mutex
	var deny error
	p, ev := newAllowedPlayer(t, dev, func(context.Context) error {
		mu.Lock()
		defer mu.Unlock()
		return deny
	})
	startLong(t, dev, p, ev)
	p.Pause()
	time.Sleep(200 * time.Millisecond)
	revoked := errors.New("device changed")
	mu.Lock()
	deny = revoked
	mu.Unlock()
	_ = dev.Resume(context.Background(), testDevice)
	expect(t, ev.next(t, time.Second), room.Ended, "e1", revoked)
}

func TestPausedPollingBacksOff(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTimedPlayer(t, dev, nil, func(tm *Timings) { tm.PausedBackoffAfter = 200 * time.Millisecond })
	startLong(t, dev, p, ev)
	p.Pause()
	time.Sleep(400 * time.Millisecond)
	before, _, _ := dev.counts()
	time.Sleep(500 * time.Millisecond)
	if after, _, _ := dev.counts(); after-before > 1 {
		t.Fatalf("%d polls in 500ms after backing off to 1s", after-before)
	}
}

func TestSeeksInSpotifyAreReported(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	startLong(t, dev, p, ev)
	ev.none(t, 500*time.Millisecond)
	dev.seek(3 * time.Second)
	got := ev.next(t, time.Second)
	expect(t, got, room.Seeked, "e1", nil)
	near(t, got.Elapsed, 3*time.Second)
	dev.seek(0)
	got = ev.next(t, time.Second)
	expect(t, got, room.Seeked, "e1", nil)
	near(t, got.Elapsed, 0)
	ev.none(t, 500*time.Millisecond)
}

func TestSeekBackNearTheEndIsNotARepeat(t *testing.T) {
	dev := newFakeDevice()
	dev.dur = 2 * time.Second
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	time.Sleep(1500 * time.Millisecond)
	dev.seek(0)
	expect(t, ev.next(t, time.Second), room.Seeked, "e1", nil)
	ev.none(t, 500*time.Millisecond)
}

func TestSeekWhilePausedIsReported(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	startLong(t, dev, p, ev)
	p.Pause()
	time.Sleep(200 * time.Millisecond)
	dev.seek(2 * time.Second)
	got := ev.next(t, time.Second)
	expect(t, got, room.Seeked, "e1", nil)
	near(t, got.Elapsed, 2*time.Second)
	ev.none(t, 300*time.Millisecond)
}

func TestPauseInSpotifyNearTheEndOfAResumeGraceIsHeld(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	startLong(t, dev, p, ev)
	p.Pause()
	time.Sleep(200 * time.Millisecond)
	p.Resume()
	time.Sleep(10 * time.Millisecond)
	_ = dev.Pause(context.Background(), testDevice)
	expect(t, ev.next(t, time.Second), room.HeldExternally, "e1", nil)
}

func TestVolumeSetInSpotifyIsReported(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	p.SetVolume(40)
	startLong(t, dev, p, ev)
	ev.none(t, 300*time.Millisecond)
	dev.setVolume(70)
	got := ev.next(t, time.Second)
	if got.Kind != room.VolumeReported || got.Volume != 70 || got.Via != ID {
		t.Fatalf("event %+v", got)
	}
	dev.setVolume(71)
	ev.none(t, 400*time.Millisecond)
	p.SetVolume(1)
	time.Sleep(100 * time.Millisecond)
	dev.setVolume(0)
	got = ev.next(t, time.Second)
	if got.Kind != room.VolumeReported || got.Volume != 0 {
		t.Fatalf("mute in Spotify not reported: %+v", got)
	}
}

func TestPlayInSpotifyEndsAMutePause(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	startLong(t, dev, p, ev)
	dev.mu.Lock()
	dev.volumeErr = &APIError{Status: 403, Reason: "VOLUME_CONTROL_DISALLOW"}
	dev.mu.Unlock()
	p.SetVolume(0)
	time.Sleep(200 * time.Millisecond)
	dev.setVolume(60)
	_ = dev.Resume(context.Background(), testDevice)
	got := ev.next(t, time.Second)
	if got.Kind != room.VolumeReported || got.Volume != 60 {
		t.Fatalf("event %+v", got)
	}
	time.Sleep(200 * time.Millisecond)
	if _, _, playing := dev.stats(); !playing {
		t.Fatal("paused the device again after a play in Spotify")
	}
}

func TestRateLimitQuietsPolling(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	startLong(t, dev, p, ev)
	dev.mu.Lock()
	dev.stateErr = &APIError{Status: 429, RetryAfter: time.Second}
	dev.mu.Unlock()
	time.Sleep(300 * time.Millisecond)
	before, _, _ := dev.counts()
	time.Sleep(500 * time.Millisecond)
	if after, _, _ := dev.counts(); after != before {
		t.Fatalf("%d polls during Retry-After", after-before)
	}
}

func TestTakeoverEndsWithError(t *testing.T) {
	dev := newFakeDevice()
	dev.dur = 3 * time.Second
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	p.Cue(item(2))
	_ = dev.Play(context.Background(), testDevice, URI(spotifyID(50)), 0)
	pauses := dev.pauseCount()
	end := ev.next(t, 2*time.Second)
	expect(t, end, room.Ended, "e1", ErrInterrupted)
	if !errors.Is(end.Err, room.ErrTakenOver) || end.Via != ID {
		t.Fatalf("takeover reported as %v via %q", end.Err, end.Via)
	}
	if dev.pauseCount() != pauses {
		t.Fatal("paused the host's own playback")
	}
	ev.none(t, 500*time.Millisecond)
	dev.mu.Lock()
	uri := dev.uri
	dev.mu.Unlock()
	if uri != URI(spotifyID(50)) {
		t.Fatalf("the cue replaced the host's track with %s", uri)
	}
	p.Resume()
	expect(t, ev.next(t, time.Second), room.Started, "e2", nil)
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
	if !slices.Equal(dev.volumes, []int{40, 40, 60}) {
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

func (d *fakeDevice) stats() (plays, pauses int, playing bool) {
	d.mu.Lock()
	defer d.mu.Unlock()
	return d.plays, d.pauses, d.playing
}

func TestEndWaitsForAConfirmedStop(t *testing.T) {
	dev := newFakeDevice()
	dev.dur = 3 * time.Second
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	dev.mu.Lock()
	dev.deafTo = dev.pauses + 3
	dev.mu.Unlock()
	p.Skip("e1")
	expect(t, ev.next(t, 2*time.Second), room.Ended, "e1", nil)
	if _, pauses, playing := dev.stats(); playing || pauses < 4 {
		t.Fatalf("ended with playing=%v after %d pauses", playing, pauses)
	}
}

func TestSameCueIsNotReplayed(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	p.Cue(item(1))
	expect(t, ev.next(t, 2*time.Second), room.Ended, "e1", nil)
	ev.none(t, 300*time.Millisecond)
	if plays, _, _ := dev.stats(); plays != 1 {
		t.Fatalf("plays = %d", plays)
	}
}

func TestWithdrawAbandonsAStartSilently(t *testing.T) {
	dev := newFakeDevice()
	dev.ignore = true
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	time.Sleep(30 * time.Millisecond)
	done := make(chan struct{})
	p.Withdraw(func() { close(done) })
	select {
	case <-done:
	case <-time.After(time.Second):
		t.Fatal("withdraw never settled")
	}
	ev.none(t, 400*time.Millisecond)
	if dev.pauseCount() == 0 {
		t.Fatal("no pause for the abandoned start")
	}
}

func TestRecheckRevokesPlayback(t *testing.T) {
	dev := newFakeDevice()
	dev.dur = 3 * time.Second
	var mu sync.Mutex
	var deny error
	p, ev := newAllowedPlayer(t, dev, func(context.Context) error {
		mu.Lock()
		defer mu.Unlock()
		return deny
	})
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	<-p.Recheck()
	ev.none(t, 50*time.Millisecond)

	revoked := errors.New("venue use")
	mu.Lock()
	deny = revoked
	mu.Unlock()
	p.Cue(item(2))
	done := p.Recheck()
	expect(t, ev.next(t, time.Second), room.Failed, "e2", revoked)
	expect(t, ev.next(t, time.Second), room.Ended, "e1", revoked)
	<-done
	ev.none(t, 200*time.Millisecond)
	if plays, _, playing := dev.stats(); plays != 1 || playing {
		t.Fatalf("plays = %d playing = %v", plays, playing)
	}
}

func TestResumeIsCheckedAndRebased(t *testing.T) {
	dev := newFakeDevice()
	dev.dur = 2 * time.Second
	var mu sync.Mutex
	var deny error
	p, ev := newAllowedPlayer(t, dev, func(context.Context) error {
		mu.Lock()
		defer mu.Unlock()
		return deny
	})
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	p.Pause()
	time.Sleep(2500 * time.Millisecond)
	dev.mu.Lock()
	dev.slowStart = true
	dev.mu.Unlock()
	p.Resume()
	ev.none(t, 800*time.Millisecond)

	p.Pause()
	revoked := errors.New("disabled")
	mu.Lock()
	deny = revoked
	mu.Unlock()
	p.Resume()
	expect(t, ev.next(t, time.Second), room.Ended, "e1", revoked)
}

func TestRepeatRolloverEnds(t *testing.T) {
	dev := newFakeDevice()
	dev.repeat, dev.freezeGap = true, 0
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	expect(t, ev.next(t, 2*time.Second), room.Ended, "e1", nil)
}

func TestWithdrawCatchesAPlayThatLandsLate(t *testing.T) {
	dev := newFakeDevice()
	dev.dur = 3 * time.Second
	dev.playDelay = 20 * time.Millisecond
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	time.Sleep(5 * time.Millisecond)
	done := make(chan struct{})
	p.Withdraw(func() { close(done) })
	<-done
	if _, _, playing := dev.stats(); playing {
		t.Fatal("device still playing after the withdraw settled")
	}
	ev.none(t, 100*time.Millisecond)
}

func TestRoomPauseIsConfirmed(t *testing.T) {
	dev := newFakeDevice()
	dev.dur = 3 * time.Second
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	dev.mu.Lock()
	dev.deafTo = dev.pauses + 1
	dev.mu.Unlock()
	p.Pause()
	time.Sleep(200 * time.Millisecond)
	if _, _, playing := dev.stats(); playing {
		t.Fatal("device kept playing through a room pause")
	}
}

func TestQuotaHoldsTheHandoverUntilTheTrackEnds(t *testing.T) {
	dev := newFakeDevice()
	dev.dur = 600 * time.Millisecond
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	start := time.Now()
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	dev.mu.Lock()
	dev.stateErr = ErrQuota
	dev.mu.Unlock()
	expect(t, ev.next(t, 3*time.Second), room.Ended, "e1", ErrLost)
	if took := time.Since(start); took < 600*time.Millisecond {
		t.Fatalf("handover released after %v of a 600ms track", took)
	}
}

func TestResumeLeavesTheHostsOwnTrack(t *testing.T) {
	dev := newFakeDevice()
	dev.dur = 3 * time.Second
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	p.Pause()
	time.Sleep(100 * time.Millisecond)
	dev.mu.Lock()
	dev.uri, dev.resumes = URI(spotifyID(50)), 0
	dev.mu.Unlock()
	p.Cue(item(2))
	p.Resume()
	expect(t, ev.next(t, time.Second), room.Ended, "e1", nil)
	expect(t, ev.next(t, time.Second), room.Started, "e2", nil)
	dev.mu.Lock()
	defer dev.mu.Unlock()
	if dev.resumes != 0 {
		t.Fatal("resumed the host's track")
	}
}

func TestNothingPlayingIsNotATakeover(t *testing.T) {
	dev := newFakeDevice()
	dev.dur = 3 * time.Second
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	dev.set(func(d *fakeDevice) { d.uri, d.playing = "", false })
	end := ev.next(t, 5*time.Second)
	expect(t, end, room.Ended, "e1", ErrStopped)
	if errors.Is(end.Err, room.ErrTakenOver) {
		t.Fatal("an empty account was reported as a takeover")
	}
}

func TestUnmuteLeavesTheHostsOwnTrack(t *testing.T) {
	dev := newFakeDevice()
	dev.dur = 3 * time.Second
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	dev.mu.Lock()
	dev.volumeErr = &APIError{Status: 403, Reason: "VOLUME_CONTROL_DISALLOW"}
	dev.mu.Unlock()
	p.SetVolume(0)
	time.Sleep(100 * time.Millisecond)
	p.Cue(item(2))
	dev.mu.Lock()
	dev.uri, dev.playing, dev.since, dev.base = URI(spotifyID(50)), true, time.Now(), 0
	dev.mu.Unlock()
	p.SetVolume(50)
	expect(t, ev.next(t, time.Second), room.Ended, "e1", ErrInterrupted)
	ev.none(t, 300*time.Millisecond)
	dev.mu.Lock()
	uri := dev.uri
	dev.mu.Unlock()
	if uri != URI(spotifyID(50)) {
		t.Fatalf("the cue replaced the host's track with %s", uri)
	}
}

func TestRefusedMuteHoldsPlaybackUntilUnmuted(t *testing.T) {
	dev := newFakeDevice()
	dev.dur = 3 * time.Second
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	dev.mu.Lock()
	dev.volumeErr = &APIError{Status: 403, Reason: "VOLUME_CONTROL_DISALLOW"}
	dev.mu.Unlock()
	p.SetVolume(0)
	time.Sleep(100 * time.Millisecond)
	if _, _, playing := dev.stats(); playing {
		t.Fatal("still audible after a refused mute")
	}
	ev.none(t, 200*time.Millisecond)
	p.SetVolume(50)
	time.Sleep(100 * time.Millisecond)
	if _, _, playing := dev.stats(); !playing {
		t.Fatal("not resumed after unmuting")
	}
}

func TestMutedStartOnADeviceWithoutVolumeControl(t *testing.T) {
	dev := newFakeDevice()
	dev.dur = 3 * time.Second
	dev.volumeErr = &APIError{Status: 403, Reason: "VOLUME_CONTROL_DISALLOW"}
	p, ev := newTestPlayer(t, dev)
	p.SetVolume(0)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	time.Sleep(100 * time.Millisecond)
	if _, _, playing := dev.stats(); playing {
		t.Fatal("muted track audible")
	}
	ev.none(t, 300*time.Millisecond)
}

func TestRecheckDoesNotWaitOnAnAllowedStop(t *testing.T) {
	dev := newFakeDevice()
	dev.dur = 3 * time.Second
	p, ev := newAllowedPlayer(t, dev, func(context.Context) error { return nil })
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	dev.mu.Lock()
	dev.deafTo = 1000
	dev.mu.Unlock()
	p.Skip("e1")
	select {
	case <-p.Recheck():
	case <-time.After(200 * time.Millisecond):
		t.Fatal("recheck waited on a stop it didn't ask for")
	}
}

func TestLatePlayAfterTimeoutIsPaused(t *testing.T) {
	dev := newFakeDevice()
	dev.playDelay = 450 * time.Millisecond
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, 2*time.Second), room.Failed, "e1", ErrStartTimeout)
	time.Sleep(300 * time.Millisecond)
	dev.mu.Lock()
	playing := dev.playing
	dev.mu.Unlock()
	if playing {
		t.Fatal("the late Play is still playing")
	}
	if dev.pauseCount() < 2 {
		t.Fatalf("pauses = %d, want the late Play paused", dev.pauseCount())
	}
}

func timedItem(n int) *room.Item {
	it := item(n)
	it.Track.Duration = 800 * time.Millisecond
	return it
}

func (d *fakeDevice) playingURI() string {
	d.mu.Lock()
	defer d.mu.Unlock()
	if !d.playing {
		return ""
	}
	return d.uri
}

func TestLateRelinkedPlayIsPaused(t *testing.T) {
	dev := newFakeDevice()
	dev.playDelay = 450 * time.Millisecond
	dev.relink[URI(spotifyID(1))] = URI(spotifyID(901))
	p, ev := newTestPlayer(t, dev)
	p.Cue(timedItem(1))
	expect(t, ev.next(t, 2*time.Second), room.Failed, "e1", ErrStartTimeout)
	time.Sleep(300 * time.Millisecond)
	if uri := dev.playingURI(); uri != "" {
		t.Fatalf("the late relinked Play is still playing %s", uri)
	}
}

func TestLatePlayIsNotTakenForTheNextStart(t *testing.T) {
	dev := newFakeDevice()
	dev.playDelay = 450 * time.Millisecond
	p, ev := newTestPlayer(t, dev)
	p.Cue(timedItem(1))
	expect(t, ev.next(t, 2*time.Second), room.Failed, "e1", ErrStartTimeout)
	dev.mu.Lock()
	dev.playDelay = 250 * time.Millisecond
	dev.mu.Unlock()
	p.Cue(timedItem(2))
	expect(t, ev.next(t, 2*time.Second), room.Started, "e2", nil)
	if uri := dev.playingURI(); uri != URI(spotifyID(2)) {
		t.Fatalf("started e2 while the device plays %q", uri)
	}
}

func TestRecheckRetiresTheLateGuard(t *testing.T) {
	dev := newFakeDevice()
	dev.playDelay = 2 * time.Second
	var mu sync.Mutex
	var denied error
	p, ev := newAllowedPlayer(t, dev, func(context.Context) error {
		mu.Lock()
		defer mu.Unlock()
		return denied
	})
	p.Cue(timedItem(1))
	expect(t, ev.next(t, 2*time.Second), room.Failed, "e1", ErrStartTimeout)
	mu.Lock()
	denied = errors.New("moved to another room")
	mu.Unlock()
	<-p.Recheck()
	dev.mu.Lock()
	dev.playDelay = 0
	dev.mu.Unlock()
	_ = dev.Play(context.Background(), testDevice, URI(spotifyID(1)), 0)
	time.Sleep(200 * time.Millisecond)
	if dev.playingURI() == "" {
		t.Fatal("a retired guard paused another room's playback")
	}
}

func TestPlayerStateKnowsANullProgress(t *testing.T) {
	var st PlayerState
	if err := json.Unmarshal([]byte(`{"is_playing":true,"progress_ms":null,"device":{"id":"d","volume_percent":30}}`), &st); err != nil {
		t.Fatal(err)
	}
	if _, known := st.Progress(); known || !st.IsPlaying || st.Device.ID != "d" || *st.Device.Volume != 30 {
		t.Fatalf("state %+v", st)
	}
	if err := json.Unmarshal([]byte(`{"progress_ms":0}`), &st); err != nil {
		t.Fatal(err)
	}
	if pr, known := st.Progress(); !known || pr != 0 {
		t.Fatalf("progress %v known %v", pr, known)
	}
}

func TestAnEndWithoutProgressStillEnds(t *testing.T) {
	dev := newFakeDevice()
	dev.noProgress = true
	p, ev := newTestPlayer(t, dev)
	p.Cue(item(1))
	expect(t, ev.next(t, time.Second), room.Started, "e1", nil)
	expect(t, ev.next(t, 2*time.Second), room.Ended, "e1", nil)
}

func TestPlayInSpotifyKeepsAMuteTheDeviceCannotReport(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	startLong(t, dev, p, ev)
	dev.set(func(d *fakeDevice) { d.volumeErr = &APIError{Status: 403, Reason: "VOLUME_CONTROL_DISALLOW"} })
	p.SetVolume(0)
	time.Sleep(200 * time.Millisecond)
	_ = dev.Resume(context.Background(), testDevice)
	time.Sleep(200 * time.Millisecond)
	if _, _, playing := dev.stats(); playing {
		t.Fatal("audible while the room is muted and the device reports no volume")
	}
	ev.none(t, 100*time.Millisecond)
}

func TestVolumeSetInSpotifyWhilePausedIsReported(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	p.SetVolume(40)
	startLong(t, dev, p, ev)
	p.Pause()
	time.Sleep(200 * time.Millisecond)
	dev.setVolume(10)
	got := ev.next(t, time.Second)
	if got.Kind != room.VolumeReported || got.Volume != 10 {
		t.Fatalf("event %+v", got)
	}
}

func TestAFailedVolumeWriteIsNotAnExternalChange(t *testing.T) {
	dev := newFakeDevice()
	full := 100
	dev.vol = &full
	dev.volumeErr = errors.New("refused")
	p, ev := newTestPlayer(t, dev)
	p.SetVolume(30)
	startLong(t, dev, p, ev)
	ev.none(t, 500*time.Millisecond)
}

func TestHostTakeoverWhilePausedIsLetGo(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	startLong(t, dev, p, ev)
	_ = dev.Pause(context.Background(), testDevice)
	expect(t, ev.next(t, time.Second), room.HeldExternally, "e1", nil)
	_ = dev.Play(context.Background(), testDevice, URI(spotifyID(50)), 0)
	_, pauses, _ := dev.counts()
	expect(t, ev.next(t, time.Second), room.Ended, "e1", ErrInterrupted)
	p.Stop()
	if _, pp, _ := dev.counts(); pp != pauses {
		t.Fatal("paused the host's own playback")
	}
}

func TestPermanentFailureWhilePausedStops(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	startLong(t, dev, p, ev)
	p.Pause()
	time.Sleep(200 * time.Millisecond)
	dev.set(func(d *fakeDevice) { d.stateErr = ErrNoActiveDevice })
	expect(t, ev.next(t, 6*time.Second), room.Ended, "e1", ErrNoActiveDevice)
}

func pausedThenUnloaded(t *testing.T, dev *fakeDevice, p *ConnectPlayer, ev *events) {
	t.Helper()
	startLong(t, dev, p, ev)
	p.Cue(item(2))
	time.Sleep(400 * time.Millisecond)
	p.Pause()
	time.Sleep(150 * time.Millisecond)
	dev.set(func(d *fakeDevice) { d.uri, d.playing, d.base = "", false, 0 })
	time.Sleep(100 * time.Millisecond)
}

func wantPlayingFrom(t *testing.T, dev *fakeDevice, from time.Duration) {
	t.Helper()
	dev.mu.Lock()
	defer dev.mu.Unlock()
	if !dev.playing || dev.uri != URI(spotifyID(1)) {
		t.Fatalf("playing %v %q, want the paused track", dev.playing, dev.uri)
	}
	near(t, dev.progress(), from)
}

func TestResumeReplaysAnUnloadedTrack(t *testing.T) {
	for name, tune := range map[string]func(*fakeDevice){
		"at once": func(*fakeDevice) {},
		"slowly":  func(d *fakeDevice) { d.playDelay = 150 * time.Millisecond },
		"null item": func(d *fakeDevice) {
			d.blank = true
			time.AfterFunc(100*time.Millisecond, func() { d.set(func(d *fakeDevice) { d.blank = false }) })
		},
	} {
		t.Run(name, func(t *testing.T) {
			dev := newFakeDevice()
			p, ev := newTestPlayer(t, dev)
			pausedThenUnloaded(t, dev, p, ev)
			dev.set(tune)
			p.Resume()
			ev.none(t, 300*time.Millisecond)
			wantPlayingFrom(t, dev, 600*time.Millisecond)
		})
	}
}

func TestResumeLeavesSomethingWithoutAnItemPlaying(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	startLong(t, dev, p, ev)
	p.Pause()
	time.Sleep(20 * time.Millisecond)
	dev.set(func(d *fakeDevice) { d.blank, d.playing = true, true })
	p.Resume()
	if end := ev.next(t, time.Second); end.Kind != room.Ended || end.EntryID != "e1" {
		t.Fatalf("event %+v", end)
	}
}

func TestUnmuteReplaysAnUnloadedTrack(t *testing.T) {
	dev := newFakeDevice()
	p, ev := newTestPlayer(t, dev)
	startLong(t, dev, p, ev)
	dev.set(func(d *fakeDevice) { d.volumeErr = &APIError{Status: 403, Reason: "VOLUME_CONTROL_DISALLOW"} })
	p.SetVolume(0)
	time.Sleep(150 * time.Millisecond)
	dev.set(func(d *fakeDevice) { d.uri, d.playing, d.base = "", false, 0 })
	p.SetVolume(50)
	ev.none(t, 150*time.Millisecond)
	wantPlayingFrom(t, dev, 150*time.Millisecond)
}

func TestResumeOnAnOfflineDeviceKeepsTheTrackPaused(t *testing.T) {
	away := &room.UnavailableError{Reason: "offline", Offline: true}
	for name, c := range map[string]struct{ play, allowed, want error }{
		"play refused":  {play: ErrNoActiveDevice, want: ErrNoActiveDevice},
		"known offline": {allowed: away, want: away},
	} {
		t.Run(name, func(t *testing.T) {
			dev := newFakeDevice()
			var mu sync.Mutex
			var deny error
			p, ev := newAllowedPlayer(t, dev, func(context.Context) error {
				mu.Lock()
				defer mu.Unlock()
				return deny
			})
			set := func(play, allowed error) {
				dev.set(func(d *fakeDevice) { d.playErr = play })
				mu.Lock()
				defer mu.Unlock()
				deny = allowed
			}
			pausedThenUnloaded(t, dev, p, ev)
			set(c.play, c.allowed)
			for range 2 {
				p.Resume()
				held := ev.next(t, time.Second)
				expect(t, held, room.HeldExternally, "e1", c.want)
				near(t, held.Elapsed, 400*time.Millisecond)
			}
			<-p.Recheck()
			dev.set(func(d *fakeDevice) { d.volumeErr = ErrNoActiveDevice })
			p.SetVolume(30)
			ev.none(t, 200*time.Millisecond)
			set(nil, nil)
			dev.set(func(d *fakeDevice) { d.volumeErr = nil })
			p.Resume()
			ev.none(t, 200*time.Millisecond)
			wantPlayingFrom(t, dev, 600*time.Millisecond)
			dev.mu.Lock()
			defer dev.mu.Unlock()
			if !slices.Equal(dev.volumes, []int{30}) {
				t.Fatalf("volumes sent %v", dev.volumes)
			}
		})
	}
}

func TestPlayInSpotifyIsFollowedWhileTheDeviceIsThoughtOffline(t *testing.T) {
	dev := newFakeDevice()
	var offline atomic.Bool
	p, ev := newAllowedPlayer(t, dev, func(context.Context) error {
		if offline.Load() {
			return &room.UnavailableError{Reason: "offline", Offline: true}
		}
		return nil
	})
	startLong(t, dev, p, ev)
	p.Pause()
	time.Sleep(150 * time.Millisecond)
	offline.Store(true)
	_ = dev.Resume(context.Background(), testDevice)
	expect(t, ev.next(t, time.Second), room.ReleasedExternally, "e1", nil)
}
