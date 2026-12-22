package httpsname

import (
	"bytes"
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/hex"
	"encoding/json"
	"io"
	"log/slog"
	"math/big"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/libdns/libdns"
)

type fakeService struct {
	mu        sync.Mutex
	registers int
	calls     []string
	failA     bool
}

func (f *fakeService) handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("POST /v1/register", func(w http.ResponseWriter, r *http.Request) {
		if !bodyHashed(r) {
			http.Error(w, "unsigned payload", http.StatusForbidden)
			return
		}
		f.mu.Lock()
		f.registers++
		f.mu.Unlock()
		_ = json.NewEncoder(w).Encode(creds{Label: "abc", FQDN: "abc.kookbox.direct", Secret: "s3cret"})
	})
	record := func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Kookbox-Name-Auth") != "abc:s3cret" {
			http.Error(w, "unauthorized", http.StatusUnauthorized)
			return
		}
		if !bodyHashed(r) {
			http.Error(w, "unsigned payload", http.StatusForbidden)
			return
		}
		b, _ := io.ReadAll(r.Body)
		f.mu.Lock()
		defer f.mu.Unlock()
		if r.URL.Path == "/v1/a" && f.failA {
			http.Error(w, "down", http.StatusBadGateway)
			return
		}
		f.calls = append(f.calls, r.Method+" "+r.URL.RequestURI()+" "+string(b))
	}
	mux.HandleFunc("PUT /v1/a", record)
	mux.HandleFunc("PUT /v1/acme", record)
	mux.HandleFunc("DELETE /v1/acme", record)
	return mux
}

func bodyHashed(r *http.Request) bool {
	b, _ := io.ReadAll(r.Body)
	r.Body = io.NopCloser(bytes.NewReader(b))
	sum := sha256.Sum256(b)
	return r.Header.Get("X-Amz-Content-Sha256") == hex.EncodeToString(sum[:])
}

func (f *fakeService) snapshot() (int, []string) {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.registers, append([]string(nil), f.calls...)
}

type lan struct {
	mu sync.Mutex
	ip netip.Addr
}

func (l *lan) set(s string) {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.ip = netip.MustParseAddr(s)
}

func (l *lan) get() (netip.Addr, bool) {
	l.mu.Lock()
	defer l.mu.Unlock()
	return l.ip, l.ip.IsValid()
}

func setup(t *testing.T, dir string) (*Name, *fakeService, *lan) {
	t.Helper()
	f := &fakeService{}
	srv := httptest.NewServer(f.handler())
	t.Cleanup(srv.Close)
	l := &lan{}
	l.set("192.168.1.20")
	n := newName(Config{
		Service: srv.URL + "/", Dir: dir, Port: "8443", LANIP: l.get,
		Log: slog.New(slog.DiscardHandler), CA: "https://127.0.0.1:1/directory",
	})
	t.Cleanup(n.cache.Stop)
	n.manage = func(_ context.Context, names []string) error {
		f.mu.Lock()
		defer f.mu.Unlock()
		f.calls = append(f.calls, "manage "+names[0])
		return nil
	}
	return n, f, l
}

func cacheCert(t *testing.T, n *Name, name string, notAfter time.Time) {
	t.Helper()
	key, _ := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	tmpl := &x509.Certificate{SerialNumber: big.NewInt(1), Subject: pkix.Name{CommonName: name}, DNSNames: []string{name},
		NotBefore: time.Now().Add(-90 * 24 * time.Hour), NotAfter: notAfter}
	der, err := x509.CreateCertificate(rand.Reader, tmpl, tmpl, &key.PublicKey, key)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := n.magic.CacheUnmanagedTLSCertificate(context.Background(), tls.Certificate{Certificate: [][]byte{der}, PrivateKey: key}, nil); err != nil {
		t.Fatal(err)
	}
}

func TestRegistersOnceAndKeepsSecretPrivate(t *testing.T) {
	dir := t.TempDir()
	ctx, cancel := context.WithCancel(t.Context())
	defer cancel()
	n, f, _ := setup(t, dir)
	n.tick(ctx)
	if regs, calls := f.snapshot(); regs != 1 || len(calls) != 2 || calls[0] != `PUT /v1/a {"ip":"192.168.1.20"}` || calls[1] != "manage abc.kookbox.direct" {
		t.Fatalf("registers=%d calls=%q", regs, calls)
	}
	info, err := os.Stat(filepath.Join(dir, "httpsname.json"))
	if err != nil || runtime.GOOS != "windows" && info.Mode().Perm() != 0o600 {
		t.Fatalf("creds file: %v %v", info, err)
	}

	again, f2, _ := setup(t, dir)
	again.tick(ctx)
	if regs, calls := f2.snapshot(); regs != 0 || len(calls) != 2 {
		t.Fatalf("restart: registers=%d calls=%q", regs, calls)
	}
}

