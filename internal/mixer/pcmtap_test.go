package mixer

import (
	"bytes"
	"sync"
	"testing"
	"testing/synctest"
	"time"
)

func drain(ch <-chan PCMBlock) (got []PCMBlock) {
	for {
		select {
		case b, ok := <-ch:
			if !ok {
				return got
			}
			got = append(got, b)
		default:
			return got
		}
	}
}

func TestSubscribePCMMatchesEncoderInput(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		h := newHarness(t, 0, nil)
		h.m.Cue(dcItem("a", SampleRate, 1000))
		time.Sleep(100 * time.Millisecond)
		blocks, cancel := h.m.SubscribePCM()
		var got []PCMBlock
		for range 10 {
			time.Sleep(100 * time.Millisecond)
			got = append(got, drain(blocks)...)
		}
		cancel()
		cancel()
		if _, ok := <-blocks; ok {
			t.Fatal("channel still open after cancel")
		}
		h.stop()

		if len(got) < 45 {
			t.Fatalf("got %d blocks in 1 s", len(got))
		}
		h.enc.mu.Lock()
		enc := bytes.Clone(h.enc.pcm)
		h.enc.mu.Unlock()
		for i, b := range got {
			if i > 0 && b.Pos != got[i-1].Pos+BlockFrames {
				t.Fatalf("block %d at %d follows %d", i, b.Pos, got[i-1].Pos)
			}
			off := int(b.Pos) * frameBytes
			if len(b.Data) != BlockFrames*frameBytes || off+len(b.Data) > len(enc) || !bytes.Equal(b.Data, enc[off:off+len(b.Data)]) {
				t.Fatalf("block %d at %d differs from the encoder's input", i, b.Pos)
			}
		}
	})
}

func TestSubscribePCMDropsLaggingSubscriber(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		h := newHarness(t, 0, nil)
		h.m.Cue(dcItem("a", 3*SampleRate, 1000))
		stuck, _ := h.m.SubscribePCM()
		live, cancel := h.m.SubscribePCM()
		defer cancel()
		var got []PCMBlock
		for range 20 {
			time.Sleep(100 * time.Millisecond)
			got = append(got, drain(live)...)
		}
		if n := len(drain(stuck)); n != tapBuffer {
			t.Fatalf("stuck subscriber kept %d blocks, want %d", n, tapBuffer)
		}
		if _, ok := <-stuck; ok {
			t.Fatal("lagging subscriber not dropped")
		}
		if len(got) < 95 || h.m.stats.lagged.Load() != 1 {
			t.Fatalf("live got %d blocks, lagged=%d", len(got), h.m.stats.lagged.Load())
		}
		if len(h.enc.left()) < 95*BlockFrames {
			t.Fatalf("encoder got %d frames", len(h.enc.left()))
		}
		h.stop()
		for range live {
		}
		after, _ := h.m.SubscribePCM()
		if _, ok := <-after; ok {
			t.Fatal("subscription after stop is open")
		}
	})
}

func TestSubscribePCMLimit(t *testing.T) {
	var tap pcmTap
	for range maxSubscribers {
		ch, _ := tap.subscribe()
		select {
		case <-ch:
			t.Fatal("subscription closed below the limit")
		default:
		}
	}
	if _, ok := <-mustSubscribe(&tap); ok {
		t.Fatal("subscription over the limit is open")
	}
}

func mustSubscribe(t *pcmTap) <-chan PCMBlock {
	ch, _ := t.subscribe()
	return ch
}

func TestSubscribePCMConcurrent(t *testing.T) {
	h := newHarness(t, 0, nil)
	h.m.Cue(dcItem("a", 10*SampleRate, 1000))
	var wg sync.WaitGroup
	for range 16 {
		wg.Go(func() {
			for range 20 {
				ch, cancel := h.m.SubscribePCM()
				select {
				case <-ch:
				case <-time.After(50 * time.Millisecond):
				}
				cancel()
			}
		})
	}
	time.Sleep(200 * time.Millisecond)
	h.stop()
	wg.Wait()
}
