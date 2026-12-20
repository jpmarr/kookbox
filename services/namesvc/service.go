package main

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base32"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"log"
	"net/http"
	"net/netip"
	"regexp"
	"strings"
	"time"
)

const (
	regsPerIPPerDay     = 10
	regsPerDay          = 50
	writesPerNamePerDay = 100
	expireAfter         = 90 * 24 * time.Hour
	challengeMaxAge     = time.Hour
	authHeader          = "Kookbox-Name-Auth"
)

var (
	errNotFound = errors.New("not found")
	labelRE     = regexp.MustCompile(`^[a-z2-7]{8}$`)
	challengeRE = regexp.MustCompile(`^[A-Za-z0-9_-]{43}$`)
)

type install struct {
	SecretHash string
	Created    time.Time
	LastSeen   time.Time
	IP         string
}

type store interface {
	create(ctx context.Context, label string, in install) (bool, error)
	get(ctx context.Context, label string) (install, error)
	touch(ctx context.Context, label, ip string, now time.Time) error
	count(ctx context.Context, key string, limit int, now time.Time) (bool, error)
	all(ctx context.Context) (map[string]install, error)
	remove(ctx context.Context, label string) error
}

type record struct{ name, typ, value string }

type dns interface {
	change(ctx context.Context, del bool, name, typ, value string) error
	list(ctx context.Context) ([]record, error)
}

type service struct {
	zone, abuse string
	store       store
	dns         dns
	now         func() time.Time
}

func (s *service) handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /{$}", s.about)
	mux.HandleFunc("POST /v1/register", s.register)
	mux.HandleFunc("PUT /v1/a", s.auth(s.setA))
	mux.HandleFunc("PUT /v1/acme", s.auth(s.acme(false)))
	mux.HandleFunc("DELETE /v1/acme", s.auth(s.acme(true)))
	return mux
}

func (s *service) about(w http.ResponseWriter, _ *http.Request) {
	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	fmt.Fprintf(w, `%s name service

Gives each kookbox install a name under %s that points at its server on the
home network, so phones can join it over https.

Privacy: the name service sees your public IP when you register and your
server's LAN IP, which it publishes in DNS. Certificates for these names appear in
public Certificate Transparency logs. Names unused for 90 days are removed.

Abuse: %s
`, s.zone, s.zone, s.abuse)
}

func (s *service) register(w http.ResponseWriter, r *http.Request) {
	if !s.allow(w, r, rateKey(r.RemoteAddr), regsPerIPPerDay) || !s.allow(w, r, "global", regsPerDay) {
		return
	}
	sec := randomSecret()
	now := s.now()
	for {
		label := randomLabel()
		created, err := s.store.create(r.Context(), label, install{SecretHash: hash(sec), Created: now, LastSeen: now})
		if err != nil {
			serverError(w, "register", err)
			return
		}
		if created {
			writeJSON(w, map[string]string{"label": label, "fqdn": label + "." + s.zone, "secret": sec})
			return
		}
	}
}

func (s *service) allow(w http.ResponseWriter, r *http.Request, key string, limit int) bool {
	ok, err := s.store.count(r.Context(), key, limit, s.now())
	if err != nil {
		serverError(w, "rate limit", err)
		return false
	}
	if !ok {
		http.Error(w, "too many requests", http.StatusTooManyRequests)
	}
	return ok
}

func (s *service) auth(next func(w http.ResponseWriter, r *http.Request, label string, in install)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		label, sec, ok := strings.Cut(r.Header.Get(authHeader), ":")
		if !ok || label == "" {
			http.Error(w, "unauthorized", http.StatusUnauthorized)
			return
		}
		in, err := s.store.get(r.Context(), label)
		if errors.Is(err, errNotFound) || err == nil && subtle.ConstantTimeCompare([]byte(in.SecretHash), []byte(hash(sec))) != 1 {
			http.Error(w, "unauthorized", http.StatusUnauthorized)
			return
		}
		if err != nil {
			serverError(w, "auth", err)
			return
		}
		if s.allow(w, r, "name#"+label, writesPerNamePerDay) {
			next(w, r, label, in)
		}
	}
}

func (s *service) setA(w http.ResponseWriter, r *http.Request, label string, in install) {
	var body struct{ IP string }
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	ip, err := netip.ParseAddr(body.IP)
	if err != nil || !ip.Is4() || !ip.IsPrivate() {
		http.Error(w, "only private IPv4 addresses (RFC 1918) are allowed", http.StatusBadRequest)
		return
	}
	if ip.String() == in.IP {
		s.touchAndReply(w, r, label, "")
		return
	}
	if err := s.dns.change(r.Context(), false, label+"."+s.zone, "A", ip.String()); err != nil {
		serverError(w, "set A", err)
		return
	}
	s.touchAndReply(w, r, label, ip.String())
}

