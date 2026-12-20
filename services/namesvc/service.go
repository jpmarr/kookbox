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
	"strings"
	"time"
)

const (
	regsPerIPPerDay = 10
	expireAfter     = 90 * 24 * time.Hour
)

var errNotFound = errors.New("not found")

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
	countRegistration(ctx context.Context, key string, limit int, now time.Time) (bool, error)
	unusedSince(ctx context.Context, cutoff time.Time) (map[string]install, error)
	remove(ctx context.Context, label string) error
}

type dns interface {
	change(ctx context.Context, del bool, name, typ, value string) error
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
server's LAN IP, which it publishes in DNS. Names unused for 90 days are removed.

Abuse: %s
`, s.zone, s.zone, s.abuse)
}

func (s *service) register(w http.ResponseWriter, r *http.Request) {
	ok, err := s.store.countRegistration(r.Context(), rateKey(r.RemoteAddr), regsPerIPPerDay, s.now())
	if err != nil {
		serverError(w, "rate limit", err)
		return
	}
	if !ok {
		http.Error(w, "too many registrations", http.StatusTooManyRequests)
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

func (s *service) auth(next func(w http.ResponseWriter, r *http.Request, label string)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		label, sec, ok := strings.Cut(strings.TrimPrefix(r.Header.Get("Authorization"), "Bearer "), ":")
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
		next(w, r, label)
	}
}

func (s *service) setA(w http.ResponseWriter, r *http.Request, label string) {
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
	if err := s.dns.change(r.Context(), false, label+"."+s.zone, "A", ip.String()); err != nil {
		serverError(w, "set A", err)
		return
	}
	if err := s.store.touch(r.Context(), label, ip.String(), s.now()); err != nil {
		serverError(w, "touch", err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *service) acme(del bool) func(http.ResponseWriter, *http.Request, string) {
	return func(w http.ResponseWriter, r *http.Request, label string) {
		var body struct{ Value string }
		if err := json.NewDecoder(r.Body).Decode(&body); err != nil || body.Value == "" || len(body.Value) > 255 || strings.Contains(body.Value, `"`) {
			http.Error(w, "bad value", http.StatusBadRequest)
			return
		}
		err := s.dns.change(r.Context(), del, "_acme-challenge."+label+"."+s.zone, "TXT", `"`+body.Value+`"`)
		if del && errors.Is(err, errNotFound) {
			err = nil
		}
		if err != nil {
			serverError(w, "acme", err)
			return
		}
		if err := s.store.touch(r.Context(), label, "", s.now()); err != nil {
			serverError(w, "touch", err)
			return
		}
		w.WriteHeader(http.StatusNoContent)
	}
}

func (s *service) sweep(ctx context.Context) error {
	old, err := s.store.unusedSince(ctx, s.now().Add(-expireAfter))
	if err != nil {
		return err
	}
	for label, in := range old {
		if in.IP != "" {
			if err := s.dns.change(ctx, true, label+"."+s.zone, "A", in.IP); err != nil && !errors.Is(err, errNotFound) {
				return err
			}
		}
		if err := s.store.remove(ctx, label); err != nil {
			return err
		}
	}
	log.Printf("sweep removed %d unused names", len(old))
	return nil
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
		p, _ := ip.Prefix(64)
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
