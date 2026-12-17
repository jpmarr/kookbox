package mixer

import (
	"bytes"
	"context"
	"encoding/binary"
	"errors"
	"io"
	"math"
	"slices"
	"sync"
	"testing"
	"testing/synctest"
	"time"
)

func dcPCM(frames int, level int16) []byte {
	b := make([]byte, frames*frameBytes)
	for i := 0; i < len(b); i += 2 {
		binary.LittleEndian.PutUint16(b[i:], uint16(level))
	}
	return b
}

func dcItem(id string, frames int, level int16) *Item {
	pcm := dcPCM(frames, level)
	return &Item{ID: id, Open: func(context.Context, time.Duration) (io.ReadCloser, error) {
		return io.NopCloser(bytes.NewReader(pcm)), nil
	}}
}

type captureEncoder struct {
	mu     sync.Mutex
	pcm    []byte
	closed chan struct{}
	out    chan struct{}
	once   sync.Once
}

func newCaptureEncoder() *captureEncoder {
	return &captureEncoder{closed: make(chan struct{}), out: make(chan struct{}, 1024)}
}

func (c *captureEncoder) Write(p []byte) (int, error) {
	c.mu.Lock()
	c.pcm = append(c.pcm, p...)
	c.mu.Unlock()
	c.produced()
	return len(p), nil
}

func (c *captureEncoder) produced() {
	select {
	case c.out <- struct{}{}:
	default:
	}
}

func (c *captureEncoder) Read(p []byte) (int, error) {
	select {
	case <-c.out:
		return copy(p, mp3Frame()), nil
	case <-c.closed:
		return 0, io.EOF
	}
}

func mp3Frame() []byte {
	f := make([]byte, mp3FrameBytes)
	copy(f, []byte{0xFF, 0xFB, 0xE4, 0x00})
	return f
}

func (c *captureEncoder) Close() error {
	c.once.Do(func() { close(c.closed) })
	return nil
}

func (c *captureEncoder) Delay() int { return 0 }

func (c *captureEncoder) left() []int16 {
	c.mu.Lock()
	defer c.mu.Unlock()
	out := make([]int16, len(c.pcm)/frameBytes)
	for i := range out {
		out[i] = int16(binary.LittleEndian.Uint16(c.pcm[i*frameBytes:]))
	}
	return out
}

type harness struct {
	t      *testing.T
	m      *Mixer
	enc    *captureEncoder
	mu     sync.Mutex
	events []Event
	cancel context.CancelFunc
	done   chan struct{}
}

func newHarness(t *testing.T, xf time.Duration, onEv func(h *harness, e Event)) *harness {
	t.Helper()
	h := &harness{t: t, enc: newCaptureEncoder(), done: make(chan struct{})}
	h.m = New(Config{
		Crossfade: xf,
		Encoder:   func(context.Context) (Encoder, error) { return h.enc, nil },
		OnEvent: func(e Event) {
			h.mu.Lock()
			h.events = append(h.events, e)
			h.mu.Unlock()
			if onEv != nil {
				onEv(h, e)
			}
		},
	})
	ctx, cancel := context.WithCancel(context.Background())
	h.cancel = cancel
	go func() {
		_ = h.m.Run(ctx)
		close(h.done)
	}()
	return h
}

func (h *harness) stop() {
	h.cancel()
	<-h.done
}

func (h *harness) eventsOf(kind EventKind, id string) []Event {
	h.mu.Lock()
	defer h.mu.Unlock()
	var out []Event
	for _, e := range h.events {
		if e.Kind == kind && (id == "" || e.ItemID == id) {
			out = append(out, e)
		}
	}
	return out
}

func (h *harness) one(kind EventKind, id string) Event {
	h.t.Helper()
	evs := h.eventsOf(kind, id)
	if len(evs) != 1 {
		h.t.Fatalf("%v %q: got %d events, want 1: %+v", kind, id, len(evs), h.events)
	}
	return evs[0]
}

func cueChain(items ...*Item) func(h *harness, e Event) {
	return func(h *harness, e Event) {
		if e.Kind != Started {
			return
		}
		for i, it := range items[:len(items)-1] {
			if it.ID == e.ItemID {
				h.m.Cue(items[i+1])
			}
		}
	}
}

