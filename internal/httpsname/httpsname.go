// Package httpsname gives an install a <label>.kookbox.direct name from the kookbox name service, keeps its A
// record on the LAN IP and serves a Let's Encrypt certificate for it, obtained by DNS-01 through the service.
package httpsname

import (
	"bytes"
	"context"
	"crypto/sha256"
	"crypto/tls"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/caddyserver/certmagic"
	"github.com/libdns/libdns"
	"go.uber.org/zap"
	"go.uber.org/zap/zapcore"
)

// Config sets up a Name.
type Config struct {
	Service string
	Dir     string
	Port    string
	LANIP   func() (netip.Addr, bool)
	Log     *slog.Logger
	// CA defaults to Let's Encrypt production.
	CA       string
	Interval time.Duration
}

type creds struct {
	Label  string `json:"label"`
	FQDN   string `json:"fqdn"`
	Secret string `json:"secret"`
}

// Name is this install's https name and certificate.
type Name struct {
	cfg    Config
	cache  *certmagic.Cache
	magic  *certmagic.Config
	http   *http.Client
	manage func(context.Context, []string) error

	mu        sync.Mutex
	creds     creds
	published netip.Addr
	current   netip.Addr
	managing  bool
	lastWarn  string
}

// Start returns at once; registration, the A record and the certificate are handled in the background until ctx ends.
func Start(ctx context.Context, cfg Config) *Name {
	n := newName(cfg)
	go n.run(ctx)
	return n
}

func newName(cfg Config) *Name {
	if cfg.Interval == 0 {
		cfg.Interval = 30 * time.Second
	}
	n := &Name{cfg: cfg, http: &http.Client{Timeout: 2 * time.Minute, CheckRedirect: func(*http.Request, []*http.Request) error {
		return http.ErrUseLastResponse
	}}}
	logger := zap.New(slogCore{log: cfg.Log.With("via", "certmagic")})
	n.cache = certmagic.NewCache(certmagic.CacheOptions{
		GetConfigForCert: func(certmagic.Certificate) (*certmagic.Config, error) { return n.magic, nil },
		Logger:           logger,
	})
	n.magic = certmagic.New(n.cache, certmagic.Config{
		Storage: &certmagic.FileStorage{Path: filepath.Join(cfg.Dir, "certmagic")},
		Logger:  logger,
	})
	ca := cfg.CA
	if ca == "" {
		ca = certmagic.LetsEncryptProductionCA
	}
	n.magic.Issuers = []certmagic.Issuer{certmagic.NewACMEIssuer(n.magic, certmagic.ACMEIssuer{
		CA:          ca,
		Agreed:      true,
		DNS01Solver: &certmagic.DNS01Solver{DNSManager: certmagic.DNSManager{DNSProvider: (*provider)(n)}},
		Logger:      logger,
	})}
	n.manage = n.magic.ManageAsync
	return n
}

// TLSConfig serves the name's certificate once it has one.
func (n *Name) TLSConfig() *tls.Config {
	c := n.magic.TLSConfig()
	c.NextProtos = append([]string{"h2", "http/1.1"}, c.NextProtos...)
	return c
}

// URL is the https origin once the name points at this host's current LAN IP and has a valid certificate, else "".
func (n *Name) URL() string {
	n.mu.Lock()
	fqdn, ready := n.creds.FQDN, n.published.IsValid() && n.published == n.current
	n.mu.Unlock()
	if !ready {
		return ""
	}
	for _, c := range n.cache.AllMatchingCertificates(fqdn) {
		if !c.Expired() {
			return "https://" + net.JoinHostPort(fqdn, n.cfg.Port)
		}
	}
	return ""
}

func (n *Name) run(ctx context.Context) {
	defer n.cache.Stop()
	t := time.NewTicker(n.cfg.Interval)
	defer t.Stop()
	announced := false
	for {
		n.tick(ctx)
		if u := n.URL(); u != "" && !announced {
			n.cfg.Log.Info("phones on your network can join over https at "+u, "url", u)
			announced = true
		}
		select {
		case <-ctx.Done():
			return
		case <-t.C:
		}
	}
}