func (s *service) touchAndReply(w http.ResponseWriter, r *http.Request, label, ip string) {
	if err := s.store.touch(r.Context(), label, ip, s.now()); err != nil {
		serverError(w, "touch", err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *service) acme(del bool) func(http.ResponseWriter, *http.Request, string, install) {
	return func(w http.ResponseWriter, r *http.Request, label string, _ install) {
		// CloudFront can't sign a DELETE with a body.
		value := r.URL.Query().Get("value")
		if !del {
			var body struct{ Value string }
			_ = json.NewDecoder(r.Body).Decode(&body)
			value = body.Value
		}
		if !challengeRE.MatchString(value) {
			http.Error(w, "bad value", http.StatusBadRequest)
			return
		}
		err := s.dns.change(r.Context(), del, "_acme-challenge."+label+"."+s.zone, "TXT", `"`+value+`"`)
		if del && errors.Is(err, errNotFound) {
			err = nil
		}
		if err != nil {
			serverError(w, "acme", err)
			return
		}
		s.touchAndReply(w, r, label, "")
	}
}

func (s *service) sweep(ctx context.Context) error {
	installs, err := s.store.all(ctx)
	if err != nil {
		return err
	}
	recs, err := s.dns.list(ctx)
	if err != nil {
		return err
	}
	now := s.now()
	stale := func(typ string, in install, known bool) bool {
		idle := now.Sub(in.LastSeen)
		return !known || idle > expireAfter || typ == "TXT" && idle > challengeMaxAge
	}
	deleted := 0
	for _, rec := range recs {
		label := s.installLabel(rec)
		if label == "" {
			continue
		}
		if in, known := installs[label]; !stale(rec.typ, in, known) {
			continue
		}
		in, err := s.store.get(ctx, label)
		if err != nil && !errors.Is(err, errNotFound) {
			return err
		}
		if !stale(rec.typ, in, err == nil) {
			continue
		}
		if err := s.dns.change(ctx, true, rec.name, rec.typ, rec.value); err != nil && !errors.Is(err, errNotFound) {
			return err
		}
		deleted++
	}
	removed := 0
	for label, in := range installs {
		if now.Sub(in.LastSeen) > expireAfter {
			if err := s.store.remove(ctx, label); err != nil {
				return err
			}
			removed++
		}
	}
	log.Printf("sweep deleted %d records and removed %d unused names", deleted, removed)
	return nil
}

func (s *service) installLabel(rec record) string {
	host, ok := strings.CutSuffix(rec.name, "."+s.zone)
	if !ok {
		return ""
	}
	if rec.typ == "TXT" {
		if host, ok = strings.CutPrefix(host, "_acme-challenge."); !ok {
			return ""
		}
	} else if ip, err := netip.ParseAddr(rec.value); rec.typ != "A" || err != nil || !ip.Is4() || !ip.IsPrivate() {
		return ""
	}
	if !labelRE.MatchString(host) {
		return ""
	}
	return host
}

func rateKey(remoteAddr string) string {
	ip, err := netip.ParseAddr(remoteAddr)
	if err != nil {
		ap, err := netip.ParseAddrPort(remoteAddr)
		if err != nil {
			return remoteAddr
		}
		ip = ap.Addr()
	}
	if ip.Is6() && !ip.Is4In6() {
		p, _ := ip.Prefix(56)
		return p.String()
	}
	return ip.Unmap().String()
}

func serverError(w http.ResponseWriter, what string, err error) {
	log.Printf("%s: %v", what, err)
	http.Error(w, what+" failed", http.StatusBadGateway)
}

func writeJSON(w http.ResponseWriter, v any) {
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(v)
}

func randomLabel() string {
	b := make([]byte, 5)
	_, _ = rand.Read(b)
	return strings.ToLower(base32.StdEncoding.WithPadding(base32.NoPadding).EncodeToString(b))
}

func randomSecret() string {
	b := make([]byte, 32)
	_, _ = rand.Read(b)
	return base64.RawURLEncoding.EncodeToString(b)
}

func hash(s string) string {
	sum := sha256.Sum256([]byte(s))
	return base64.RawStdEncoding.EncodeToString(sum[:])
}
