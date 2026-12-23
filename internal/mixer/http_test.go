package mixer

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"strconv"
	"sync"
	"testing"
	"time"
)

type fakeMP3 struct {
	pr      *io.PipeReader
	pw      *io.PipeWriter
	pending int
}

func newFakeMP3() *fakeMP3 {
	pr, pw := io.Pipe()
	return &fakeMP3{pr: pr, pw: pw}
}

func (f *fakeMP3) Write(p []byte) (int, error) {
	f.pending += len(p)
	for f.pending >= mp3FrameSamples*frameBytes {
		f.pending -= mp3FrameSamples * frameBytes
		if _, err := f.pw.Write(mp3Frame()); err != nil {
			return 0, err
		}
	}
	return len(p), nil
}

func (f *fakeMP3) Read(p []byte) (int, error) { return f.pr.Read(p) }

func (f *fakeMP3) Close() error {
	_ = f.pw.CloseWithError(errors.New("closed"))
	_ = f.pr.CloseWithError(errors.New("closed"))
	return nil
}

func (f *fakeMP3) Delay() int { return 0 }

type fakeFactory struct {
	mu   sync.Mutex
	encs []*fakeMP3
}

func (ff *fakeFactory) new(context.Context) (Encoder, error) {
	ff.mu.Lock()
	defer ff.mu.Unlock()
	e := newFakeMP3()
	ff.encs = append(ff.encs, e)
	return e, nil
}

func (ff *fakeFactory) last() *fakeMP3 {
	ff.mu.Lock()
	defer ff.mu.Unlock()
	return ff.encs[len(ff.encs)-1]
}

func startStream(t *testing.T, factory EncoderFactory) (*Mixer, *httptest.Server) {
	t.Helper()
	return startStreamWith(t, factory, nil)
}

func startStreamWith(t *testing.T, factory EncoderFactory, connState func(net.Conn, http.ConnState)) (*Mixer, *httptest.Server) {
	t.Helper()
	return startStreamConfig(t, Config{Encoder: factory}, connState)
}

func startStreamConfig(t *testing.T, cfg Config, connState func(net.Conn, http.ConnState)) (*Mixer, *httptest.Server) {
	t.Helper()
	m := New(cfg)
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})
	go func() {
		_ = m.Run(ctx)
		close(done)
	}()
	streams := NewStreams()
	streams.Add("r1", m)
	mux := http.NewServeMux()
	streams.Register(mux, nil)
	srv := httptest.NewUnstartedServer(mux)
	srv.Config.ConnState = connState
	srv.Start()
	t.Cleanup(func() {
		streams.Close()
		srv.Close()
		cancel()
		<-done
	})
	return m, srv
}

func get(t *testing.T, method, url string) *http.Response {
	t.Helper()
	req, err := http.NewRequestWithContext(t.Context(), method, url, nil)
	if err != nil {
		t.Fatal(err)
	}
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	return resp
}

func readFrames(t *testing.T, r io.Reader, n int) {
	t.Helper()
	buf := make([]byte, mp3FrameBytes)
	for i := range n {
		if _, err := io.ReadFull(r, buf); err != nil {
			t.Fatalf("frame %d: %v", i, err)
		}
		if !validFrame(buf) {
			t.Fatalf("frame %d header % x", i, buf[:4])
		}
	}
}

