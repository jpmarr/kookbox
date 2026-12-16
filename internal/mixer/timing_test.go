//go:build !race

package mixer

import (
	"context"
	"fmt"
	"io"
	"math/rand/v2"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"slices"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

func makeFixtures(t *testing.T, ffmpeg string, n int, minSec, maxSec int) []string {
	t.Helper()
	dir := t.TempDir()
	var paths []string
	for i := range n {
		ext := []string{"mp3", "flac"}[i%2]
		p := filepath.Join(dir, fmt.Sprintf("t%02d.%s", i, ext))
		dur := minSec + i%(maxSec-minSec+1)
		cmd := exec.CommandContext(t.Context(), ffmpeg, "-nostdin", "-loglevel", "error",
			"-f", "lavfi", "-i", fmt.Sprintf("sine=frequency=%d:sample_rate=44100:duration=%d", 200+40*i, dur),
			"-ac", "2", p)
		if out, err := cmd.CombinedOutput(); err != nil {
			t.Fatalf("fixture: %v %s", err, out)
		}
		paths = append(paths, p)
	}
	return paths
}

func fileItem(ffmpeg, id, path string) *Item {
	return &Item{ID: id, Open: func(ctx context.Context, _ time.Duration) (io.ReadCloser, error) {
		cmd := exec.CommandContext(ctx, ffmpeg, "-nostdin", "-hide_banner", "-loglevel", "error",
			"-i", "file:"+path, "-map", "0:a:0", "-vn", "-f", "s16le", "-acodec", "pcm_s16le",
			"-ac", "2", "-ar", strconv.Itoa(SampleRate), "pipe:1")
		cmd.WaitDelay = 2 * time.Second
		out, err := cmd.StdoutPipe()
		if err != nil {
			return nil, err
		}
		if err := cmd.Start(); err != nil {
			return nil, err
		}
		return &procReader{ReadCloser: out, cmd: cmd}, nil
	}}
}

type procReader struct {
	io.ReadCloser
	cmd *exec.Cmd
}

func (p *procReader) Close() error {
	_ = p.cmd.Process.Kill()
	_ = p.cmd.Wait()
	return nil
}

type timedEncoder struct {
	captureEncoder
	mu    sync.Mutex
	times []time.Time
}

func (e *timedEncoder) Write(p []byte) (int, error) {
	e.mu.Lock()
	e.times = append(e.times, time.Now())
	e.mu.Unlock()
	return len(p), nil
}

func (e *timedEncoder) blockTime(pos StreamPos) time.Time {
	e.mu.Lock()
	defer e.mu.Unlock()
	i := int(pos / blockFrames)
	if i >= len(e.times) {
		return time.Time{}
	}
	return e.times[i]
}

func TestSkipLatency(t *testing.T) {
	ffmpeg := ffmpegOrSkip(t)
	files := makeFixtures(t, ffmpeg, 4, 30, 30)
	enc := &timedEncoder{captureEncoder: captureEncoder{closed: make(chan struct{})}}
	started := make(chan Event, 16)
	m := New(Config{
		Encoder: func(context.Context) (Encoder, error) { return enc, nil },
		OnEvent: func(e Event) {
			if e.Kind == Started {
				started <- e
			}
		},
	})
	ctx, cancel := context.WithCancel(t.Context())
	done := make(chan struct{})
	go func() {
		_ = m.Run(ctx)
		close(done)
	}()
	defer func() { cancel(); <-done }()

	m.Cue(fileItem(ffmpeg, "first", files[0]))
	<-started
	const runs = 50
	measure := func(cold bool) []time.Duration {
		var lat []time.Duration
		for i := range runs {
			it := fileItem(ffmpeg, strconv.Itoa(i), files[i%len(files)])
			if !cold {
				m.Cue(it)
				time.Sleep(300 * time.Millisecond)
			}
			at := time.Now()
			if cold {
				m.Cue(it)
			}
			m.Skip()
			e := <-started
			var wrote time.Time
			for wrote.IsZero() {
				time.Sleep(5 * time.Millisecond)
				wrote = enc.blockTime(e.StreamPos)
			}
			lat = append(lat, wrote.Sub(at))
			time.Sleep(50 * time.Millisecond)
		}
		slices.Sort(lat)
		return lat
	}
	for _, cold := range []bool{false, true} {
		lat := measure(cold)
		p50, p95 := lat[len(lat)/2], lat[len(lat)*95/100]
		t.Logf("cold=%v skip→encoder p50=%v p95=%v max=%v", cold, p50, p95, lat[len(lat)-1])
		if p95 >= 100*time.Millisecond {
			t.Errorf("cold=%v p95 %v ≥ 100ms", cold, p95)
		}
	}
}

func soakDuration(t *testing.T) time.Duration {
	if v := os.Getenv("KOOKBOX_SOAK"); v != "" {
		d, err := time.ParseDuration(v)
		if err != nil {
			t.Fatalf("KOOKBOX_SOAK: %v", err)
		}
		return d
	}
	if testing.Short() {
		t.Skip("soak")
	}
	return 30 * time.Second
}

func ffmpegChildren() int {
	out, _ := exec.Command("pgrep", "-P", strconv.Itoa(os.Getpid()), "ffmpeg").Output()
	return len(strings.Fields(string(out)))
}

func openFDs() int {
	ents, _ := os.ReadDir("/dev/fd")
	return len(ents)
}

type soakListener struct {
	bytes atomic.Int64
	conns atomic.Int64
}

func (l *soakListener) run(ctx context.Context, url string, slow bool) {
	for ctx.Err() == nil {
		req, _ := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			time.Sleep(200 * time.Millisecond)
			continue
		}
		l.conns.Add(1)
		buf := make([]byte, 4096)
		for {
			n, err := resp.Body.Read(buf)
			l.bytes.Add(int64(n))
			if err != nil {
				break
			}
			if slow {
				time.Sleep(200 * time.Millisecond)
			}
		}
		_ = resp.Body.Close()
	}
}

