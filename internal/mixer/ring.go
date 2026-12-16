package mixer

import (
	"context"
	"sync/atomic"
)

// ring is a single-producer single-consumer queue of stereo frames.
type ring struct {
	buf   []int16
	size  uint64
	write atomic.Uint64
	read  atomic.Uint64
	eof   atomic.Bool
	space chan struct{}
}

func newRing(frames int) *ring {
	return &ring{buf: make([]int16, frames*channels), size: uint64(frames), space: make(chan struct{}, 1)}
}

func (r *ring) len() int { return int(r.write.Load() - r.read.Load()) }

// push copies whole frames from samples, blocking for space until ctx ends.
func (r *ring) push(ctx context.Context, samples []int16) error {
	for len(samples) > 0 {
		w := r.write.Load()
		free := r.size - (w - r.read.Load())
		if free == 0 {
			select {
			case <-r.space:
				continue
			case <-ctx.Done():
				return ctx.Err()
			}
		}
		n := min(free, uint64(len(samples)/channels))
		for i := range n {
			j := (w + i) % r.size * channels
			r.buf[j] = samples[i*channels]
			r.buf[j+1] = samples[i*channels+1]
		}
		r.write.Store(w + n)
		samples = samples[n*channels:]
	}
	return nil
}

func (r *ring) pop() (l, rt int16, ok bool) {
	rd := r.read.Load()
	if rd == r.write.Load() {
		return 0, 0, false
	}
	j := rd % r.size * channels
	l, rt = r.buf[j], r.buf[j+1]
	r.read.Store(rd + 1)
	return l, rt, true
}

func (r *ring) signal() {
	select {
	case r.space <- struct{}{}:
	default:
	}
}

func (r *ring) setEOF() { r.eof.Store(true) }

// drained reports that the producer finished and every frame has been read.
func (r *ring) drained() bool { return r.eof.Load() && r.len() == 0 }
