package sink

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"net"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/mixer"
)

func listen(t *testing.T) net.Listener {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = ln.Close() })
	return ln
}

func TestSnapcastWritesPCMAndReconnects(t *testing.T) {
	const perConn = 10 * blockBytes
	ln := listen(t)
	got := make(chan []byte, 4)
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			b := make([]byte, perConn)
			_, err = io.ReadFull(c, b)
			_ = c.Close()
			if err == nil {
				got <- b
			}
		}
	}()

	ctx, cancel := context.WithCancel(t.Context())
	defer cancel()
	f := &feed{}
	go Supervise(ctx, &Snapcast{Addr: ln.Addr().String(), Stream: "kookbox", Log: quiet}, f.subscribe(ctx, -1), quiet)
	for conn := range 2 {
		select {
		case b := <-got:
			first := mixer.StreamPos(b[0]) * mixer.BlockFrames
			if conn == 0 && first != 0 {
				t.Fatalf("first connection starts at block %d", b[0])
			}
			for j := range 10 {
				want := block(first + mixer.StreamPos(j)*mixer.BlockFrames).Data
				if !bytes.Equal(b[j*blockBytes:(j+1)*blockBytes], want) {
					t.Fatalf("connection %d: block %d is not contiguous PCM", conn, j)
				}
			}
		case <-time.After(5 * time.Second):
			t.Fatalf("snapcast sink did not deliver on connection %d", conn)
		}
	}
}

func TestSnapcastWriteStallFails(t *testing.T) {
	ln := listen(t)
	go func() {
		c, err := ln.Accept()
		if err == nil {
			defer func() { _ = c.Close() }()
			time.Sleep(30 * time.Second)
		}
	}()
	f := &feed{}
	s := &Snapcast{Addr: ln.Addr().String(), Log: quiet}
	errc := make(chan error, 1)
	go func() { errc <- s.Run(t.Context(), f.subscribe(t.Context(), -1)) }()
	select {
	case err := <-errc:
		var ne net.Error
		if err == nil || !errors.As(err, &ne) || !ne.Timeout() {
			t.Fatalf("Run = %v, want a write timeout", err)
		}
	case <-time.After(20 * time.Second):
		t.Fatal("stalled snapserver not detected")
	}
}

func TestSnapcastRunStopsOnCancel(t *testing.T) {
	ln := listen(t)
	go func() {
		c, err := ln.Accept()
		if err == nil {
			_, _ = io.Copy(io.Discard, c)
		}
	}()
	ctx, cancel := context.WithCancel(t.Context())
	f := &feed{}
	errc := make(chan error, 1)
	go func() { errc <- (&Snapcast{Addr: ln.Addr().String(), Log: quiet}).Run(ctx, f.subscribe(ctx, 3)) }()
	time.Sleep(100 * time.Millisecond)
	cancel()
	select {
	case err := <-errc:
		if err != nil {
			t.Fatalf("Run = %v after cancel", err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("Run did not return after cancel")
	}
}

const statusFixture = `{"server":{"groups":[` +
	`{"id":"g1","stream_id":"kookbox","clients":[{"id":"mac","connected":true},{"id":"phone","connected":true},{"id":"old","connected":false}]},` +
	`{"id":"g2","stream_id":"other","clients":[{"id":"tv","connected":true}]}],` +
	`"streams":[{"id":"kookbox","status":"playing","uri":{"raw":"tcp://127.0.0.1:4953?name=kookbox&mode=server"}},{"id":"other","status":"idle"}]}}`

type fakeControl struct {
	requests chan int64
	conn     net.Conn
	w        *bufio.Writer
	mu       sync.Mutex
}

func serveControl(t *testing.T) (string, <-chan *fakeControl) {
	ln := listen(t)
	out := make(chan *fakeControl, 4)
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			fc := &fakeControl{requests: make(chan int64, 16), conn: c, w: bufio.NewWriter(c)}
			out <- fc
			go func() {
				sc := bufio.NewScanner(c)
				for sc.Scan() {
					var req struct {
						ID     int64  `json:"id"`
						Method string `json:"method"`
					}
					if json.Unmarshal(sc.Bytes(), &req) == nil && req.Method == "Server.GetStatus" {
						fc.requests <- req.ID
					}
				}
			}()
		}
	}()
	return ln.Addr().String(), out
}

