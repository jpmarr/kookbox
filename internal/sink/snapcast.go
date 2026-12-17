package sink

import (
	"context"
	"log/slog"
	"net"
	"sync"
	"time"
)

const (
	dialTimeout = 3 * time.Second
	sendBuffer  = 64 << 10
)

// Snapcast writes the room's PCM to a snapserver TCP source configured as
// tcp://<addr>?name=<Stream>&mode=server&sampleformat=48000:16:2, and reports the stream's status from snapserver's JSON-RPC control port.
type Snapcast struct {
	Addr    string
	Control string
	Stream  string
	Log     *slog.Logger
}

// Name implements Sink.
func (s *Snapcast) Name() string { return "snapcast " + s.Addr }

// Run implements Sink.
func (s *Snapcast) Run(ctx context.Context, subscribe Subscribe) error {
	d := net.Dialer{Timeout: dialTimeout, KeepAlive: 15 * time.Second}
	conn, err := d.DialContext(ctx, "tcp", s.Addr)
	if err != nil {
		return err
	}
	if tc, ok := conn.(*net.TCPConn); ok {
		_ = tc.SetWriteBuffer(sendBuffer)
	}
	ctx, cancel := context.WithCancel(ctx)
	stop := context.AfterFunc(ctx, func() { _ = conn.Close() })
	var wg sync.WaitGroup
	defer func() {
		cancel()
		stop()
		_ = conn.Close()
		wg.Wait()
	}()
	if s.Control != "" {
		wg.Go(func() { s.monitor(ctx) })
	}
	s.Log.Info("snapcast: connected", "addr", s.Addr)

	blocks, unsubscribe := subscribe()
	defer unsubscribe()
	err = pump(ctx, blocks, func(p []byte) error {
		if err := conn.SetWriteDeadline(time.Now().Add(writeTimeout)); err != nil {
			return err
		}
		_, err := conn.Write(p)
		return err
	})
	if tc, ok := conn.(*net.TCPConn); ok && err != nil {
		_ = tc.SetLinger(0)
	}
	return err
}
