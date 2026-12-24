package main

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/room"
)

type fakeDev struct {
	mu      sync.Mutex
	id      string
	emit    func(room.PlayerEvent)
	cues    []string
	cuedAt  time.Time
	paused  bool
	volume  int
	stopped bool
	// hold, if set, delays Withdraw's done until it is closed.
	hold chan struct{}
}

func (d *fakeDev) Withdraw(done func()) {
	d.mu.Lock()
	d.cues = append(d.cues, "")
	hold := d.hold
	d.mu.Unlock()
	if hold == nil {
		done()
		return
	}
	go func() {
		<-hold
		done()
	}()
}

func (d *fakeDev) cueCount(id string) int {
	d.mu.Lock()
	defer d.mu.Unlock()
	n := 0
	for _, c := range d.cues {
		if c == id {
			n++
		}
	}
	return n
}

func (d *fakeDev) Cue(it *room.Item) {
	d.mu.Lock()
	defer d.mu.Unlock()
	if it == nil {
		d.cues = append(d.cues, "")
		return
	}
	d.cues = append(d.cues, it.EntryID)
	d.cuedAt = time.Now()
}
func (d *fakeDev) Skip(string) {}
func (d *fakeDev) Pause()      { d.mu.Lock(); d.paused = true; d.mu.Unlock() }
func (d *fakeDev) Resume()     { d.mu.Lock(); d.paused = false; d.mu.Unlock() }
func (d *fakeDev) SetVolume(v int) {
	d.mu.Lock()
	d.volume = v
	d.mu.Unlock()
}
func (d *fakeDev) Stop() { d.mu.Lock(); d.stopped = true; d.mu.Unlock() }

func (d *fakeDev) lastCue() (string, time.Time) {
	d.mu.Lock()
	defer d.mu.Unlock()
	if len(d.cues) == 0 {
		return "", time.Time{}
	}
	return d.cues[len(d.cues)-1], d.cuedAt
}

type fakeRouter struct {
	mu      sync.Mutex
	device  string
	err     error
	players []*fakeDev
}

func (r *fakeRouter) Owns(source string) bool { return source == "spotify" }

func (r *fakeRouter) Device(context.Context, string) (string, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	return r.device, r.err
}

func (r *fakeRouter) NewPlayer(_, id string, emit func(room.PlayerEvent)) devicePlayer {
	r.mu.Lock()
	defer r.mu.Unlock()
	d := &fakeDev{id: id, emit: emit, volume: -1}
	r.players = append(r.players, d)
	return d
}

func (r *fakeRouter) player(t *testing.T) *fakeDev {
	t.Helper()
	r.mu.Lock()
	defer r.mu.Unlock()
	if len(r.players) == 0 {
		t.Fatal("no device player")
	}
	return r.players[len(r.players)-1]
}

type recorder struct {
	ch chan room.PlayerEvent
}

func (r *recorder) emit(ev room.PlayerEvent) { r.ch <- ev }

func (r *recorder) want(t *testing.T, kind room.PlayerEventKind, entry string) time.Time {
	t.Helper()
	select {
	case ev := <-r.ch:
		if ev.Kind != kind || ev.EntryID != entry {
			t.Fatalf("event %+v, want kind %d for %s", ev, kind, entry)
		}
		return time.Now()
	case <-time.After(2 * time.Second):
		t.Fatalf("no event %d for %s", kind, entry)
	}
	return time.Time{}
}

func localItem(id string, d time.Duration) *room.Item {
	return &room.Item{EntryID: id, Track: room.Track{Source: "local", Duration: d}}
}

func spotifyItem(id string) *room.Item {
	return &room.Item{EntryID: id, Track: room.Track{Source: "spotify", Duration: time.Minute}}
}

func newTestSegments(t *testing.T, r *fakeRouter, handover time.Duration) (room.Player, *recorder) {
	t.Helper()
	rec := &recorder{ch: make(chan room.PlayerEvent, 32)}
	p, stop, err := segmentPlayers(room.TimerPlayers, r, handover)("main", rec.emit)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(stop)
	return p, rec
}