func TestSoak(t *testing.T) {
	ffmpeg := ffmpegOrSkip(t)
	total := soakDuration(t)
	long := total >= 10*time.Minute
	minSec, maxSec, xf, skipEvery, sample := 3, 5, time.Second, 4*time.Second, 2*time.Second
	if long {
		minSec, maxSec, xf, skipEvery, sample = 20, 40, 3*time.Second, 45*time.Second, time.Minute
	}
	files := makeFixtures(t, ffmpeg, 6, minSec, maxSec)
	baseG := runtime.NumGoroutine()
	baseFD := openFDs()

	var m *Mixer
	var counts sync.Map
	r := rand.New(rand.NewPCG(7, 7))
	var rmu sync.Mutex
	pick := func(id int) *Item {
		rmu.Lock()
		defer rmu.Unlock()
		return fileItem(ffmpeg, strconv.Itoa(id), files[r.IntN(len(files))])
	}
	var nextID atomic.Int64
	m = New(Config{
		Crossfade: xf,
		Encoder:   FFmpegEncoder(ffmpeg),
		OnEvent: func(e Event) {
			v, _ := counts.LoadOrStore(e.Kind, new(atomic.Int64))
			v.(*atomic.Int64).Add(1)
			if e.Kind == Started || e.Kind == Failed {
				m.Cue(pick(int(nextID.Add(1))))
			}
		},
	})
	streams := NewStreams()
	streams.Add("soak", m)
	mux := http.NewServeMux()
	streams.Register(mux)
	srv := httptest.NewServer(mux)

	ctx, cancel := context.WithCancel(context.Background())
	runDone := make(chan struct{})
	start := time.Now()
	go func() {
		_ = m.Run(ctx)
		close(runDone)
	}()
	m.Cue(pick(0))

	lctx, lcancel := context.WithCancel(ctx)
	listeners := []*soakListener{{}, {}, {}}
	var lwg sync.WaitGroup
	for i, l := range listeners {
		lwg.Go(func() { l.run(lctx, srv.URL+"/rooms/soak/stream.mp3", i == 2) })
	}

	var maxDrift time.Duration
	var firstDrift *time.Duration
	tick := time.NewTicker(time.Second)
	nextSkip := time.Now().Add(skipEvery)
	nextSample := time.Now()
	measureFrom := time.Now()
	var firstBytes int64
	for time.Since(start) < total {
		<-tick.C
		drift := m.Position().Duration() - time.Since(start)
		if firstDrift == nil {
			firstDrift = &drift
		}
		if d := (drift - *firstDrift).Abs(); d > maxDrift {
			maxDrift = d
		}
		if time.Now().After(nextSkip) {
			rmu.Lock()
			op := r.IntN(3)
			rmu.Unlock()
			if op == 0 {
				m.Cue(pick(int(nextID.Add(1))))
			}
			m.Skip()
			nextSkip = time.Now().Add(skipEvery)
		}
		if time.Since(start) > 5*time.Second && firstBytes == 0 {
			measureFrom, firstBytes = time.Now(), listeners[0].bytes.Load()
		}
		if time.Now().After(nextSample) {
			var ms runtime.MemStats
			runtime.ReadMemStats(&ms)
			t.Logf("t=%v drift=%v maxDrift=%v goroutines=%d heapInuse=%dKiB fds=%d ffmpeg=%d underruns=%d restarts=%d overflows=%d listeners=%d",
				time.Since(start).Round(time.Second), drift-*firstDrift, maxDrift, runtime.NumGoroutine(), ms.HeapInuse>>10,
				openFDs(), ffmpegChildren(), m.stats.underruns.Load(), m.stats.restarts.Load(), m.stats.overflows.Load(), m.fan.count())
			nextSample = time.Now().Add(sample)
		}
		if c := ffmpegChildren(); c > 1+maxDecoders {
			t.Errorf("%d ffmpeg children", c)
		}
	}
	rate := float64(listeners[0].bytes.Load()-firstBytes) / time.Since(measureFrom).Seconds()
	lcancel()
	lwg.Wait()
	srv.Close()
	cancel()
	<-runDone
	tick.Stop()

	counts.Range(func(k, v any) bool {
		t.Logf("%v events: %d", k, v.(*atomic.Int64).Load())
		return true
	})
	t.Logf("max drift %v, listener rate %.0f B/s, reconnects slow=%d", maxDrift, rate, listeners[2].conns.Load())
	if maxDrift > 50*time.Millisecond {
		t.Errorf("max drift %v > 50ms", maxDrift)
	}
	if rate < 39000 || rate > 41000 {
		t.Errorf("listener rate %.0f B/s, want ≈40000", rate)
	}
	if n := m.stats.restarts.Load(); n != 0 {
		t.Errorf("%d encoder restarts", n)
	}
	if v, ok := counts.Load(Started); !ok || v.(*atomic.Int64).Load() < 3 {
		t.Error("too few tracks started")
	}
	deadline := time.Now().Add(5 * time.Second)
	for ffmpegChildren() > 0 || runtime.NumGoroutine() > baseG+2 {
		if time.Now().After(deadline) {
			t.Fatalf("after shutdown: %d ffmpeg children, %d goroutines (baseline %d)", ffmpegChildren(), runtime.NumGoroutine(), baseG)
		}
		time.Sleep(50 * time.Millisecond)
	}
	if fd := openFDs(); fd > baseFD+2 {
		t.Errorf("fds %d, baseline %d", fd, baseFD)
	}
}
