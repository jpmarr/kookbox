package mixer

import (
	"context"
	"encoding/binary"
	"errors"
	"io"
	"math"
	"sync"
	"sync/atomic"
	"time"
)

// Item is one playable entry. Open must return s16le PCM at SampleRate, interleaved stereo.
type Item struct {
	ID   string
	Open func(ctx context.Context, offset time.Duration) (io.ReadCloser, error)
}

var errNoAudio = errors.New("mixer: item has no audio")

type fadeKind int

const (
	fadeNone fadeKind = iota
	fadeIn
	fadeOut
	fadeCut
)

type deck struct {
	item   *Item
	ring   *ring
	cancel context.CancelFunc
	err    atomic.Pointer[error]
	got    atomic.Bool

	fade      fadeKind
	fadePos   int
	fadeLen   int
	fadeStart float32
	started   bool
	stalled   bool
}

// startDeck opens the item on its own goroutine and fills the deck's ring until the item ends or the deck is retired.
func startDeck(parent context.Context, it *Item, frames int, slots chan struct{}, wg *sync.WaitGroup) *deck {
	ctx, cancel := context.WithCancel(parent)
	d := &deck{item: it, ring: newRing(frames), cancel: cancel}
	wg.Go(func() {
		defer d.ring.setEOF()
		select {
		case slots <- struct{}{}:
		case <-ctx.Done():
			return
		}
		defer func() { <-slots }()
		d.fill(ctx)
	})
	return d
}

func (d *deck) fill(ctx context.Context) {
	rc, err := d.item.Open(ctx, 0)
	if err != nil {
		d.fail(err)
		return
	}
	defer func() { _ = rc.Close() }()
	buf := make([]byte, 16<<10)
	samples := make([]int16, 0, len(buf)/2)
	carry := 0
	for {
		n, err := rc.Read(buf[carry:])
		n += carry
		whole := n - n%frameBytes
		samples = samples[:0]
		for i := 0; i < whole; i += 2 {
			samples = append(samples, int16(binary.LittleEndian.Uint16(buf[i:])))
		}
		if whole > 0 {
			d.got.Store(true)
			if perr := d.ring.push(ctx, samples); perr != nil {
				return
			}
		}
		carry = copy(buf, buf[whole:n])
		if errors.Is(err, io.EOF) {
			if !d.got.Load() {
				d.fail(errNoAudio)
			}
			return
		}
		if err != nil {
			if ctx.Err() == nil {
				d.fail(err)
			}
			return
		}
	}
}

func (d *deck) fail(err error) { d.err.Store(&err) }

func (d *deck) failure() error {
	if p := d.err.Load(); p != nil {
		return *p
	}
	return nil
}

// failedBeforeStart reports a deck that ended without producing any audio.
func (d *deck) failedBeforeStart() bool {
	return d.ring.drained() && !d.got.Load()
}

func (d *deck) ready() bool { return d.ring.len() > 0 }

func (d *deck) retire() { d.cancel() }

func (d *deck) startFade(kind fadeKind, frames int) {
	d.fadeStart = d.gain()
	d.fade, d.fadePos, d.fadeLen = kind, 0, max(frames, 1)
}

func (d *deck) gain() float32 {
	if d.fade == fadeNone {
		return 1
	}
	t := float64(d.fadePos) / float64(d.fadeLen)
	switch d.fade {
	case fadeIn:
		return float32(math.Sin(t * math.Pi / 2))
	case fadeOut:
		return d.fadeStart * float32(math.Cos(t*math.Pi/2))
	default:
		return d.fadeStart * float32(1-t)
	}
}

// next returns the deck's next frame with its fade applied; done is set once a fade-out completes.
func (d *deck) next() (l, r float32, ok, done bool) {
	sl, sr, ok := d.ring.pop()
	if !ok {
		return 0, 0, false, false
	}
	g := d.gain()
	if d.fade != fadeNone {
		d.fadePos++
		if d.fadePos >= d.fadeLen {
			if d.fade == fadeIn {
				d.fade = fadeNone
			} else {
				done = true
			}
		}
	}
	return float32(sl) * g, float32(sr) * g, true, done
}
