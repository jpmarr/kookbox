package main

import (
	"context"
	"errors"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/room"
)

type side int

const streamSettle = 500 * time.Millisecond

const (
	noSide side = iota
	streamSide
	deviceSide
)

type devicePlayer interface {
	room.Player
	// Withdraw drops the cue and abandons a start in flight; done runs once nothing is starting.
	Withdraw(done func())
	Stop()
}

type liveStream interface {
	Live(on bool)
	Position() time.Duration
}

type deviceRouter interface {
	Owns(source string) bool
	Device(ctx context.Context, slug string) (string, error)
	NewPlayer(slug, deviceID string, emit func(room.PlayerEvent)) devicePlayer
}

// segmentPlayer lets only one side play at a time, so every change between stream and device is a hard cut.
type segmentPlayer struct {
	slug     string
	stream   room.Player
	devices  deviceRouter
	handover time.Duration
	emit     func(room.PlayerEvent)

	mu   sync.Mutex
	cmds []func()
	wake chan struct{}
	stop chan struct{}
	done chan struct{}

	device   devicePlayer
	deviceID string
	active   side
	playing  string
	cue      *room.Item
	given    side
	givenIt  *room.Item
	// withdrawing holds every handover until the device confirms nothing is starting.
	withdrawing bool
	paused      bool
	volume      int
	drainGen    int
	draining    bool

	live   liveStream
	liveOn bool
	// clock tracks the device entry's progress against the stream, so events that carry no elapsed time get one.
	clock struct {
		pos, elapsed time.Duration
		running      bool
	}
}

func newSegmentPlayer(slug string, devices deviceRouter, handover time.Duration, emit func(room.PlayerEvent)) *segmentPlayer {
	return &segmentPlayer{slug: slug, devices: devices, handover: handover, emit: emit,
		wake: make(chan struct{}, 1), stop: make(chan struct{}), done: make(chan struct{}), volume: -1}
}

func (p *segmentPlayer) start(stream room.Player) {
	p.stream = stream
	p.live, _ = stream.(liveStream)
	go p.run()
}

func segmentPlayers(inner room.PlayerFactory, devices deviceRouter, handover time.Duration) room.PlayerFactory {
	return func(slug string, emit func(room.PlayerEvent)) (room.Player, func(), error) {
		sp := newSegmentPlayer(slug, devices, handover, emit)
		stream, stopStream, err := inner(slug, func(ev room.PlayerEvent) { sp.post(func() { sp.fromStream(ev) }) })
		if err != nil {
			return nil, nil, err
		}
		sp.start(stream)
		return sp, func() {
			sp.close()
			stopStream()
		}, nil
	}
}

func (p *segmentPlayer) Cue(it *room.Item) { p.post(func() { p.cue = it; p.dispatch() }) }

func (p *segmentPlayer) Skip(entryID string) {
	p.post(func() {
		p.stream.Skip(entryID)
		if p.device != nil {
			p.device.Skip(entryID)
		}
	})
}

func (p *segmentPlayer) Pause() {
	p.post(func() {
		p.paused = true
		p.stream.Pause()
		if p.device != nil {
			p.device.Pause()
		}
	})
}

func (p *segmentPlayer) Resume() {
	p.post(func() {
		p.paused = false
		p.stream.Resume()
		if p.device != nil {
			p.device.Resume()
		}
	})
}

// Follow implements room.Follower; the device already made the change.
func (p *segmentPlayer) Follow(paused bool) {
	p.post(func() {
		p.paused = paused
		if paused {
			p.stream.Pause()
		} else {
			p.stream.Resume()
		}
	})
}

func (p *segmentPlayer) FollowVolume(v int) {
	p.post(func() {
		p.volume = v
		p.stream.SetVolume(v)
	})
}

func (p *segmentPlayer) SetVolume(v int) {
	p.post(func() {
		p.volume = v
		p.stream.SetVolume(v)
		if p.device != nil && p.live == nil {
			p.device.SetVolume(v)
		}
	})
}

func (p *segmentPlayer) post(cmd func()) {
	p.mu.Lock()
	p.cmds = append(p.cmds, cmd)
	p.mu.Unlock()
	select {
	case p.wake <- struct{}{}:
	default:
	}
}

func (p *segmentPlayer) run() {
	defer close(p.done)
	for {
		select {
		case <-p.stop:
			return
		case <-p.wake:
		}
		p.mu.Lock()
		cmds := p.cmds
		p.cmds = nil
		p.mu.Unlock()
		for _, cmd := range cmds {
			cmd()
		}
		p.syncLive()
	}
}

func (p *segmentPlayer) close() {
	done := make(chan struct{})
	p.post(func() {
		if p.device != nil {
			p.device.Stop()
			p.device = nil
		}
		close(done)
	})
	<-done
	close(p.stop)
	<-p.done
}

func (p *segmentPlayer) sideOf(it *room.Item) side {
	if p.devices != nil && p.devices.Owns(it.Track.Source) {
		return deviceSide
	}
	return streamSide
}

func (p *segmentPlayer) dispatch() {
	if p.withdrawing {
		return
	}
	if p.cue == nil {
		p.give(noSide, nil)
		return
	}
	want := p.sideOf(p.cue)
	switch {
	case p.active != noSide && p.active != want:
		p.give(noSide, nil)
	case want == deviceSide && p.draining:
		p.give(noSide, nil)
	case want == deviceSide && p.given == streamSide:
		// The stream may already have started the withdrawn cue; give its Started time to arrive.
		p.give(noSide, nil)
		p.drain(max(p.handover, streamSettle))
	case want == deviceSide:
		p.giveDevice()
	default:
		p.give(streamSide, p.cue)
	}
}

