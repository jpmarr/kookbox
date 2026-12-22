package mixer

import (
	"context"
	"log/slog"
	"sync"
	"time"
)

const (
	inputRingFrames = SampleRate / 2
	inputPrime      = SampleRate * 6 / 100
	inputHigh       = SampleRate * 20 / 100
	inputTrimTo     = SampleRate / 10
	inputRetry      = 2 * time.Second
)

// input is a live source mixed on top of the room's items; it reopens after a failure until retired.
type input struct {
	*deck
	priming bool
}

func startInput(parent context.Context, it *Item, wg *sync.WaitGroup, log *slog.Logger) *input {
	ctx, cancel := context.WithCancel(parent)
	in := &input{deck: &deck{item: it, ring: newRing(inputRingFrames), cancel: cancel}, priming: true}
	wg.Go(func() {
		last := ""
		for {
			in.err.Store(nil)
			in.fill(ctx)
			if ctx.Err() != nil {
				return
			}
			if err := in.failure(); err != nil && err.Error() != last {
				last = err.Error()
				log.Warn("mixer: capture input stopped; retrying", "err", err)
			}
			select {
			case <-ctx.Done():
				return
			case <-time.After(inputRetry):
			}
		}
	})
	return in
}

// trim keeps the input's latency bounded when its clock runs ahead of the mixer's.
func (in *input) trim() {
	if n := in.ring.len(); n > inputHigh {
		in.ring.drop(n - inputTrimTo)
	}
}

func (in *input) next() (l, r float32) {
	if in.priming {
		if in.ring.len() < inputPrime {
			return 0, 0
		}
		in.priming = false
	}
	sl, sr, ok := in.ring.pop()
	if !ok {
		in.priming = true
		return 0, 0
	}
	return float32(sl), float32(sr)
}
