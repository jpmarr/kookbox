package mixer

import (
	"errors"
	"sync"
)

const (
	burstFrames    = 42
	listenerFrames = 5 * SampleRate / mp3FrameSamples
	maxListeners   = 32
)

var errTooManyListeners = errors.New("mixer: too many listeners")

type frame struct {
	data []byte
	pos  StreamPos
}

type listener struct {
	ch   chan frame
	gone chan struct{}
	once sync.Once
}

func (l *listener) drop() { l.once.Do(func() { close(l.gone) }) }

type fanout struct {
	mu        sync.Mutex
	epoch     uint64
	burst     []frame
	listeners map[*listener]struct{}
	closed    bool
}

func newFanout() *fanout { return &fanout{listeners: map[*listener]struct{}{}} }

func (f *fanout) publish(fr frame) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if len(f.burst) == burstFrames {
		copy(f.burst, f.burst[1:])
		f.burst = f.burst[:burstFrames-1]
	}
	f.burst = append(f.burst, fr)
	for l := range f.listeners {
		select {
		case l.ch <- fr:
		default:
			delete(f.listeners, l)
			l.drop()
		}
	}
}

// subscribe registers a listener and returns the burst it must send first, atomically with registration.
func (f *fanout) subscribe() (*listener, []frame, uint64, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.closed {
		return nil, nil, 0, ErrEncoderUnavailable
	}
	if len(f.listeners) >= maxListeners {
		return nil, nil, 0, errTooManyListeners
	}
	l := &listener{ch: make(chan frame, listenerFrames), gone: make(chan struct{})}
	f.listeners[l] = struct{}{}
	return l, append([]frame(nil), f.burst...), f.epoch, nil
}

func (f *fanout) unsubscribe(l *listener) {
	f.mu.Lock()
	delete(f.listeners, l)
	f.mu.Unlock()
	l.drop()
}

// reset starts a new epoch after an encoder restart: frames from the old encoder no longer line up.
func (f *fanout) reset() {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.epoch++
	f.burst = nil
	for l := range f.listeners {
		delete(f.listeners, l)
		l.drop()
	}
}

func (f *fanout) close() {
	f.reset()
	f.mu.Lock()
	f.closed = true
	f.mu.Unlock()
}

func (f *fanout) count() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.listeners)
}