func (p *segmentPlayer) give(s side, it *room.Item) {
	if s == p.given && it == p.givenIt {
		return
	}
	if p.given == deviceSide && s != deviceSide && p.device != nil {
		p.given, p.givenIt, p.withdrawing = noSide, nil, true
		p.device.Withdraw(func() {
			p.post(func() {
				p.withdrawing = false
				p.dispatch()
			})
		})
		return
	}
	if s != streamSide && p.given == streamSide {
		p.stream.Cue(nil)
	}
	switch s {
	case streamSide:
		p.stream.Cue(it)
	case deviceSide:
		p.device.Cue(it)
	}
	p.given, p.givenIt = s, it
}

func (p *segmentPlayer) giveDevice() {
	it := p.cue
	id, err := p.devices.Device(context.Background(), p.slug)
	if err != nil {
		p.give(noSide, nil)
		p.cue = nil
		p.emit(room.PlayerEvent{Kind: room.Failed, EntryID: it.EntryID, Err: err})
		return
	}
	if p.device == nil || p.deviceID != id {
		if p.device != nil {
			if p.active == deviceSide || p.given == deviceSide {
				p.give(noSide, nil)
				return
			}
			p.device.Stop()
		}
		p.device, p.deviceID = p.devices.NewPlayer(p.slug, id, func(ev room.PlayerEvent) {
			if p.live != nil {
				ev.Pos = p.live.Position()
			}
			p.post(func() { p.fromDevice(ev) })
		}), id
		if p.paused {
			p.device.Pause()
		}
		if p.volume >= 0 && p.live == nil {
			p.device.SetVolume(p.volume)
		}
	}
	p.give(deviceSide, it)
}

func (p *segmentPlayer) fromStream(ev room.PlayerEvent) {
	if p.liveOn && p.active == deviceSide && ev.EntryID == "" && (ev.Kind == room.Paused || ev.Kind == room.Resumed) {
		ev.EntryID, ev.Elapsed = p.playing, p.elapsedAt(ev.Pos)
		p.clock.pos, p.clock.elapsed, p.clock.running = ev.Pos, ev.Elapsed, ev.Kind == room.Resumed
	}
	p.event(streamSide, ev)
}

func (p *segmentPlayer) fromDevice(ev room.PlayerEvent) {
	if p.liveOn {
		ev.OnStream = true
		switch ev.Kind {
		case room.Started, room.Seeked, room.HeldExternally, room.ReleasedExternally:
			running := p.clock.running
			switch ev.Kind {
			case room.Started:
				running = !p.paused
				back := min(ev.Elapsed, ev.Pos)
				ev.Pos, ev.Elapsed, ev.At = ev.Pos-back, ev.Elapsed-back, time.Now().Add(-back)
			case room.HeldExternally, room.ReleasedExternally:
				running = ev.Kind == room.ReleasedExternally
			}
			p.clock.pos, p.clock.elapsed, p.clock.running = ev.Pos, ev.Elapsed, running
		default:
			ev.Elapsed = p.elapsedAt(ev.Pos)
			switch ev.Kind {
			case room.Stalled:
				p.clock.pos, p.clock.elapsed, p.clock.running = ev.Pos, ev.Elapsed, false
			case room.Unstalled:
				p.clock.pos, p.clock.running = ev.Pos, !p.paused
			}
		}
	} else {
		ev.Pos = 0
	}
	p.event(deviceSide, ev)
}

func (p *segmentPlayer) elapsedAt(pos time.Duration) time.Duration {
	if !p.clock.running {
		return p.clock.elapsed
	}
	return p.clock.elapsed + max(pos-p.clock.pos, 0)
}

func (p *segmentPlayer) syncLive() {
	want := p.live != nil && (p.given == deviceSide || p.active == deviceSide)
	if want != p.liveOn {
		p.liveOn = want
		p.live.Live(want)
	}
}

func (p *segmentPlayer) event(from side, ev room.PlayerEvent) {
	switch ev.Kind {
	case room.Started:
		p.active, p.playing = from, ev.EntryID
		if p.cue != nil && p.cue.EntryID == ev.EntryID {
			p.cue = nil
		}
	case room.Ended:
		if errors.Is(ev.Err, room.ErrTakenOver) && !p.paused {
			p.paused = true
			p.stream.Pause()
		}
		if p.active == from && p.playing == ev.EntryID {
			p.active, p.playing = noSide, ""
			if from == streamSide && p.handover > 0 {
				p.drain(p.handover)
			}
		}
	case room.Failed:
		if p.cue != nil && p.cue.EntryID == ev.EntryID {
			p.cue = nil
		}
		if p.givenIt != nil && p.givenIt.EntryID == ev.EntryID {
			p.given, p.givenIt = noSide, nil
		}
	}
	p.emit(ev)
	switch ev.Kind {
	case room.Stalled, room.Unstalled, room.HeldExternally, room.ReleasedExternally, room.Seeked, room.VolumeReported:
	default:
		p.dispatch()
	}
}

// drain holds device items back while the stream's last audio leaves sink and browser buffers.
func (p *segmentPlayer) drain(d time.Duration) {
	p.draining = true
	p.drainGen++
	gen := p.drainGen
	time.AfterFunc(d, func() {
		p.post(func() {
			if p.drainGen == gen {
				p.draining = false
				p.dispatch()
			}
		})
	})
}