func (n *Name) tick(ctx context.Context) {
	n.mu.Lock()
	registered := n.creds.Secret != ""
	n.mu.Unlock()
	if !registered {
		c, fresh, err := n.loadOrRegister(ctx)
		if err != nil {
			n.warn("https name: can't register with the name service; phones join over http", "service", n.cfg.Service, "err", err)
			return
		}
		n.mu.Lock()
		n.creds = c
		n.mu.Unlock()
		// A new name must have its A record before certmagic looks it up, or resolvers cache NXDOMAIN.
		if !fresh {
			n.startManaging(ctx)
		}
	}
	ip, ok := n.cfg.LANIP()
	n.mu.Lock()
	n.current = ip
	stale := ok && ip != n.published
	if stale {
		n.published = netip.Addr{}
	}
	fqdn := n.creds.FQDN
	n.mu.Unlock()
	if !stale {
		return
	}
	if err := n.do(ctx, http.MethodPut, "/v1/a", map[string]string{"ip": ip.String()}); errors.Is(err, errUnauthorized) {
		n.cfg.Log.Warn("https name: the name service no longer knows this name; registering a new one", "name", fqdn)
		_ = os.Remove(n.credsPath())
		n.mu.Lock()
		n.creds, n.managing = creds{}, false
		n.mu.Unlock()
		return
	} else if err != nil {
		n.warn("https name: can't point the name at this computer; phones join over http", "name", fqdn, "ip", ip, "err", err)
		return
	}
	n.cfg.Log.Info("https name points at this computer", "name", fqdn, "ip", ip)
	n.mu.Lock()
	n.published = ip
	n.mu.Unlock()
	n.startManaging(ctx)
}

func (n *Name) startManaging(ctx context.Context) {
	n.mu.Lock()
	start, fqdn := !n.managing, n.creds.FQDN
	n.managing = true
	n.mu.Unlock()
	if start {
		if err := n.manage(ctx, []string{fqdn}); err != nil {
			n.cfg.Log.Warn("https name: certificate", "name", fqdn, "err", err)
		}
	}
}

// warn skips a repeat of the previous warning, so a service that stays down logs once.
func (n *Name) warn(msg string, args ...any) {
	key := fmt.Sprint(append([]any{msg}, args...)...)
	if key == n.lastWarn {
		return
	}
	n.lastWarn = key
	n.cfg.Log.Warn(msg, args...)
}

func (n *Name) loadOrRegister(ctx context.Context) (c creds, fresh bool, err error) {
	if c, err := readCreds(n.cfg.Dir); !errors.Is(err, os.ErrNotExist) {
		return c, false, err
	}
	c, err = n.register(ctx)
	if err != nil {
		return creds{}, false, err
	}
	b, _ := json.Marshal(c)
	if err := os.MkdirAll(n.cfg.Dir, 0o700); err != nil {
		return creds{}, false, err
	}
	if err := os.WriteFile(n.credsPath(), b, 0o600); err != nil {
		return creds{}, false, err
	}
	n.cfg.Log.Info("https name registered", "name", c.FQDN)
	return c, true, nil
}

func (n *Name) register(ctx context.Context) (creds, error) {
	var c creds
	req, err := newRequest(ctx, http.MethodPost, n.endpoint("/v1/register"), nil)
	if err != nil {
		return c, err
	}
	resp, err := n.http.Do(req)
	if err != nil {
		return c, err
	}
	defer func() { _ = resp.Body.Close() }()
	if resp.StatusCode != http.StatusOK {
		return c, fmt.Errorf("register: %s", resp.Status)
	}
	if err := json.NewDecoder(resp.Body).Decode(&c); err != nil {
		return c, err
	}
	if c.Label == "" || c.FQDN == "" || c.Secret == "" {
		return creds{}, errors.New("register: incomplete reply")
	}
	return c, nil
}

func (n *Name) credsPath() string { return credsPath(n.cfg.Dir) }

func credsPath(dir string) string { return filepath.Join(dir, "httpsname.json") }

func readCreds(dir string) (creds, error) {
	var c creds
	b, err := os.ReadFile(credsPath(dir))
	if err != nil {
		return creds{}, err
	}
	if err := json.Unmarshal(b, &c); err != nil || c.Secret == "" || c.FQDN == "" {
		return creds{}, fmt.Errorf("%s is unreadable; delete it to register a new name", credsPath(dir))
	}
	return c, nil
}