func TestGapless(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		a, b := dcItem("a", 30000, 1000), dcItem("b", 20000, 2000)
		h := newHarness(t, 0, cueChain(a, b))
		h.m.Cue(a)
		time.Sleep(2 * time.Second)
		h.stop()

		sa, ea := h.one(Started, "a"), h.one(Ended, "a")
		sb, eb := h.one(Started, "b"), h.one(Ended, "b")
		if ea.StreamPos-sa.StreamPos != 30000 || sb.StreamPos != ea.StreamPos || eb.StreamPos-sb.StreamPos != 20000 {
			t.Fatalf("positions a=%d..%d b=%d..%d", sa.StreamPos, ea.StreamPos, sb.StreamPos, eb.StreamPos)
		}
		if ea.Reason != Finished || ea.Err != nil {
			t.Fatalf("end a: %+v", ea)
		}
		pcm := h.enc.left()
		for i, v := range pcm {
			want := int16(0)
			switch p := StreamPos(i); {
			case p >= sa.StreamPos && p < ea.StreamPos:
				want = 1000
			case p >= sb.StreamPos && p < eb.StreamPos:
				want = 2000
			}
			if v != want {
				t.Fatalf("sample %d = %d, want %d", i, v, want)
			}
		}
	})
}

func TestCrossfade(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		xf := 100 * time.Millisecond
		n := framesFor(xf)
		a, b := dcItem("a", SampleRate, 8000), dcItem("b", SampleRate, 4000)
		h := newHarness(t, xf, cueChain(a, b))
		h.m.Cue(a)
		time.Sleep(3 * time.Second)
		h.stop()

		sa, ea, sb := h.one(Started, "a"), h.one(Ended, "a"), h.one(Started, "b")
		if ea.StreamPos != sb.StreamPos || ea.StreamPos-sa.StreamPos != StreamPos(SampleRate-n) {
			t.Fatalf("a=%d..%d b starts %d", sa.StreamPos, ea.StreamPos, sb.StreamPos)
		}
		pcm := h.enc.left()
		for i := range n {
			tt := float64(i) / float64(n)
			want := 8000*math.Cos(tt*math.Pi/2) + 4000*math.Sin(tt*math.Pi/2)
			if got := float64(pcm[int(sb.StreamPos)+i]); math.Abs(got-want) > 2 {
				t.Fatalf("crossfade frame %d = %v, want %v", i, got, want)
			}
		}
		if pcm[int(sb.StreamPos)+n] != 4000 {
			t.Fatalf("after crossfade = %d", pcm[int(sb.StreamPos)+n])
		}
		if eb := h.one(Ended, "b"); eb.StreamPos-sb.StreamPos != StreamPos(SampleRate) {
			t.Fatalf("b length %d", eb.StreamPos-sb.StreamPos)
		}
	})
}

func TestCrossfadeShortTrack(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		a, b, c := dcItem("a", SampleRate, 1000), dcItem("b", 960, 2000), dcItem("c", SampleRate, 3000)
		h := newHarness(t, 100*time.Millisecond, cueChain(a, b, c))
		h.m.Cue(a)
		time.Sleep(4 * time.Second)
		h.stop()
		for _, id := range []string{"a", "b", "c"} {
			h.one(Started, id)
			h.one(Ended, id)
		}
		sb, eb, sc := h.one(Started, "b"), h.one(Ended, "b"), h.one(Started, "c")
		if eb.StreamPos-sb.StreamPos != 960 || sc.StreamPos != eb.StreamPos {
			t.Fatalf("b=%d..%d c starts %d: b must play out before c", sb.StreamPos, eb.StreamPos, sc.StreamPos)
		}
		pcm := h.enc.left()
		if got := pcm[int(sb.StreamPos)+959]; got < 1990 || got > 2010 {
			t.Fatalf("end of b = %d, want b at full level", got)
		}
	})
}

