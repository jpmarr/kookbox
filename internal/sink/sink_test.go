package sink

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"sync"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/mixer"
)

var quiet = slog.New(slog.DiscardHandler)

const blockBytes = mixer.BlockFrames * 4

type feed struct {
	mu   sync.Mutex
	subs int
	next mixer.StreamPos
}

func block(pos mixer.StreamPos) mixer.PCMBlock {
	data := make([]byte, blockBytes)
	for i := range data {
		data[i] = byte(int(pos)/mixer.BlockFrames + i)
	}
	return mixer.PCMBlock{Pos: pos, Data: data}
}

// subscribe feeds n contiguous blocks per subscription (endless when n < 0) and then holds the channel open.
func (f *feed) subscribe(ctx context.Context, n int) Subscribe {
	return func() (<-chan mixer.PCMBlock, func()) {
		ch := make(chan mixer.PCMBlock)
		sctx, cancel := context.WithCancel(ctx)
		f.mu.Lock()
		f.subs++
		f.mu.Unlock()
		go func() {
			for i := 0; n < 0 || i < n; i++ {
				f.mu.Lock()
				b := block(f.next)
				f.mu.Unlock()
				select {
				case ch <- b:
					f.mu.Lock()
					f.next += mixer.BlockFrames
					f.mu.Unlock()
				case <-sctx.Done():
					return
				}
			}
		}()
		return ch, cancel
	}
}

func TestPump(t *testing.T) {
	ch := make(chan mixer.PCMBlock, 3)
	ch <- block(0)
	ch <- block(mixer.BlockFrames)
	ch <- block(5 * mixer.BlockFrames)
	var got int
	err := pump(t.Context(), ch, func([]byte) error { got++; return nil })
	if !errors.Is(err, errGap) || got != 2 {
		t.Fatalf("pump = %v after %d writes, want a gap after 2", err, got)
	}

	ch = make(chan mixer.PCMBlock)
	close(ch)
	if err := pump(t.Context(), ch, nil); !errors.Is(err, errUnsubscribed) {
		t.Fatalf("closed channel: %v", err)
	}

	boom := errors.New("boom")
	ch = make(chan mixer.PCMBlock, 1)
	ch <- block(0)
	if err := pump(t.Context(), ch, func([]byte) error { return boom }); !errors.Is(err, boom) {
		t.Fatalf("write error: %v", err)
	}

	ctx, cancel := context.WithCancel(t.Context())
	cancel()
	if err := pump(ctx, make(chan mixer.PCMBlock), nil); err != nil {
		t.Fatalf("cancelled: %v", err)
	}
}

type flakySink struct {
	mu   sync.Mutex
	runs []time.Time
}

func (*flakySink) Name() string { return "flaky" }

func (s *flakySink) Run(_ context.Context, subscribe Subscribe) error {
	s.mu.Lock()
	s.runs = append(s.runs, time.Now())
	s.mu.Unlock()
	_, cancel := subscribe()
	cancel()
	return io.ErrUnexpectedEOF
}

func TestSuperviseBacksOff(t *testing.T) {
	s := &flakySink{}
	ctx, cancel := context.WithTimeout(t.Context(), 1600*time.Millisecond)
	defer cancel()
	f := &feed{}
	Supervise(ctx, s, f.subscribe(ctx, 0), quiet)
	s.mu.Lock()
	defer s.mu.Unlock()
	if len(s.runs) < 3 || len(s.runs) > 5 {
		t.Fatalf("%d runs in 1.6 s, want 3-5 with 250 ms doubling backoff", len(s.runs))
	}
	if gap := s.runs[2].Sub(s.runs[1]); gap < 450*time.Millisecond {
		t.Fatalf("second retry after %v, want about 500 ms", gap)
	}
	if f.subs != len(s.runs) {
		t.Fatalf("%d subscriptions for %d runs", f.subs, len(s.runs))
	}
}
