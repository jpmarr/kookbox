package main

import (
	"context"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/room"
)

type side int

const (
	noSide side = iota
	streamSide
	deviceSide
)

// devicePlayer is a room.Player for an external device; Stop releases it without further events.
type devicePlayer interface {
	room.Player
	Stop()
}

// deviceRouter supplies the device player for a room's external-device items.
type deviceRouter interface {
	// Owns reports whether the router plays tracks from source.
	Owns(source string) bool
	// Device returns the device a room plays on now, or an error that fails the cued item.
	Device(ctx context.Context, slug string) (string, error)
	NewPlayer(slug, deviceID string, emit func(room.PlayerEvent)) devicePlayer
}

// segmentPlayer sends each item to the stream player or the device player, never both at once, so every
// change of side is a hard cut: the stream must end and drain before a device starts, and a device must
// confirm its pause before the stream starts.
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
	paused   bool
	volume   int
	drainGen int
	draining bool
}

func newSegmentPlayer(slug string, devices deviceRouter, handover time.Duration, emit func(room.PlayerEvent)) *segmentPlayer {
	return &segmentPlayer{slug: slug, devices: devices, handover: handover, emit: emit,
		wake: make(chan struct{}, 1), stop: make(chan struct{}), done: make(chan struct{}), volume: -1}
}

func (p *segmentPlayer) start(stream room.Player) {
	p.stream = stream
	go p.run()
}

// segmentPlayers wraps a stream player factory so external-device sources play on their device.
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

func (p *segmentPlayer) SetVolume(v int) {
	p.post(func() {
		p.volume = v
		p.stream.SetVolume(v)
		if p.device != nil {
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

// dispatch hands the cue to the side that will play it, holding it while the other side is still playing.
func (p *segmentPlayer) dispatch() {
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
	case want == deviceSide:
		p.giveDevice()
	default:
		p.give(streamSide, p.cue)
	}
}

// give cues it on one side and clears the other side's cue.
func (p *segmentPlayer) give(s side, it *room.Item) {
	if s != streamSide && p.given == streamSide {
		p.stream.Cue(nil)
	}
	if s != deviceSide && p.given == deviceSide && p.device != nil {
		p.device.Cue(nil)
	}
	switch s {
	case streamSide:
		p.stream.Cue(it)
	case deviceSide:
		p.device.Cue(it)
	}
	p.given = s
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
			if p.active == deviceSide {
				p.give(noSide, nil)
				return
			}
			p.device.Stop()
		}
		p.device, p.deviceID = p.devices.NewPlayer(p.slug, id, func(ev room.PlayerEvent) {
			p.post(func() { p.fromDevice(ev) })
		}), id
		if p.paused {
			p.device.Pause()
		}
		if p.volume >= 0 {
			p.device.SetVolume(p.volume)
		}
		p.given = noSide
	}
	p.give(deviceSide, it)
}

func (p *segmentPlayer) fromStream(ev room.PlayerEvent) { p.event(streamSide, ev) }

func (p *segmentPlayer) fromDevice(ev room.PlayerEvent) { p.event(deviceSide, ev) }

func (p *segmentPlayer) event(from side, ev room.PlayerEvent) {
	switch ev.Kind {
	case room.Started:
		p.active, p.playing = from, ev.EntryID
		if p.cue != nil && p.cue.EntryID == ev.EntryID {
			p.cue, p.given = nil, noSide
		}
	case room.Ended:
		if p.active == from && p.playing == ev.EntryID {
			p.active, p.playing = noSide, ""
			if from == streamSide && p.handover > 0 {
				p.drain()
			}
		}
	case room.Failed:
		if p.cue != nil && p.cue.EntryID == ev.EntryID {
			p.cue, p.given = nil, noSide
		}
	}
	p.emit(ev)
	if ev.Kind != room.Stalled && ev.Kind != room.Unstalled {
		p.dispatch()
	}
}

// drain holds device items back while the stream's last audio leaves sink and browser buffers.
func (p *segmentPlayer) drain() {
	p.draining = true
	p.drainGen++
	gen := p.drainGen
	time.AfterFunc(p.handover, func() {
		p.post(func() {
			if p.drainGen == gen {
				p.draining = false
				p.dispatch()
			}
		})
	})
}