func TestStreamHTTP(t *testing.T) {
	ff := &fakeFactory{}
	_, srv := startStream(t, ff.new)

	resp := get(t, http.MethodGet, srv.URL+"/rooms/r1/stream.mp3?sid=abc")
	defer func() { _ = resp.Body.Close() }()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("status %d", resp.StatusCode)
	}
	for k, want := range map[string]string{
		"Content-Type":                 "audio/mpeg",
		"Cache-Control":                "no-store",
		"Cross-Origin-Resource-Policy": "same-origin",
		"X-Kookbox-Stream-Epoch":       "0",
	} {
		if got := resp.Header.Get(k); got != want {
			t.Errorf("%s = %q, want %q", k, got, want)
		}
	}
	readFrames(t, resp.Body, 20)

	ar := get(t, http.MethodGet, srv.URL+"/rooms/r1/stream/anchor?sid=abc")
	defer func() { _ = ar.Body.Close() }()
	var an struct {
		Anchor
		LiveStreamPosMs int64
		LiveEpoch       uint64
	}
	if err := json.NewDecoder(ar.Body).Decode(&an); err != nil {
		t.Fatal(err)
	}
	if an.LiveEpoch != an.Epoch || an.LiveStreamPosMs < an.FirstFrameStreamPosMs {
		t.Fatalf("live position %d before the first frame %d", an.LiveStreamPosMs, an.FirstFrameStreamPosMs)
	}
	if strconv.FormatInt(an.FirstFrameStreamPosMs, 10) != resp.Header.Get("X-Kookbox-Stream-Pos") {
		t.Fatalf("anchor %+v vs header %q", an, resp.Header.Get("X-Kookbox-Stream-Pos"))
	}

	late := get(t, http.MethodGet, srv.URL+"/rooms/r1/stream.mp3")
	defer func() { _ = late.Body.Close() }()
	pos, _ := strconv.ParseInt(late.Header.Get("X-Kookbox-Stream-Pos"), 10, 64)
	if pos < an.FirstFrameStreamPosMs {
		t.Fatalf("late listener anchor %d before first %d", pos, an.FirstFrameStreamPosMs)
	}
	readFrames(t, late.Body, 5)
}

func TestStreamErrors(t *testing.T) {
	ff := &fakeFactory{}
	_, srv := startStream(t, ff.new)
	for _, tc := range []struct {
		method, path string
		want         int
	}{
		{http.MethodGet, "/rooms/nope/stream.mp3", http.StatusNotFound},
		{http.MethodGet, "/rooms/r1/stream.mp3?sid=a%20b", http.StatusBadRequest},
		{http.MethodGet, "/rooms/r1/stream/anchor?sid=unknown", http.StatusNotFound},
		{http.MethodHead, "/rooms/r1/stream.mp3", http.StatusOK},
	} {
		resp := get(t, tc.method, srv.URL+tc.path)
		_ = resp.Body.Close()
		if resp.StatusCode != tc.want {
			t.Errorf("%s %s = %d, want %d", tc.method, tc.path, resp.StatusCode, tc.want)
		}
	}

	_, noEnc := startStream(t, nil)
	time.Sleep(50 * time.Millisecond)
	resp := get(t, http.MethodGet, noEnc.URL+"/rooms/r1/stream.mp3")
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusServiceUnavailable {
		t.Fatalf("no encoder: %d", resp.StatusCode)
	}
}

func TestClosedStreamsRefuseListeners(t *testing.T) {
	f := newFanout()
	f.close()
	if _, _, _, err := f.subscribe(); err == nil {
		t.Fatal("subscribe after close")
	}

	ff := &fakeFactory{}
	m := New(Config{Encoder: ff.new})
	streams := NewStreams()
	streams.Add("r", m)
	streams.Remove("r")
	if _, _, _, err := m.out.fan.subscribe(); err == nil {
		t.Fatal("subscribe to removed room")
	}
}

func TestAnchorReleaseKeepsNewerRegistration(t *testing.T) {
	var a anchors
	old := a.set("s", Anchor{FirstFrameStreamPosMs: 1}, nil)
	a.set("s", Anchor{FirstFrameStreamPosMs: 2}, nil)
	a.release("s", old)
	a.mu.Lock()
	e := a.m["s"]
	a.mu.Unlock()
	if !e.expires.IsZero() || e.FirstFrameStreamPosMs != 2 {
		t.Fatalf("newer anchor changed: %+v", e)
	}
}