func TestSegmentsStreamToDeviceIsAHardCut(t *testing.T) {
	r := &fakeRouter{device: "dev"}
	p, rec := newTestSegments(t, r, 100*time.Millisecond)
	p.Cue(localItem("a", 80*time.Millisecond))
	rec.want(t, room.Started, "a")
	p.Cue(spotifyItem("s"))
	ended := rec.want(t, room.Ended, "a")
	time.Sleep(50 * time.Millisecond)
	r.mu.Lock()
	early := len(r.players)
	r.mu.Unlock()
	if early != 0 {
		t.Fatal("device cued during the handover")
	}
	time.Sleep(100 * time.Millisecond)
	cue, at := r.player(t).lastCue()
	if cue != "s" || at.Sub(ended) < 100*time.Millisecond {
		t.Fatalf("device cue %q after %v", cue, at.Sub(ended))
	}
}

func TestSegmentsDeviceToStreamWaitsForTheDevice(t *testing.T) {
	r := &fakeRouter{device: "dev"}
	p, rec := newTestSegments(t, r, 0)
	p.Cue(spotifyItem("s"))
	time.Sleep(20 * time.Millisecond)
	d := r.player(t)
	d.emit(room.PlayerEvent{Kind: room.Started, EntryID: "s"})
	rec.want(t, room.Started, "s")
	p.Cue(localItem("a", time.Second))
	select {
	case ev := <-rec.ch:
		t.Fatalf("stream started while the device played: %+v", ev)
	case <-time.After(100 * time.Millisecond):
	}
	d.emit(room.PlayerEvent{Kind: room.Ended, EntryID: "s"})
	rec.want(t, room.Ended, "s")
	rec.want(t, room.Started, "a")
}

func TestSegmentsHoldTheStreamCueAfterATakeover(t *testing.T) {
	r := &fakeRouter{device: "dev"}
	p, rec := newTestSegments(t, r, 0)
	p.Cue(spotifyItem("s"))
	time.Sleep(20 * time.Millisecond)
	d := r.player(t)
	d.emit(room.PlayerEvent{Kind: room.Started, EntryID: "s"})
	rec.want(t, room.Started, "s")
	p.Cue(localItem("a", time.Second))
	d.emit(room.PlayerEvent{Kind: room.Ended, EntryID: "s", Err: room.ErrTakenOver})
	rec.want(t, room.Ended, "s")
	rec.want(t, room.Paused, "")
	select {
	case ev := <-rec.ch:
		t.Fatalf("stream played over the host: %+v", ev)
	case <-time.After(100 * time.Millisecond):
	}
	p.Resume()
	rec.want(t, room.Resumed, "")
	rec.want(t, room.Started, "a")
}

func TestSegmentsDeviceUnavailableFailsTheCue(t *testing.T) {
	r := &fakeRouter{err: errors.New("no device")}
	p, rec := newTestSegments(t, r, 0)
	p.Cue(spotifyItem("s"))
	rec.want(t, room.Failed, "s")
}

func TestSegmentsCarriesControlsToANewDevice(t *testing.T) {
	r := &fakeRouter{device: "dev"}
	p, _ := newTestSegments(t, r, 0)
	p.SetVolume(30)
	p.Pause()
	p.Cue(spotifyItem("s"))
	time.Sleep(20 * time.Millisecond)
	d := r.player(t)
	d.mu.Lock()
	defer d.mu.Unlock()
	if !d.paused || d.volume != 30 {
		t.Fatalf("device paused %v volume %d", d.paused, d.volume)
	}
}

func TestSegmentsDeviceChangeReplacesThePlayer(t *testing.T) {
	r := &fakeRouter{device: "dev"}
	p, _ := newTestSegments(t, r, 0)
	p.Cue(spotifyItem("s"))
	time.Sleep(20 * time.Millisecond)
	first := r.player(t)
	r.mu.Lock()
	r.device = "other"
	r.mu.Unlock()
	p.Cue(spotifyItem("t"))
	time.Sleep(20 * time.Millisecond)
	second := r.player(t)
	if first == second || !first.stopped || second.id != "other" {
		t.Fatalf("device player not replaced: first stopped %v, second %q", first.stopped, second.id)
	}
}