func TestURLNeedsCurrentARecordAndValidCert(t *testing.T) {
	ctx, cancel := context.WithCancel(t.Context())
	defer cancel()
	n, f, l := setup(t, t.TempDir())
	cacheCert(t, n, "abc.kookbox.direct", time.Now().Add(-time.Hour))
	if u := n.URL(); u != "" {
		t.Fatalf("before A record: %q", u)
	}
	n.tick(ctx)
	if u := n.URL(); u != "" {
		t.Fatalf("expired cert: %q", u)
	}
	cacheCert(t, n, "abc.kookbox.direct", time.Now().Add(30*24*time.Hour))
	if u := n.URL(); u != "https://abc.kookbox.direct:8443" {
		t.Fatalf("ready: %q", u)
	}

	f.mu.Lock()
	f.failA = true
	f.mu.Unlock()
	l.set("192.168.1.99")
	n.tick(ctx)
	if u := n.URL(); u != "" {
		t.Fatalf("A record not moved yet: %q", u)
	}
	f.mu.Lock()
	f.failA = false
	f.mu.Unlock()
	n.tick(ctx)
	if _, calls := f.snapshot(); calls[len(calls)-1] != `PUT /v1/a {"ip":"192.168.1.99"}` {
		t.Fatalf("calls %q", calls)
	}
	if u := n.URL(); u == "" {
		t.Fatal("not ready after the A record moved")
	}
	n.tick(ctx)
	if _, calls := f.snapshot(); len(calls) != 3 {
		t.Fatalf("unchanged IP re-published or managed twice: %q", calls)
	}
}

func TestReregistersWhenTheNameExpired(t *testing.T) {
	dir := t.TempDir()
	stale, _ := json.Marshal(creds{Label: "old", FQDN: "old.kookbox.direct", Secret: "gone"})
	if err := os.WriteFile(filepath.Join(dir, "httpsname.json"), stale, 0o600); err != nil {
		t.Fatal(err)
	}
	n, f, _ := setup(t, dir)
	n.tick(t.Context())
	n.tick(t.Context())
	if regs, calls := f.snapshot(); regs != 1 || calls[len(calls)-1] != "manage abc.kookbox.direct" {
		t.Fatalf("registers=%d calls=%q", regs, calls)
	}
	if b, _ := os.ReadFile(filepath.Join(dir, "httpsname.json")); !strings.Contains(string(b), "abc.kookbox.direct") {
		t.Fatalf("creds not replaced: %s", b)
	}
}

func TestRegisterFailureLeavesHTTP(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		http.Error(w, "busy", http.StatusTooManyRequests)
	}))
	defer srv.Close()
	n := newName(Config{Service: srv.URL, Dir: t.TempDir(), Port: "8443", LANIP: (&lan{}).get, Log: slog.New(slog.DiscardHandler)})
	defer n.cache.Stop()
	n.tick(t.Context())
	if n.URL() != "" || n.creds.Secret != "" {
		t.Fatal("ready without registering")
	}
}

func TestProviderWritesChallengeTXT(t *testing.T) {
	n, f, _ := setup(t, t.TempDir())
	n.creds = creds{Label: "abc", FQDN: "abc.kookbox.direct", Secret: "s3cret"}
	recs := []libdns.Record{libdns.TXT{Name: "_acme-challenge.abc", Text: "tok"}}
	p := (*provider)(n)
	if _, err := p.AppendRecords(t.Context(), "kookbox.direct.", recs); err != nil {
		t.Fatal(err)
	}
	if _, err := p.DeleteRecords(t.Context(), "kookbox.direct.", recs); err != nil {
		t.Fatal(err)
	}
	if _, calls := f.snapshot(); len(calls) != 2 || calls[0] != `PUT /v1/acme {"value":"tok"}` || calls[1] != `DELETE /v1/acme?value=tok ` {
		t.Fatalf("calls %q", calls)
	}
}

func TestSavedFQDN(t *testing.T) {
	dir := t.TempDir()
	for _, c := range []struct{ file, want string }{
		{"", ""},
		{`{"fqdn":"abc.kookbox.direct","secret":"s"}`, "abc.kookbox.direct"},
		{`{"fqdn":"abc.kookbox.direct"}`, ""},
		{`not json`, ""},
	} {
		if c.file != "" {
			if err := os.WriteFile(filepath.Join(dir, "httpsname.json"), []byte(c.file), 0o600); err != nil {
				t.Fatal(err)
			}
		}
		if got := SavedFQDN(dir); got != c.want {
			t.Errorf("%q: SavedFQDN %q, want %q", c.file, got, c.want)
		}
	}
}
