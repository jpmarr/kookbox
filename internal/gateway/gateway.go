// Package gateway serves the realtime protocol over WebSocket at /ws.
//
// Each Command gets exactly one Result, in command order. A JoinRoom Result
// is followed by replayed events or a Snapshot, then live events. A session
// that falls behind is closed with CloseResync; the client reconnects and
// rejoins with its (epoch, last_seq) cursor.
package gateway

import (
	"context"
	"fmt"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"

	"github.com/coder/websocket"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
)

// Close codes sent by the server.
const (
	CloseResync      websocket.StatusCode = 4001
	CloseProtocol    websocket.StatusCode = 4002
	CloseAuthRevoked websocket.StatusCode = 4003
)

const (
	defaultSendBuffer = 1024
	commandBuffer     = 16
	readLimit         = 64 << 10
	commandTimeout    = 10 * time.Second
	joinTimeout       = 10 * time.Second
	writeTimeout      = 10 * time.Second
	pingInterval      = 30 * time.Second
	pingTimeout       = 10 * time.Second
)

// Authenticator identifies the user behind an upgrade request.
type Authenticator interface {
	Authenticate(r *http.Request) (auth.Principal, error)
}

// Projector adapts a shared event for one connection. It must clone
// before changing anything.
type Projector func(p auth.Principal, ev *kookboxv1.Event) *kookboxv1.Event

// Config configures a Gateway. Hub and Auth are required.
type Config struct {
	Hub      Hub
	Searcher Searcher
	Auth     Authenticator
	// AllowedOrigins are normalised origins (see ParseOrigins) accepted in
	// addition to same-host origins.
	AllowedOrigins []string
	SendBuffer     int
	Projector      Projector

	beforeWrite func()
}

// Gateway is the /ws handler.
type Gateway struct {
	cfg     Config
	allowed map[string]bool

	mu       sync.Mutex
	closing  bool
	sessions map[*session]struct{}
	wg       sync.WaitGroup
}

// New returns a Gateway for cfg.
func New(cfg Config) *Gateway {
	if cfg.SendBuffer <= 0 {
		cfg.SendBuffer = defaultSendBuffer
	}
	if cfg.Projector == nil {
		cfg.Projector = func(_ auth.Principal, ev *kookboxv1.Event) *kookboxv1.Event { return ev }
	}
	allowed := make(map[string]bool, len(cfg.AllowedOrigins))
	for _, o := range cfg.AllowedOrigins {
		allowed[o] = true
	}
	return &Gateway{cfg: cfg, allowed: allowed, sessions: make(map[*session]struct{})}
}

func (g *Gateway) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	if !g.originAllowed(r) {
		http.Error(w, "origin not allowed", http.StatusForbidden)
		return
	}
	p, err := g.cfg.Auth.Authenticate(r)
	if err != nil {
		http.Error(w, http.StatusText(http.StatusUnauthorized), http.StatusUnauthorized)
		return
	}
	if !g.acquire() {
		http.Error(w, "server shutting down", http.StatusServiceUnavailable)
		return
	}
	defer g.wg.Done()

	conn, err := websocket.Accept(w, r, &websocket.AcceptOptions{InsecureSkipVerify: true})
	if err != nil {
		return
	}
	conn.SetReadLimit(readLimit)

	s := newSession(g, conn, p)
	if !g.register(s) {
		_ = conn.Close(websocket.StatusGoingAway, "server shutting down")
		return
	}
	defer g.unregister(s)
	s.run()
}

// Shutdown closes every session with StatusGoingAway and refuses new ones.
// When ctx expires first, the remaining connections are dropped.
func (g *Gateway) Shutdown(ctx context.Context) error {
	g.mu.Lock()
	g.closing = true
	sessions := make([]*session, 0, len(g.sessions))
	for s := range g.sessions {
		sessions = append(sessions, s)
	}
	g.mu.Unlock()

	for _, s := range sessions {
		s.terminate(endShutdown)
	}
	done := make(chan struct{})
	go func() { g.wg.Wait(); close(done) }()
	select {
	case <-done:
		return nil
	case <-ctx.Done():
		g.mu.Lock()
		for s := range g.sessions {
			_ = s.conn.CloseNow()
		}
		g.mu.Unlock()
		return ctx.Err()
	}
}

func (g *Gateway) acquire() bool {
	g.mu.Lock()
	defer g.mu.Unlock()
	if g.closing {
		return false
	}
	g.wg.Add(1)
	return true
}

func (g *Gateway) register(s *session) bool {
	g.mu.Lock()
	defer g.mu.Unlock()
	if g.closing {
		return false
	}
	g.sessions[s] = struct{}{}
	return true
}

func (g *Gateway) unregister(s *session) {
	g.mu.Lock()
	delete(g.sessions, s)
	g.mu.Unlock()
}

// The same-host match ignores the scheme because TLS usually terminates at
// a reverse proxy, so the server cannot see the public scheme.
func (g *Gateway) originAllowed(r *http.Request) bool {
	values := r.Header.Values("Origin")
	switch len(values) {
	case 0:
		return true
	case 1:
	default:
		return false
	}
	origin, err := normaliseOrigin(values[0])
	if err != nil {
		return false
	}
	if g.allowed[origin] {
		return true
	}
	_, host, _ := strings.Cut(origin, "://")
	return host == stripDefaultPort(strings.ToLower(r.Host))
}

// ParseOrigins parses a comma-separated list of origins such as
// "https://kookbox.example.ts.net,http://localhost:5050".
func ParseOrigins(list string) ([]string, error) {
	var out []string
	for item := range strings.SplitSeq(list, ",") {
		item = strings.TrimSpace(item)
		if item == "" {
			continue
		}
		o, err := normaliseOrigin(item)
		if err != nil {
			return nil, err
		}
		out = append(out, o)
	}
	return out, nil
}

func normaliseOrigin(s string) (string, error) {
	u, err := url.Parse(s)
	if err != nil {
		return "", fmt.Errorf("origin %q: %w", s, err)
	}
	scheme := strings.ToLower(u.Scheme)
	if (scheme != "http" && scheme != "https") || u.Host == "" || u.User != nil ||
		(u.Path != "" && u.Path != "/") || u.RawQuery != "" || u.Fragment != "" {
		return "", fmt.Errorf("origin %q: must be http(s)://host[:port]", s)
	}
	host := strings.ToLower(u.Host)
	if p := u.Port(); (scheme == "http" && p == "80") || (scheme == "https" && p == "443") {
		host = strings.TrimSuffix(host, ":"+p)
	}
	return scheme + "://" + host, nil
}

func stripDefaultPort(host string) string {
	if h, ok := strings.CutSuffix(host, ":80"); ok {
		return h
	}
	if h, ok := strings.CutSuffix(host, ":443"); ok {
		return h
	}
	return host
}