func TestSegmentsDoNotRecueADeliveredItem(t *testing.T) {
	r := &fakeRouter{device: "dev"}
	p, rec := newTestSegments(t, r, 0)
	p.Cue(spotifyItem("s"))
	time.Sleep(20 * time.Millisecond)
	d := r.player(t)
	d.emit(room.PlayerEvent{Kind: room.Started, EntryID: "s"})
	rec.want(t, room.Started, "s")
	p.Cue(spotifyItem("t"))
	time.Sleep(20 * time.Millisecond)
	d.emit(room.PlayerEvent{Kind: room.Ended, EntryID: "s"})
	rec.want(t, room.Ended, "s")
	time.Sleep(20 * time.Millisecond)
	if n := d.cueCount("t"); n != 1 {
		t.Fatalf("t cued %d times", n)
	}
}

func TestSegmentsWaitForAWithdrawnStart(t *testing.T) {
	r := &fakeRouter{device: "dev"}
	p, rec := newTestSegments(t, r, 0)
	p.Cue(spotifyItem("s"))
	time.Sleep(20 * time.Millisecond)
	d := r.player(t)
	hold := make(chan struct{})
	d.mu.Lock()
	d.hold = hold
	d.mu.Unlock()
	p.Cue(localItem("a", time.Second))
	select {
	case ev := <-rec.ch:
		t.Fatalf("stream started before the device settled: %+v", ev)
	case <-time.After(100 * time.Millisecond):
	}
	if cue, _ := d.lastCue(); cue != "" {
		t.Fatalf("device cue %q not withdrawn", cue)
	}
	close(hold)
	rec.want(t, room.Started, "a")
}

func TestSegmentsFirstDeviceClearsTheStreamCue(t *testing.T) {
	r := &fakeRouter{device: "dev"}
	p, rec := newTestSegments(t, r, 0)
	p.Pause()
	p.Cue(localItem("a", time.Second))
	time.Sleep(20 * time.Millisecond)
	p.Cue(spotifyItem("s"))
	time.Sleep(20 * time.Millisecond)
	r.mu.Lock()
	early := len(r.players)
	r.mu.Unlock()
	if early != 0 {
		t.Fatal("device cued before a withdrawn stream cue could report starting")
	}
	p.Resume()
	deadline := time.After(100 * time.Millisecond)
	for waiting := true; waiting; {
		select {
		case ev := <-rec.ch:
			if ev.Kind != room.Paused && ev.Kind != room.Resumed {
				t.Fatalf("replaced stream cue still played: %+v", ev)
			}
		case <-deadline:
			waiting = false
		}
	}
	time.Sleep(streamSettle)
	if cue, _ := r.player(t).lastCue(); cue != "s" {
		t.Fatalf("device cue %q", cue)
	}
}

func TestSegmentsForwardARecueWithNewMetadata(t *testing.T) {
	r := &fakeRouter{device: "dev"}
	p, _ := newTestSegments(t, r, 0)
	p.Cue(spotifyItem("s"))
	time.Sleep(20 * time.Millisecond)
	updated := spotifyItem("s")
	updated.Track.Title = "Renamed"
	p.Cue(updated)
	time.Sleep(20 * time.Millisecond)
	if n := r.player(t).cueCount("s"); n != 2 {
		t.Fatalf("s cued %d times", n)
	}
}

type fakeStream struct {
	mu   sync.Mutex
	cues []string
	emit func(room.PlayerEvent)
}

func (s *fakeStream) Cue(it *room.Item) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if it == nil {
		s.cues = append(s.cues, "")
		return
	}
	s.cues = append(s.cues, it.EntryID)
}
func (*fakeStream) Skip(string)   {}
func (*fakeStream) Pause()        {}
func (*fakeStream) Resume()       {}
func (*fakeStream) SetVolume(int) {}

func (s *fakeStream) log() []string {
	s.mu.Lock()
	defer s.mu.Unlock()
	return append([]string(nil), s.cues...)
}