func (fc *fakeControl) send(t *testing.T, s string, fragmented bool) {
	t.Helper()
	fc.mu.Lock()
	defer fc.mu.Unlock()
	line := s + "\n"
	if fragmented {
		_, _ = fc.conn.Write([]byte(line[:len(line)/2]))
		time.Sleep(20 * time.Millisecond)
		line = line[len(line)/2:]
	}
	if _, err := fc.conn.Write([]byte(line)); err != nil {
		t.Error(err)
	}
}

func (fc *fakeControl) next(t *testing.T) int64 {
	t.Helper()
	select {
	case id := <-fc.requests:
		return id
	case <-time.After(5 * time.Second):
		t.Fatal("no Server.GetStatus request")
		return 0
	}
}

func response(id int64, result string) string {
	return `{"id":` + itoa(id) + `,"jsonrpc":"2.0","result":` + result + `}`
}

func itoa(n int64) string { b, _ := json.Marshal(n); return string(b) }

func TestSnapcastControlReportsStatus(t *testing.T) {
	addr, conns := serveControl(t)
	s := &Snapcast{Control: addr, Stream: "kookbox", Log: quiet}
	reports := make(chan streamState, 8)
	ctx, cancel := context.WithCancel(t.Context())
	errc := make(chan error, 1)
	go func() { errc <- s.watchControl(ctx, func(st streamState) { reports <- st }) }()
	fc := <-conns

	id := fc.next(t)
	fc.send(t, `{"jsonrpc":"2.0","method":"Client.OnVolumeChanged","params":{"id":"mac"}}`, false)
	fc.send(t, response(id+100, `{"server":{}}`), false)
	fc.send(t, response(id, statusFixture), true)
	want := streamState{found: true, status: "playing", clients: 2}
	if st := <-reports; st != want {
		t.Fatalf("status = %+v, want %+v", st, want)
	}

	start := time.Now()
	id = fc.next(t)
	if d := time.Since(start); d > 3*time.Second {
		t.Fatalf("notification refresh after %v", d)
	}
	fc.send(t, response(id, strings.ReplaceAll(statusFixture, `"id":"kookbox"`, `"id":"renamed"`)), false)
	if st := <-reports; st.found {
		t.Fatalf("renamed stream still found: %+v", st)
	}

	cancel()
	if err := <-errc; err != nil && !errors.Is(err, net.ErrClosed) {
		t.Fatalf("watchControl = %v after cancel", err)
	}
}

func TestSnapcastControlErrors(t *testing.T) {
	addr, conns := serveControl(t)
	s := &Snapcast{Control: addr, Stream: "kookbox", Log: quiet}
	errc := make(chan error, 1)
	go func() { errc <- s.watchControl(t.Context(), func(streamState) {}) }()
	fc := <-conns
	id := fc.next(t)
	fc.send(t, `{"id":`+itoa(id)+`,"jsonrpc":"2.0","error":{"code":-32601,"message":"Method not found"}}`, false)
	if err := <-errc; err == nil || !strings.Contains(err.Error(), "Method not found") {
		t.Fatalf("watchControl = %v", err)
	}

	go func() { errc <- s.watchControl(t.Context(), func(streamState) {}) }()
	fc = <-conns
	fc.next(t)
	_ = fc.conn.Close()
	if err := <-errc; err == nil {
		t.Fatal("closed control connection: want error")
	}

	go func() { errc <- s.watchControl(t.Context(), func(streamState) {}) }()
	fc = <-conns
	fc.next(t)
	for range 3 {
		fc.send(t, `{"jsonrpc":"2.0","method":"Stream.OnUpdate","params":{}}`, false)
	}
	select {
	case err := <-errc:
		if err == nil || !strings.Contains(err.Error(), "timed out") {
			t.Fatalf("silent snapserver: %v", err)
		}
	case <-time.After(rpcTimeout + 3*time.Second):
		t.Fatal("silent snapserver not detected")
	}
	select {
	case id := <-fc.requests:
		t.Fatalf("request %d sent while one was outstanding", id)
	default:
	}
}