func TestEncoderRestartDisconnects(t *testing.T) {
	ff := &fakeFactory{}
	m, srv := startStream(t, ff.new)
	resp := get(t, http.MethodGet, srv.URL+"/rooms/r1/stream.mp3")
	defer func() { _ = resp.Body.Close() }()
	readFrames(t, resp.Body, 3)

	_ = ff.last().Close()
	if _, err := io.Copy(io.Discard, resp.Body); err != nil {
		t.Logf("body ended with %v", err)
	}
	deadline := time.Now().Add(5 * time.Second)
	for m.out.restarts.Load() == 0 || m.EncoderErr() != nil {
		if time.Now().After(deadline) {
			t.Fatal("encoder not restarted")
		}
		time.Sleep(10 * time.Millisecond)
	}
	again := get(t, http.MethodGet, srv.URL+"/rooms/r1/stream.mp3")
	defer func() { _ = again.Body.Close() }()
	if e := again.Header.Get("X-Kookbox-Stream-Epoch"); e != "1" {
		t.Fatalf("epoch %q after restart", e)
	}
	readFrames(t, again.Body, 3)
}

func TestFanoutDropsSlowListener(t *testing.T) {
	f := newFanout()
	l, _, _, err := f.subscribe()
	if err != nil {
		t.Fatal(err)
	}
	for i := range listenerFrames + 1 {
		f.publish(frame{pos: StreamPos(i)})
	}
	select {
	case <-l.gone:
	default:
		t.Fatal("slow listener not dropped")
	}
	if f.count() != 0 {
		t.Fatal("listener still registered")
	}

	var ls []*listener
	for range maxListeners {
		l, _, _, err := f.subscribe()
		if err != nil {
			t.Fatal(err)
		}
		ls = append(ls, l)
	}
	if _, _, _, err := f.subscribe(); !errors.Is(err, errTooManyListeners) {
		t.Fatalf("over cap: %v", err)
	}
	_, burst, _, _ := func() (*listener, []frame, uint64, error) {
		f.unsubscribe(ls[0])
		return f.subscribe()
	}()
	if len(burst) != burstFrames || burst[len(burst)-1].pos != listenerFrames {
		t.Fatalf("burst %d frames ending %d", len(burst), burst[len(burst)-1].pos)
	}
}

func TestStalledClientIsDropped(t *testing.T) {
	if testing.Short() {
		t.Skip("fills kernel socket buffers in real time")
	}
	ff := &fakeFactory{}
	m, srv := startStreamWith(t, ff.new, func(c net.Conn, s http.ConnState) {
		if tc, ok := c.(*net.TCPConn); ok && s == http.StateNew {
			_ = tc.SetWriteBuffer(4096)
		}
	})
	var d net.Dialer
	conn, err := d.DialContext(t.Context(), "tcp", srv.Listener.Addr().String())
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = conn.Close() }()
	if err := conn.(*net.TCPConn).SetReadBuffer(4096); err != nil {
		t.Fatal(err)
	}
	if _, err := io.WriteString(conn, "GET /rooms/r1/stream.mp3 HTTP/1.1\r\nHost: x\r\n\r\n"); err != nil {
		t.Fatal(err)
	}
	start := time.Now()
	for m.out.fan.count() == 0 {
		time.Sleep(10 * time.Millisecond)
	}
	for m.out.fan.count() != 0 {
		if time.Since(start) > 30*time.Second {
			t.Fatal("stalled client still subscribed")
		}
		time.Sleep(50 * time.Millisecond)
	}
	t.Logf("dropped after %v", time.Since(start).Round(time.Millisecond))
}

type silentEncoder struct{ closed chan struct{} }

func (s *silentEncoder) Write(p []byte) (int, error) { return len(p), nil }
func (s *silentEncoder) Read([]byte) (int, error) {
	<-s.closed
	return 0, io.EOF
}
func (s *silentEncoder) Close() error {
	select {
	case <-s.closed:
	default:
		close(s.closed)
	}
	return nil
}
func (s *silentEncoder) Delay() int { return 0 }

func TestSilentEncoderIsRestarted(t *testing.T) {
	if testing.Short() {
		t.Skip("waits for the output watchdog")
	}
	m, _ := startStream(t, func(context.Context) (Encoder, error) {
		return &silentEncoder{closed: make(chan struct{})}, nil
	})
	deadline := time.Now().Add(15 * time.Second)
	for m.out.restarts.Load() == 0 {
		if time.Now().After(deadline) {
			t.Fatal("silent encoder never restarted")
		}
		time.Sleep(100 * time.Millisecond)
	}
}
