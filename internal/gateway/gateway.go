// Package gateway serves the realtime protocol over WebSocket at /ws.
package gateway

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"

	"github.com/coder/websocket"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
)

const (
	closeResync   websocket.StatusCode = 4001
	closeProtocol websocket.StatusCode = 4002
	closeRevoked  websocket.StatusCode = 4003
	closeAccess   websocket.StatusCode = 4004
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
	slowCommand       = time.Second
)

// Authenticator identifies the user behind an upgrade request and may refresh their session cookie on w.
type Authenticator interface {
	Authenticate(w http.ResponseWriter, r *http.Request) (auth.Principal, error)
}

// Revocations reports ended device sessions and lost room access.
type Revocations interface {
	OnRevoke(fn func(auth.Revocation)) (cancel func())
	DeviceActive(deviceID string) bool
}

// Projector must clone an event before changing it.
type Projector func(p auth.Principal, ev *kookboxv1.Event) *kookboxv1.Event

// Config requires Hub and Auth.
type Config struct {
	Hub      Hub
	Searcher Searcher
	Browser  Browser
	Rater    Rater
	Tagger   Tagger
	Charter  Charter
	Auth     Authenticator
	// Revocations, if set, closes revoked devices' sockets with 4003 and sockets of users who lost access with 4004.
	Revocations Revocations
	// AllowedOrigins come from ParseOrigins.
	AllowedOrigins []string
	SendBuffer     int
	Projector      Projector
	Log            *slog.Logger
	// BuildID is sent on every join so clients running another build reload.
	BuildID string

	beforeWrite func()
	slowCommand time.Duration
}

// Gateway serves /ws.
type Gateway struct {
	cfg     Config
	allowed map[string]bool

	mu       sync.Mutex
	closing  bool
	sessions map[*session]struct{}
	wg       sync.WaitGroup

	stopRevocations func()
}

// New returns a Gateway for cfg.
func New(cfg Config) *Gateway {
	if cfg.SendBuffer <= 0 {
		cfg.SendBuffer = defaultSendBuffer
	}
	if cfg.Log == nil {
		cfg.Log = slog.Default()
	}
	if cfg.slowCommand <= 0 {
		cfg.slowCommand = slowCommand
	}
	if cfg.Projector == nil {
		cfg.Projector = func(_ auth.Principal, ev *kookboxv1.Event) *kookboxv1.Event { return ev }
	}
	allowed := make(map[string]bool, len(cfg.AllowedOrigins))
	for _, o := range cfg.AllowedOrigins {
		allowed[o] = true
	}
	g := &Gateway{cfg: cfg, allowed: allowed, sessions: make(map[*session]struct{}), stopRevocations: func() {}}
	if cfg.Revocations != nil {
		g.stopRevocations = cfg.Revocations.OnRevoke(g.revoke)
	}
	return g
}

func (g *Gateway) revoke(rv auth.Revocation) {
	g.mu.Lock()
	var hit []*session
	for s := range g.sessions {
		if rv.Ends(s.principal.DeviceID, s.principal.UserID, 0, s.joinedRoom()) {
			hit = append(hit, s)
		}
	}
	g.mu.Unlock()
	reason := endRevoked
	if rv.DeviceID == "" {
		reason = endAccess
	}
	for _, s := range hit {
		s.terminate(reason)
	}
}

func (g *Gateway) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	if !g.originAllowed(r) {
		http.Error(w, "origin not allowed", http.StatusForbidden)
		return
	}
	p, err := g.cfg.Auth.Authenticate(w, r)
	if errors.Is(err, auth.ErrRateLimited) {
		http.Error(w, http.StatusText(http.StatusTooManyRequests), http.StatusTooManyRequests)
		return
	}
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
	if p.DeviceID != "" && g.cfg.Revocations != nil && !g.cfg.Revocations.DeviceActive(p.DeviceID) {
		s.terminate(endRevoked)
	}
	s.run()
}

// Shutdown drops any sessions still open when ctx expires.
func (g *Gateway) Shutdown(ctx context.Context) error {
	g.mu.Lock()
	g.closing = true
	sessions := make([]*session, 0, len(g.sessions))
	for s := range g.sessions {
		sessions = append(sessions, s)
	}
	g.mu.Unlock()

	g.stopRevocations()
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
		remaining := make([]*session, 0, len(g.sessions))
		for s := range g.sessions {
			remaining = append(remaining, s)
		}
		g.mu.Unlock()
		for _, s := range remaining {
			go func() { _ = s.conn.CloseNow() }()
		}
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

// Same-host matching ignores the scheme: TLS may terminate at a reverse proxy.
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
	return sameHost(origin, r.Host)
}

// sameHost treats a request Host without a port as the origin scheme's default port.
func sameHost(origin, requestHost string) bool {
	u, err := url.Parse(origin)
	if err != nil {
		return false
	}
	port := u.Port()
	if port == "" {
		port = defaultPorts[u.Scheme]
	}
	host, reqPort, err := net.SplitHostPort(requestHost)
	if err != nil {
		host, reqPort = strings.TrimSuffix(strings.TrimPrefix(requestHost, "["), "]"), defaultPorts[u.Scheme]
	}
	return strings.EqualFold(host, u.Hostname()) && reqPort == port
}

var defaultPorts = map[string]string{"http": "80", "https": "443"}

// ParseOrigins parses a comma-separated list of http(s) origins.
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