func TestSegmentsWithdrawAStreamCopyCuedAfterItStarted(t *testing.T) {
	stream := &fakeStream{}
	inner := func(_ string, emit func(room.PlayerEvent)) (room.Player, func(), error) {
		stream.emit = emit
		return stream, func() {}, nil
	}
	rec := &recorder{ch: make(chan room.PlayerEvent, 32)}
	p, stop, err := segmentPlayers(inner, &fakeRouter{device: "dev"}, 0)("main", rec.emit)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(stop)
	p.Cue(localItem("a", time.Minute))
	time.Sleep(20 * time.Millisecond)
	stream.emit(room.PlayerEvent{Kind: room.Started, EntryID: "a"})
	rec.want(t, room.Started, "a")
	p.Cue(localItem("a", time.Minute))
	time.Sleep(20 * time.Millisecond)
	p.Cue(spotifyItem("s"))
	time.Sleep(20 * time.Millisecond)
	if got := fmt.Sprint(stream.log()); got != "[a  a ]" {
		t.Fatalf("stream cues %s", got)
	}
}

func TestSegmentsFollowTheDeviceWithoutEchoingIt(t *testing.T) {
	r := &fakeRouter{device: "dev"}
	p, rec := newTestSegments(t, r, 0)
	p.Cue(spotifyItem("s"))
	time.Sleep(20 * time.Millisecond)
	d := r.player(t)
	d.emit(room.PlayerEvent{Kind: room.HeldExternally, EntryID: "s"})
	rec.want(t, room.HeldExternally, "s")
	f := p.(room.Follower)
	f.Follow(true)
	rec.want(t, room.Paused, "")
	f.FollowVolume(20)
	time.Sleep(20 * time.Millisecond)
	d.mu.Lock()
	paused, volume := d.paused, d.volume
	d.mu.Unlock()
	if paused || volume != -1 {
		t.Fatalf("device was sent its own change: paused %v volume %d", paused, volume)
	}
	r.mu.Lock()
	r.device = "other"
	r.mu.Unlock()
	p.Cue(spotifyItem("t"))
	time.Sleep(20 * time.Millisecond)
	next := r.player(t)
	next.mu.Lock()
	defer next.mu.Unlock()
	if next == d || !next.paused || next.volume != 20 {
		t.Fatalf("new device paused %v volume %d", next.paused, next.volume)
	}
}

type liveFakeStream struct {
	fakeStream
	pos   atomic.Int64
	lives []bool
}

func (s *liveFakeStream) at(d time.Duration) { s.pos.Store(int64(d)) }

func (s *liveFakeStream) transport(kind room.PlayerEventKind) {
	s.emit(room.PlayerEvent{Kind: kind, Pos: s.Position(), OnStream: true})
}

func (s *liveFakeStream) Pause()  { s.transport(room.Paused) }
func (s *liveFakeStream) Resume() { s.transport(room.Resumed) }

func (s *liveFakeStream) Live(on bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.lives = append(s.lives, on)
}

func (s *liveFakeStream) Position() time.Duration { return time.Duration(s.pos.Load()) }

func (s *liveFakeStream) liveLog() string {
	s.mu.Lock()
	defer s.mu.Unlock()
	return fmt.Sprint(s.lives)
}

func newLiveSegments(t *testing.T, r *fakeRouter) (room.Player, *liveFakeStream, *recorder) {
	t.Helper()
	stream := &liveFakeStream{}
	inner := func(_ string, emit func(room.PlayerEvent)) (room.Player, func(), error) {
		stream.emit = emit
		return stream, func() {}, nil
	}
	rec := &recorder{ch: make(chan room.PlayerEvent, 32)}
	p, stop, err := segmentPlayers(inner, r, 0)("main", rec.emit)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(stop)
	return p, stream, rec
}

func (r *recorder) next(t *testing.T, kind room.PlayerEventKind, entry string) room.PlayerEvent {
	t.Helper()
	select {
	case ev := <-r.ch:
		if ev.Kind != kind || ev.EntryID != entry {
			t.Fatalf("event %+v, want kind %d for %s", ev, kind, entry)
		}
		return ev
	case <-time.After(2 * time.Second):
		t.Fatalf("no event %d for %s", kind, entry)
	}
	return room.PlayerEvent{}
}