func TestSkipItemIgnoresAStaleItem(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		a, b := dcItem("a", 10*SampleRate, 10000), dcItem("b", 10*SampleRate, 5000)
		h := newHarness(t, 0, cueChain(a, b))
		h.m.Cue(a)
		time.Sleep(time.Second)
		h.m.SkipItem("a")
		time.Sleep(time.Second)
		h.m.SkipItem("a")
		time.Sleep(time.Second)
		h.stop()

		if ea := h.one(Ended, "a"); ea.Reason != Skipped {
			t.Fatalf("a reason %v", ea.Reason)
		}
		h.one(Started, "b")
		if got := h.eventsOf(Ended, "b"); len(got) != 0 {
			t.Fatalf("a stale skip ended b: %+v", got)
		}
	})
}

func TestSkip(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		a, b := dcItem("a", 10*SampleRate, 10000), dcItem("b", SampleRate, 5000)
		h := newHarness(t, 0, cueChain(a, b))
		h.m.Cue(a)
		time.Sleep(time.Second)
		skipAt := h.m.Position()
		h.m.Skip()
		time.Sleep(time.Second)
		h.stop()

		ea, sb := h.one(Ended, "a"), h.one(Started, "b")
		if ea.Reason != Skipped {
			t.Fatalf("reason %v", ea.Reason)
		}
		if lat := sb.StreamPos - skipAt; lat < 0 || lat > blockFrames {
			t.Fatalf("b started %d frames after skip", lat)
		}
		pcm := h.enc.left()
		p := int(sb.StreamPos)
		if got := pcm[p]; got < 14990 || got > 15000 {
			t.Fatalf("first frame after skip = %d, want a+b", got)
		}
		if got := pcm[p+skipFade]; got != 5000 {
			t.Fatalf("after skip fade = %d", got)
		}
		if got := pcm[p+skipFade/2]; got < 9900 || got > 10100 {
			t.Fatalf("mid skip fade = %d", got)
		}
	})
}

func TestFailures(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		boom := errors.New("boom")
		bad := &Item{ID: "bad", Open: func(context.Context, time.Duration) (io.ReadCloser, error) { return nil, boom }}
		empty := dcItem("empty", 0, 0)
		ok := dcItem("ok", 1000, 1)
		h := newHarness(t, 0, nil)
		h.m.Cue(bad)
		time.Sleep(100 * time.Millisecond)
		h.m.Cue(empty)
		time.Sleep(100 * time.Millisecond)
		h.m.Cue(ok)
		time.Sleep(100 * time.Millisecond)
		h.stop()

		if f := h.one(Failed, "bad"); !errors.Is(f.Err, boom) {
			t.Fatalf("bad: %v", f.Err)
		}
		if f := h.one(Failed, "empty"); !errors.Is(f.Err, errNoAudio) {
			t.Fatalf("empty: %v", f.Err)
		}
		if len(h.eventsOf(Started, "bad"))+len(h.eventsOf(Started, "empty")) != 0 {
			t.Fatal("failed items started")
		}
		h.one(Started, "ok")
	})
}

type gatedReader struct {
	ctx   context.Context
	gate  chan []byte
	rest  []byte
	close chan struct{}
}

func (g *gatedReader) Read(p []byte) (int, error) {
	for len(g.rest) == 0 {
		select {
		case b, ok := <-g.gate:
			if !ok {
				return 0, io.EOF
			}
			g.rest = b
		case <-g.ctx.Done():
			return 0, g.ctx.Err()
		}
	}
	n := copy(p, g.rest)
	g.rest = g.rest[n:]
	return n, nil
}

func (g *gatedReader) Close() error {
	close(g.close)
	return nil
}

func gatedItem(id string) (*Item, chan []byte, chan struct{}) {
	gate, closed := make(chan []byte), make(chan struct{})
	return &Item{ID: id, Open: func(ctx context.Context, _ time.Duration) (io.ReadCloser, error) {
		return &gatedReader{ctx: ctx, gate: gate, close: closed}, nil
	}}, gate, closed
}

