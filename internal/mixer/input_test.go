package mixer

import (
	"context"
	"errors"
	"io"
	"slices"
	"sync"
	"sync/atomic"
	"testing"
	"testing/synctest"
	"time"
)

type liveReader struct {
	level  int16
	closed chan struct{}
	once   sync.Once
}

func (r *liveReader) Read(p []byte) (int, error) {
	select {
	case <-time.After(10 * time.Millisecond):
	case <-r.closed:
		return 0, io.EOF
	}
	return copy(p, dcPCM(SampleRate/100, r.level)), nil
}

func (r *liveReader) Close() error {
	r.once.Do(func() { close(r.closed) })
	return nil
}

func liveItem(level int16, failFirst int) (*Item, *liveReader, *atomic.Int32) {
	r := &liveReader{level: level, closed: make(chan struct{})}
	opens := &atomic.Int32{}
	return &Item{ID: "input", Open: func(context.Context, time.Duration) (io.ReadCloser, error) {
		if opens.Add(1) <= int32(failFirst) {
			return nil, errors.New("no such device")
		}
		return r, nil
	}}, r, opens
}

func count(pcm []int16, v int16) int {
	n := 0
	for _, s := range pcm {
		if s == v {
			n++
		}
	}
	return n
}

func TestInputMixesOnTopOfItemsAndStops(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		in, r, _ := liveItem(7, 0)
		h := newHarness(t, 0, nil)
		h.m.SetInput(in)
		time.Sleep(500 * time.Millisecond)
		h.m.Cue(dcItem("a", SampleRate/2, 100))
		time.Sleep(time.Second)
		h.m.SetInput(nil)
		time.Sleep(500 * time.Millisecond)
		synctest.Wait()
		select {
		case <-r.closed:
		default:
			t.Fatal("input reader not closed after SetInput(nil)")
		}
		off := h.m.Position()
		time.Sleep(200 * time.Millisecond)
		h.stop()

		s, e := h.one(Started, "a"), h.one(Ended, "a")
		pcm := h.enc.left()
		if n := count(pcm[:s.StreamPos], 7); n < SampleRate/3 {
			t.Fatalf("input alone: %d frames at its level", n)
		}
		if n := count(pcm[s.StreamPos:e.StreamPos], 107); n < SampleRate/3 {
			t.Fatalf("input over item: %d frames mixed", n)
		}
		if slices.ContainsFunc(pcm[off:], func(v int16) bool { return v != 0 }) {
			t.Fatal("audio after the input was cleared")
		}
		if len(h.eventsOf(Started, "input")) != 0 {
			t.Fatal("the input emitted item events")
		}
	})
}

func TestInputSilentWhilePausedAndFollowsVolume(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		in, _, _ := liveItem(8000, 0)
		h := newHarness(t, 0, nil)
		h.m.SetVolume(50)
		h.m.SetInput(in)
		time.Sleep(500 * time.Millisecond)
		h.m.Pause()
		time.Sleep(2 * time.Second)
		h.m.Resume()
		time.Sleep(500 * time.Millisecond)
		h.stop()

		p, r := h.one(Paused, ""), h.one(Resumed, "")
		pcm := h.enc.left()
		if slices.ContainsFunc(pcm[p.StreamPos:r.StreamPos], func(v int16) bool { return v != 0 }) {
			t.Fatal("input audible while paused")
		}
		if n := count(pcm[r.StreamPos:], 2000); n < SampleRate/4 {
			t.Fatalf("after resume: %d frames at volume 50", n)
		}
	})
}

func TestInputReopensAfterFailure(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		in, _, opens := liveItem(5, 2)
		h := newHarness(t, 0, nil)
		h.m.SetInput(in)
		time.Sleep(6 * time.Second)
		h.stop()
		if opens.Load() != 3 {
			t.Fatalf("opened %d times, want 3", opens.Load())
		}
		if n := count(h.enc.left(), 5); n < SampleRate {
			t.Fatalf("%d frames after reopening", n)
		}
	})
}

func TestInputRidesOutLateBlocks(t *testing.T) {
	in := &input{deck: &deck{ring: newRing(inputRingFrames)}, priming: true}
	block := slices.Repeat([]int16{5}, SampleRate*85/1000*channels)
	for i := range 3 {
		if err := in.ring.push(t.Context(), block); err != nil {
			t.Fatal(err)
		}
		if i == 0 {
			if l, _ := in.next(); l != 0 {
				t.Fatal("started on a single block")
			}
			continue
		}
		for f := range SampleRate / 10 {
			if l, _ := in.next(); l != 5 {
				t.Fatalf("block %d: ran dry after %d frames", i, f)
			}
		}
	}
}

func TestInputTrimBoundsLatency(t *testing.T) {
	in := &input{deck: &deck{ring: newRing(inputRingFrames)}}
	if err := in.ring.push(context.Background(), make([]int16, 2*SampleRate*4/10)); err != nil {
		t.Fatal(err)
	}
	in.trim()
	if n := in.ring.len(); n != inputTrimTo {
		t.Fatalf("ring holds %d frames after trim, want %d", n, inputTrimTo)
	}
	in.trim()
	if n := in.ring.len(); n != inputTrimTo {
		t.Fatalf("second trim dropped to %d", n)
	}
}