// SavedFQDN is the name this install registered, read from dir without contacting the name service, or "".
func SavedFQDN(dir string) string {
	c, _ := readCreds(dir)
	return c.FQDN
}

var errUnauthorized = errors.New("unauthorized")

func (n *Name) endpoint(path string) string { return strings.TrimSuffix(n.cfg.Service, "/") + path }

// newRequest sends the body's SHA-256, which the service's CloudFront origin signing requires.
func newRequest(ctx context.Context, method, url string, body []byte) (*http.Request, error) {
	req, err := http.NewRequestWithContext(ctx, method, url, bytes.NewReader(body))
	if err != nil {
		return nil, err
	}
	sum := sha256.Sum256(body)
	req.Header.Set("X-Amz-Content-Sha256", hex.EncodeToString(sum[:]))
	return req, nil
}

func (n *Name) do(ctx context.Context, method, path string, body any) error {
	var b []byte
	if body != nil {
		b, _ = json.Marshal(body)
	}
	req, err := newRequest(ctx, method, n.endpoint(path), b)
	if err != nil {
		return err
	}
	n.mu.Lock()
	req.Header.Set("Kookbox-Name-Auth", n.creds.Label+":"+n.creds.Secret)
	n.mu.Unlock()
	req.Header.Set("Content-Type", "application/json")
	resp, err := n.http.Do(req)
	if err != nil {
		return err
	}
	defer func() { _ = resp.Body.Close() }()
	if resp.StatusCode == http.StatusUnauthorized {
		return fmt.Errorf("%s %s: %w", method, path, errUnauthorized)
	}
	if resp.StatusCode/100 != 2 {
		return fmt.Errorf("%s %s: %s", method, path, resp.Status)
	}
	return nil
}

// provider is the libdns side of DNS-01: the service only writes this install's _acme-challenge TXT.
type provider Name

func (p *provider) AppendRecords(ctx context.Context, _ string, recs []libdns.Record) ([]libdns.Record, error) {
	return recs, p.each(ctx, http.MethodPut, recs)
}

func (p *provider) DeleteRecords(ctx context.Context, _ string, recs []libdns.Record) ([]libdns.Record, error) {
	return recs, p.each(ctx, http.MethodDelete, recs)
}

func (p *provider) each(ctx context.Context, method string, recs []libdns.Record) error {
	for _, r := range recs {
		var err error
		if method == http.MethodDelete {
			// CloudFront can't sign a DELETE with a body.
			err = (*Name)(p).do(ctx, method, "/v1/acme?value="+url.QueryEscape(r.RR().Data), nil)
		} else {
			err = (*Name)(p).do(ctx, method, "/v1/acme", map[string]string{"value": r.RR().Data})
		}
		if err != nil {
			return err
		}
	}
	return nil
}

// slogCore sends certmagic's zap logs to slog.
type slogCore struct {
	log    *slog.Logger
	fields []zapcore.Field
}

func (c slogCore) Enabled(l zapcore.Level) bool { return l >= zapcore.InfoLevel }

func (c slogCore) With(fs []zapcore.Field) zapcore.Core {
	return slogCore{log: c.log, fields: append(append([]zapcore.Field(nil), c.fields...), fs...)}
}

func (c slogCore) Check(e zapcore.Entry, ce *zapcore.CheckedEntry) *zapcore.CheckedEntry {
	if c.Enabled(e.Level) {
		return ce.AddCore(e, c)
	}
	return ce
}

func (c slogCore) Write(e zapcore.Entry, fs []zapcore.Field) error {
	enc := zapcore.NewMapObjectEncoder()
	for _, f := range append(c.fields, fs...) {
		f.AddTo(enc)
	}
	args := make([]any, 0, 2*len(enc.Fields))
	for k, v := range enc.Fields {
		args = append(args, k, v)
	}
	level := slog.LevelDebug
	if e.Level >= zapcore.ErrorLevel {
		level = slog.LevelError
	} else if e.Level == zapcore.WarnLevel {
		level = slog.LevelWarn
	}
	c.log.Log(context.Background(), level, e.Message, args...)
	return nil
}

func (slogCore) Sync() error { return nil }