func TestStallAndReplace(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		a, gate, aClosed := gatedItem("a")
		h := newHarness(t, 0, nil)
		h.m.Cue(a)
		gate <- dcPCM(1000, 7)
		time.Sleep(time.Second)
		gate <- dcPCM(1000, 7)
		time.Sleep(time.Second)
		stalls, unstalls := h.eventsOf(Stalled, "a"), h.eventsOf(Unstalled, "a")
		if len(stalls) != 2 || len(unstalls) != 1 {
			t.Fatalf("events %+v", h.events)
		}
		if stalls[0].Elapsed != 1000 || unstalls[0].Elapsed != 1000 || stalls[1].Elapsed != 2000 {
			t.Fatalf("elapsed: stalls %d, %d; unstall %d", stalls[0].Elapsed, stalls[1].Elapsed, unstalls[0].Elapsed)
		}

		pending, _, pClosed := gatedItem("pending")
		h.m.Cue(pending)
		time.Sleep(100 * time.Millisecond)
		h.m.Cue(dcItem("b", 100, 1))
		time.Sleep(100 * time.Millisecond)
		synctest.Wait()
		select {
		case <-pClosed:
		default:
			t.Fatal("replaced cue was not closed")
		}
		h.stop()
		select {
		case <-aClosed:
		default:
			t.Fatal("current deck was not closed on stop")
		}
		if len(h.eventsOf(Started, "pending")) != 0 {
			t.Fatal("replaced cue started")
		}
	})
}

func TestPause(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		a := dcItem("a", SampleRate, 3)
		h := newHarness(t, 0, nil)
		h.m.Cue(a)
		time.Sleep(500 * time.Millisecond)
		h.m.Pause()
		time.Sleep(2 * time.Second)
		h.m.Resume()
		time.Sleep(time.Second)
		h.stop()

		s, p, r := h.one(Started, "a"), h.one(Paused, "a"), h.one(Resumed, "a")
		if s.Elapsed != 0 || p.Elapsed != p.StreamPos-s.StreamPos || r.Elapsed != p.Elapsed {
			t.Fatalf("elapsed: started %d, paused %d at +%d, resumed %d", s.Elapsed, p.Elapsed, p.StreamPos-s.StreamPos, r.Elapsed)
		}
		pcm := h.enc.left()
		if slices.ContainsFunc(pcm[p.StreamPos:r.StreamPos], func(v int16) bool { return v != 0 }) {
			t.Fatal("audio while paused")
		}
		played := 0
		for _, v := range pcm {
			if v == 3 {
				played++
			}
		}
		if played != SampleRate {
			t.Fatalf("played %d frames of a, want %d", played, SampleRate)
		}
	})
}

func TestSkipWhilePaused(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		a, b := dcItem("a", 10*SampleRate, 100), dcItem("b", SampleRate, 7)
		h := newHarness(t, 0, cueChain(a, b))
		h.m.Cue(a)
		time.Sleep(500 * time.Millisecond)
		h.m.Pause()
		time.Sleep(100 * time.Millisecond)
		h.m.Skip()
		time.Sleep(100 * time.Millisecond)
		h.m.Resume()
		time.Sleep(500 * time.Millisecond)
		h.stop()

		r := h.one(Resumed, "")
		pcm := h.enc.left()
		if got := pcm[r.StreamPos]; got != 7 {
			t.Fatalf("first frame after resume = %d, want b alone", got)
		}
	})
}

func TestPositionTracksClock(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		h := newHarness(t, 0, nil)
		time.Sleep(10*time.Second + time.Millisecond)
		if got := h.m.Position(); got != 10*SampleRate {
			t.Fatalf("position %d, want %d", got, 10*SampleRate)
		}
		h.stop()
	})
}

func TestVolumeRampsWithoutSteps(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		a := dcItem("a", 2*SampleRate, 8000)
		h := newHarness(t, 0, nil)
		h.m.SetVolume(50)
		h.m.Cue(a)
		time.Sleep(time.Second)
		h.m.SetVolume(0)
		time.Sleep(500 * time.Millisecond)
		h.stop()

		start := h.one(Started, "a").StreamPos
		pcm := h.enc.left()[start:]
		if pcm[0] != 2000 {
			t.Fatalf("first sample at volume 50 = %d, want 2000", pcm[0])
		}
		for i := 1; i < len(pcm); i++ {
			if d := int(pcm[i-1]) - int(pcm[i]); d < 0 || d > 3 {
				t.Fatalf("sample %d: %d -> %d", i, pcm[i-1], pcm[i])
			}
		}
		if last := pcm[len(pcm)-1]; last != 0 {
			t.Fatalf("last sample at volume 0 = %d", last)
		}
	})
}
