// Package sink plays a room's PCM stream on outputs the server drives itself: Snapcast and the local sound card.
package sink

import (
	"context"
	"errors"
	"log/slog"
	"time"

	"github.com/jpmarr/kookbox/internal/mixer"
)

// Subscribe starts a fresh subscription to the room's PCM; see mixer.Mixer.SubscribePCM.
type Subscribe func() (blocks <-chan mixer.PCMBlock, cancel func())

// Sink is an output for the room stream.
type Sink interface {
	// Name identifies the output in logs.
	Name() string
	// Run opens the output, then subscribes and plays until ctx ends (returning nil) or the output fails.
	Run(ctx context.Context, subscribe Subscribe) error
}

const (
	writeTimeout = 2 * time.Second
	minBackoff   = 250 * time.Millisecond
	maxBackoff   = 5 * time.Second
	healthyRun   = time.Minute
)

var (
	errUnsubscribed = errors.New("sink: fell behind or the stream stopped")
	errGap          = errors.New("sink: gap in the stream")
)

// Supervise runs s until ctx ends, restarting it with backoff after each failure.
func Supervise(ctx context.Context, s Sink, subscribe Subscribe, log *slog.Logger) {
	failures := 0
	for ctx.Err() == nil {
		began := time.Now()
		err := s.Run(ctx, subscribe)
		if ctx.Err() != nil {
			return
		}
		if time.Since(began) > healthyRun {
			failures = 0
		}
		failures++
		if failures == 1 || failures%60 == 0 {
			log.Warn("sink failed; retrying", "sink", s.Name(), "err", err, "failures", failures)
		}
		t := time.NewTimer(min(minBackoff<<min(failures-1, 5), maxBackoff))
		select {
		case <-ctx.Done():
			t.Stop()
			return
		case <-t.C:
		}
	}
}

func pump(ctx context.Context, blocks <-chan mixer.PCMBlock, write func([]byte) error) error {
	want := mixer.StreamPos(-1)
	for {
		select {
		case <-ctx.Done():
			return nil
		case b, ok := <-blocks:
			if !ok {
				return errUnsubscribed
			}
			if want >= 0 && b.Pos != want {
				return errGap
			}
			want = b.Pos + mixer.BlockFrames
			if err := write(b.Data); err != nil {
				return err
			}
		}
	}
}