func TestSegmentsCaptureRunsWhileTheDeviceSidePlays(t *testing.T) {
	r := &fakeRouter{device: "dev"}
	p, stream, rec := newLiveSegments(t, r)
	p.Cue(spotifyItem("s"))
	time.Sleep(20 * time.Millisecond)
	if got := stream.liveLog(); got != "[true]" {
		t.Fatalf("live after a device cue: %s", got)
	}
	d := r.player(t)
	d.emit(room.PlayerEvent{Kind: room.Started, EntryID: "s"})
	rec.want(t, room.Started, "s")
	p.Cue(spotifyItem("t"))
	time.Sleep(20 * time.Millisecond)
	d.emit(room.PlayerEvent{Kind: room.Ended, EntryID: "s"})
	rec.want(t, room.Ended, "s")
	d.emit(room.PlayerEvent{Kind: room.Started, EntryID: "t"})
	rec.want(t, room.Started, "t")
	p.Cue(localItem("a", time.Minute))
	time.Sleep(20 * time.Millisecond)
	if got := stream.liveLog(); got != "[true]" {
		t.Fatalf("live toggled across device tracks: %s", got)
	}
	d.emit(room.PlayerEvent{Kind: room.Ended, EntryID: "t"})
	rec.want(t, room.Ended, "t")
	time.Sleep(20 * time.Millisecond)
	if got := stream.liveLog(); got != "[true false]" {
		t.Fatalf("live after returning to the stream: %s", got)
	}
	if got := fmt.Sprint(stream.log()); got != "[a]" {
		t.Fatalf("stream cues %s", got)
	}
}

func TestSegmentsCaptureTimesDeviceEventsOnTheStream(t *testing.T) {
	r := &fakeRouter{device: "dev"}
	p, stream, rec := newLiveSegments(t, r)
	p.SetVolume(30)
	p.Cue(spotifyItem("s"))
	time.Sleep(20 * time.Millisecond)
	d := r.player(t)

	stream.at(10 * time.Second)
	d.emit(room.PlayerEvent{Kind: room.Started, EntryID: "s", Elapsed: 2 * time.Second})
	if ev := rec.next(t, room.Started, "s"); !ev.OnStream || ev.Pos != 8*time.Second || ev.Elapsed != 0 {
		t.Fatalf("started %+v", ev)
	} else if ago := time.Since(ev.At); ago < 2*time.Second || ago > 10*time.Second {
		t.Fatalf("start stamped %v ago, want 2s", ago)
	}
	stream.at(12 * time.Second)
	p.Pause()
	if ev := rec.next(t, room.Paused, "s"); ev.Pos != 12*time.Second || ev.Elapsed != 4*time.Second {
		t.Fatalf("paused %+v", ev)
	}
	stream.at(20 * time.Second)
	p.Resume()
	if ev := rec.next(t, room.Resumed, "s"); ev.Elapsed != 4*time.Second {
		t.Fatalf("resumed %+v", ev)
	}
	stream.at(21 * time.Second)
	d.emit(room.PlayerEvent{Kind: room.Stalled, EntryID: "s"})
	if ev := rec.next(t, room.Stalled, "s"); ev.Elapsed != 5*time.Second {
		t.Fatalf("stalled %+v", ev)
	}
	stream.at(25 * time.Second)
	d.emit(room.PlayerEvent{Kind: room.Unstalled, EntryID: "s"})
	rec.next(t, room.Unstalled, "s")
	stream.at(26 * time.Second)
	d.emit(room.PlayerEvent{Kind: room.Ended, EntryID: "s"})
	if ev := rec.next(t, room.Ended, "s"); !ev.OnStream || ev.Pos != 26*time.Second || ev.Elapsed != 6*time.Second {
		t.Fatalf("ended %+v", ev)
	}
	d.mu.Lock()
	defer d.mu.Unlock()
	if d.volume != -1 {
		t.Fatalf("device sent volume %d; the mixer sets the level", d.volume)
	}
}

func TestSegmentsWithoutCaptureLeaveDeviceEventsOffTheStream(t *testing.T) {
	r := &fakeRouter{device: "dev"}
	p, rec := newTestSegments(t, r, 0)
	p.Cue(spotifyItem("s"))
	time.Sleep(20 * time.Millisecond)
	r.player(t).emit(room.PlayerEvent{Kind: room.Started, EntryID: "s", Elapsed: time.Second})
	if ev := rec.next(t, room.Started, "s"); ev.OnStream || ev.Pos != 0 {
		t.Fatalf("started %+v", ev)
	}
}
