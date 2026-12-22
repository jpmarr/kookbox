package subsonic

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
)

const testKey = "nds_secretsecretsecret123"

type fakeServer struct {
	t        *testing.T
	ext      []string
	handlers map[string]func(w http.ResponseWriter, q url.Values)

	mu   sync.Mutex
	reqs []*http.Request
	qs   []url.Values
}

func newFake(t *testing.T, ext ...string) (*fakeServer, *httptest.Server) {
	f := &fakeServer{t: t, ext: ext, handlers: map[string]func(http.ResponseWriter, url.Values){}}
	srv := httptest.NewServer(f)
	t.Cleanup(srv.Close)
	return f, srv
}

func (f *fakeServer) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	if err := r.ParseForm(); err != nil {
		f.t.Errorf("parse form: %v", err)
	}
	name := strings.TrimPrefix(r.URL.Path, "/rest/")
	f.mu.Lock()
	f.reqs = append(f.reqs, r)
	f.qs = append(f.qs, r.Form)
	f.mu.Unlock()
	if name == "getOpenSubsonicExtensions" {
		var exts []extension
		for _, e := range f.ext {
			exts = append(exts, extension{Name: e, Versions: []int{1}})
		}
		ok(w, map[string]any{"openSubsonic": true, "openSubsonicExtensions": exts})
		return
	}
	if r.Form.Get("apiKey") != testKey {
		fail(w, 44, "invalid key")
		return
	}
	if h, found := f.handlers[name]; found {
		h(w, r.Form)
		return
	}
	if name == "ping" {
		ok(w, nil)
		return
	}
	fail(w, 0, "unknown endpoint "+name)
}

func (f *fakeServer) requests(name string) []url.Values {
	f.mu.Lock()
	defer f.mu.Unlock()
	var out []url.Values
	for i, r := range f.reqs {
		if strings.HasSuffix(r.URL.Path, "/"+name) {
			out = append(out, f.qs[i])
		}
	}
	return out
}

func envelope(body map[string]any) []byte {
	if body == nil {
		body = map[string]any{}
	}
	if _, set := body["status"]; !set {
		body["status"] = "ok"
	}
	body["version"] = "1.16.1"
	b, _ := json.Marshal(map[string]any{"subsonic-response": body})
	return b
}

func ok(w http.ResponseWriter, body map[string]any) {
	w.Header().Set("Content-Type", "application/json")
	_, _ = w.Write(envelope(body))
}

func fail(w http.ResponseWriter, code int, msg string) {
	w.Header().Set("Content-Type", "application/json")
	_, _ = w.Write(envelope(map[string]any{"status": "failed", "error": map[string]any{"code": code, "message": msg}}))
}

type logBuf struct {
	mu  sync.Mutex
	buf bytes.Buffer
}

func (l *logBuf) Write(p []byte) (int, error) {
	l.mu.Lock()
	defer l.mu.Unlock()
	return l.buf.Write(p)
}

func (l *logBuf) String() string {
	l.mu.Lock()
	defer l.mu.Unlock()
	return l.buf.String()
}

func newSource(t *testing.T, srv *httptest.Server, mod ...func(*Config)) (*Source, *logBuf) {
	t.Helper()
	u, err := url.Parse(srv.URL)
	if err != nil {
		t.Fatal(err)
	}
	logs := &logBuf{}
	cfg := Config{Name: "home", BaseURL: u, APIKey: testKey, Logger: slog.New(slog.NewTextHandler(logs, &slog.HandlerOptions{Level: slog.LevelDebug}))}
	for _, m := range mod {
		m(&cfg)
	}
	return New(cfg), logs
}

func TestAuthSendsKeyNeverUser(t *testing.T) {
	for _, form := range []bool{true, false} {
		t.Run(fmt.Sprintf("formPost=%v", form), func(t *testing.T) {
			exts := []string{extAPIKey}
			if form {
				exts = append(exts, extFormPost)
			}
			f, srv := newFake(t, exts...)
			src, _ := newSource(t, srv)
			if err := src.Probe(t.Context()); err != nil {
				t.Fatal(err)
			}
			f.mu.Lock()
			defer f.mu.Unlock()
			for i, r := range f.reqs {
				q := f.qs[i]
				if q.Has("u") || q.Has("p") || q.Has("t") || q.Has("s") {
					t.Errorf("%s sent password credentials: %v", r.URL.Path, q)
				}
				discovery := strings.HasSuffix(r.URL.Path, "getOpenSubsonicExtensions")
				if discovery && q.Has("apiKey") {
					t.Error("discovery sent the API key")
				}
				if !discovery {
					if q.Get("apiKey") != testKey {
						t.Errorf("%s: missing apiKey", r.URL.Path)
					}
					if form && (r.Method != http.MethodPost || strings.Contains(r.URL.RawQuery, testKey)) {
						t.Errorf("formPost server: %s %s?%s", r.Method, r.URL.Path, r.URL.RawQuery)
					}
					if !form && r.Method != http.MethodGet {
						t.Errorf("no formPost: want GET, got %s", r.Method)
					}
				}
			}
		})
	}
}

func TestMissingAPIKeyExtensionIsAuthFailure(t *testing.T) {
	f, srv := newFake(t, extFormPost)
	src, logs := newSource(t, srv)
	if err := src.Probe(t.Context()); !errors.Is(err, ErrAuth) || !errors.Is(err, source.ErrUnavailable) {
		t.Fatalf("got %v, want ErrAuth", err)
	}
	if _, err := src.Search(t.Context(), source.Query{Text: "x"}, source.Page{}); !errors.Is(err, ErrAuth) {
		t.Fatalf("search after auth failure: %v", err)
	}
	if n := len(f.requests("search3")) + len(f.requests("ping")); n != 0 {
		t.Fatalf("contacted the server %d times after an auth failure", n)
	}
	if !strings.Contains(logs.String(), "API-key auth") {
		t.Errorf("auth failure not logged: %s", logs)
	}
}

func TestErrorCodes(t *testing.T) {
	for _, tc := range []struct {
		code int
		want error
	}{{40, ErrAuth}, {42, ErrAuth}, {43, ErrAuth}, {44, ErrAuth}, {70, source.ErrNotFound}, {0, nil}} {
		t.Run(fmt.Sprint(tc.code), func(t *testing.T) {
			f, srv := newFake(t, extAPIKey, extFormPost)
			f.handlers["getSong"] = func(w http.ResponseWriter, _ url.Values) { fail(w, tc.code, "boom") }
			src, _ := newSource(t, srv)
			_, err := src.Resolve(t.Context(), source.TrackRef{Source: src.ID(), ID: "s1"})
			var apiErr *APIError
			if !errors.As(err, &apiErr) || apiErr.Code != tc.code {
				t.Fatalf("got %v, want API error %d", err, tc.code)
			}
			if tc.want != nil && !errors.Is(err, tc.want) {
				t.Fatalf("got %v, want %v", err, tc.want)
			}
			_, err = src.Resolve(t.Context(), source.TrackRef{Source: src.ID(), ID: "s1"})
			if calls := len(f.requests("getSong")); errors.Is(tc.want, ErrAuth) && calls != 1 {
				t.Fatalf("retried after auth error %d: %d calls (%v)", tc.code, calls, err)
			}
		})
	}
}

func TestUnreachableBacksOffAndRecovers(t *testing.T) {
	f, _ := newFake(t, extAPIKey, extFormPost)
	var down sync.Mutex
	isDown := true
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		down.Lock()
		d := isDown
		down.Unlock()
		if d {
			http.Error(w, "maintenance", http.StatusServiceUnavailable)
			return
		}
		f.ServeHTTP(w, r)
	}))
	defer srv.Close()
	src, logs := newSource(t, srv)
	now := time.Unix(1000, 0)
	src.now = func() time.Time { return now }
	for range 3 {
		if err := src.Probe(t.Context()); !errors.Is(err, source.ErrUnavailable) || errors.Is(err, ErrAuth) {
			t.Fatalf("down server: %v", err)
		}
	}
	if n := strings.Count(logs.String(), "unreachable"); n != 1 {
		t.Errorf("logged %d times, want once while backing off:\n%s", n, logs)
	}
	down.Lock()
	isDown = false
	down.Unlock()
	if err := src.Probe(t.Context()); err == nil {
		t.Fatal("probed again before the backoff elapsed")
	}
	now = now.Add(maxBackoff)
	if err := src.Probe(t.Context()); err != nil {
		t.Fatalf("after backoff: %v", err)
	}
}

func TestErrorsNeverContainKey(t *testing.T) {
	_, srv := newFake(t, extAPIKey)
	src, logs := newSource(t, srv)
	if err := src.Probe(t.Context()); err != nil {
		t.Fatal(err)
	}
	srv.Close()
	_, err := src.Search(t.Context(), source.Query{Text: "x"}, source.Page{})
	if err == nil {
		t.Fatal("closed server: want error")
	}
	if strings.Contains(err.Error(), testKey) {
		t.Fatalf("error leaks the key: %v", err)
	}
	for _, v := range []any{src.c, src.cfg, src} {
		for _, verb := range []string{"%v", "%+v", "%#v"} {
			if strings.Contains(fmt.Sprintf(verb, v), testKey) {
				t.Fatalf("%s of %T shows the key", verb, v)
			}
		}
	}
	slog.New(slog.NewTextHandler(logs, nil)).Info("x", "server", src.c)
	if strings.Contains(logs.String(), testKey) {
		t.Fatalf("logs leak the key: %s", logs)
	}
}

func TestRedirectsAreRefused(t *testing.T) {
	var hits int
	other := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		hits++
		ok(w, nil)
	}))
	defer other.Close()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, other.URL+r.URL.Path, http.StatusFound)
	}))
	defer srv.Close()
	src, _ := newSource(t, srv)
	if err := src.Probe(t.Context()); !errors.Is(err, source.ErrUnavailable) {
		t.Fatalf("redirect: %v", err)
	}
	if hits != 0 {
		t.Fatal("followed a redirect")
	}
}

func songs(n int) []map[string]any {
	out := make([]map[string]any, n)
	for i := range out {
		out[i] = map[string]any{"id": fmt.Sprintf("s%d", i), "title": fmt.Sprintf("Song %d", i), "artist": "A", "album": "B",
			"discNumber": 1, "track": i + 1, "duration": 200, "coverArt": "al-1", "isrc": []string{"GBAAA0000001"}}
	}
	return out
}

func TestSearchPaging(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["search3"] = func(w http.ResponseWriter, q url.Values) {
		n := 0
		_, _ = fmt.Sscan(q.Get("songCount"), &n)
		ok(w, map[string]any{"searchResult3": map[string]any{"song": songs(min(n, 3))}})
	}
	src, _ := newSource(t, srv)
	res, err := src.Search(t.Context(), source.Query{Text: "song"}, source.Page{Offset: 4, Limit: 2})
	if err != nil {
		t.Fatal(err)
	}
	if len(res.Tracks) != 2 || !res.More {
		t.Fatalf("got %d tracks more=%v", len(res.Tracks), res.More)
	}
	q := f.requests("search3")[0]
	if q.Get("songCount") != "3" || q.Get("songOffset") != "4" || q.Get("artistCount") != "0" || q.Get("query") != "song" {
		t.Errorf("search3 params: %v", q)
	}
	tr := res.Tracks[0]
	if tr.Ref != (source.TrackRef{Source: "subsonic:home", ID: "s0"}) || tr.Duration != 200*time.Second || tr.ISRC != "GBAAA0000001" ||
		tr.Art == nil || tr.Art.ID != "al-1" || tr.TrackNo != 1 {
		t.Errorf("track: %+v", tr)
	}
}

func TestBrowse(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["getArtists"] = func(w http.ResponseWriter, _ url.Values) {
		ok(w, map[string]any{"artists": map[string]any{"index": []any{
			map[string]any{"name": "A", "artist": []any{map[string]any{"id": "ar1", "name": "Abba"}, map[string]any{"id": "ar2", "name": "Air"}}},
			map[string]any{"name": "B", "artist": []any{map[string]any{"id": "ar3", "name": "Blur"}}},
		}}})
	}
	f.handlers["getArtist"] = func(w http.ResponseWriter, q url.Values) {
		if q.Get("id") != "ar1" {
			fail(w, 70, "not found")
			return
		}
		ok(w, map[string]any{"artist": map[string]any{"id": "ar1", "name": "Abba", "album": []any{map[string]any{"id": "al1", "name": "Arrival", "year": 1976}}}})
	}
	f.handlers["getAlbum"] = func(w http.ResponseWriter, _ url.Values) {
		ok(w, map[string]any{"album": map[string]any{"id": "al1", "name": "Arrival", "song": songs(3)}})
	}
	src, _ := newSource(t, srv)
	id := src.ID()
	root, err := src.Browse(t.Context(), source.NodeRef{Source: id}, source.Page{Offset: 1, Limit: 1})
	if err != nil || len(root.Nodes) != 1 || root.Nodes[0].Title != "Air" || !root.More {
		t.Fatalf("root page: %+v %v", root, err)
	}
	last, _ := src.Browse(t.Context(), source.NodeRef{Source: id}, source.Page{Offset: 2, Limit: 5})
	if len(last.Nodes) != 1 || last.More {
		t.Fatalf("last root page: %+v", last)
	}
	if n := len(f.requests("getArtists")); n != 1 {
		t.Errorf("root fetched %d times, want cached", n)
	}
	albums, err := src.Browse(t.Context(), source.NodeRef{Source: id, Kind: source.NodeArtist, ID: "ar1"}, source.Page{})
	if err != nil || len(albums.Nodes) != 1 || albums.Nodes[0].Year != 1976 || albums.Nodes[0].Ref.Kind != source.NodeAlbum {
		t.Fatalf("artist: %+v %v", albums, err)
	}
	if _, err := src.Browse(t.Context(), source.NodeRef{Source: id, Kind: source.NodeArtist, ID: "nope"}, source.Page{}); !errors.Is(err, source.ErrNotFound) {
		t.Fatalf("unknown artist: %v", err)
	}
	tracks, err := src.Browse(t.Context(), source.NodeRef{Source: id, Kind: source.NodeAlbum, ID: "al1"}, source.Page{Limit: 2})
	if err != nil || len(tracks.Tracks) != 2 || !tracks.More {
		t.Fatalf("album: %+v %v", tracks, err)
	}
	if _, err := src.Browse(t.Context(), source.NodeRef{Source: "local"}, source.Page{}); !errors.Is(err, source.ErrNotFound) {
		t.Fatalf("other source: %v", err)
	}
}

func TestArt(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	png := []byte("\x89PNG\r\n\x1a\nimage")
	f.handlers["getCoverArt"] = func(w http.ResponseWriter, q url.Values) {
		if q.Get("id") != "al-1" {
			fail(w, 70, "no art")
			return
		}
		w.Header().Set("Content-Type", "image/png")
		_, _ = w.Write(png)
	}
	src, _ := newSource(t, srv)
	rc, typ, err := src.Art(t.Context(), source.ArtRef{Source: src.ID(), ID: "al-1"})
	if err != nil {
		t.Fatal(err)
	}
	b, _ := io.ReadAll(rc)
	rc.Close()
	if typ != "image/png" || !bytes.Equal(b, png) {
		t.Fatalf("art: %q %q", typ, b)
	}
	if q := f.requests("getCoverArt")[0]; q.Get("size") != "600" {
		t.Errorf("size: %v", q)
	}
	if _, _, err := src.Art(t.Context(), source.ArtRef{Source: src.ID(), ID: "zz"}); !errors.Is(err, source.ErrNotFound) {
		t.Fatalf("missing art: %v", err)
	}
}

func fakeFFmpeg(t *testing.T) (bin, argsFile string) {
	t.Helper()
	if runtime.GOOS == "windows" {
		t.Skip("fake ffmpeg is a shell script")
	}
	dir := t.TempDir()
	argsFile = filepath.Join(dir, "args")
	bin = filepath.Join(dir, "ffmpeg")
	script := "#!/bin/sh\necho \"$@\" > " + argsFile + "\nenv > " + argsFile + ".env\ncat > /dev/null\nprintf pcm\n"
	if err := os.WriteFile(bin, []byte(script), 0o755); err != nil {
		t.Fatal(err)
	}
	return bin, argsFile
}

func TestOpenStreamsIntoDecoder(t *testing.T) {
	if _, err := exec.LookPath("sh"); err != nil {
		t.Skip("no sh")
	}
	f, srv := newFake(t, extAPIKey, extFormPost, "transcodeOffset")
	f.handlers["stream"] = func(w http.ResponseWriter, _ url.Values) {
		w.Header().Set("Content-Type", "audio/mpeg")
		_, _ = w.Write([]byte("mp3 bytes"))
	}
	bin, argsFile := fakeFFmpeg(t)
	src, _ := newSource(t, srv, func(c *Config) { c.FFmpeg, c.Format, c.MaxBitRate = bin, "mp3", 320 })
	r, err := src.Open(t.Context(), source.TrackRef{Source: src.ID(), ID: "s1"}, 2500*time.Millisecond)
	if err != nil {
		t.Fatal(err)
	}
	out, err := io.ReadAll(r)
	r.Close()
	if err != nil || string(out) != "pcm" {
		t.Fatalf("decoded %q, %v", out, err)
	}
	q := f.requests("stream")[0]
	if q.Get("id") != "s1" || q.Get("format") != "mp3" || q.Get("maxBitRate") != "320" || q.Has("timeOffset") {
		t.Errorf("stream params: %v", q)
	}
	args, _ := os.ReadFile(argsFile)
	if !strings.Contains(string(args), "-i pipe:0 -ss 2.500") {
		t.Errorf("ffmpeg args: %s", args)
	}
	if strings.Contains(string(args), testKey) {
		t.Error("ffmpeg saw the key")
	}
}

func TestOpenErrorEnvelope(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["stream"] = func(w http.ResponseWriter, _ url.Values) { fail(w, 70, "gone") }
	bin, _ := fakeFFmpeg(t)
	src, _ := newSource(t, srv, func(c *Config) { c.FFmpeg = bin })
	if _, err := src.Open(t.Context(), source.TrackRef{Source: src.ID(), ID: "s1"}, 0); !errors.Is(err, source.ErrNotFound) {
		t.Fatalf("got %v, want not found", err)
	}
	if _, err := New(Config{Name: "x", BaseURL: mustURL(srv.URL)}).Open(t.Context(), source.TrackRef{Source: "subsonic:x", ID: "1"}, 0); !errors.Is(err, source.ErrUnavailable) {
		t.Fatalf("no ffmpeg: %v", err)
	}
}

func TestOpenStalledStreamFails(t *testing.T) {
	ffmpeg, err := exec.LookPath("ffmpeg")
	if err != nil {
		t.Skip("ffmpeg not installed")
	}
	f, srv := newFake(t, extAPIKey, extFormPost)
	release := make(chan struct{})
	t.Cleanup(func() { close(release) })
	f.handlers["stream"] = func(w http.ResponseWriter, _ url.Values) {
		w.Header().Set("Content-Type", "audio/flac")
		_, _ = w.Write([]byte("fLaC"))
		w.(http.Flusher).Flush()
		<-release
	}
	src, _ := newSource(t, srv, func(c *Config) { c.FFmpeg, c.IdleTimeout = ffmpeg, 200*time.Millisecond })
	r, err := src.Open(t.Context(), source.TrackRef{Source: src.ID(), ID: "s1"}, 0)
	if err != nil {
		t.Fatal(err)
	}
	defer r.Close()
	done := make(chan error, 1)
	go func() {
		_, err := io.Copy(io.Discard, r)
		done <- err
	}()
	select {
	case err := <-done:
		if !errors.Is(err, errStalled) {
			t.Fatalf("got %v, want stalled", err)
		}
	case <-time.After(10 * time.Second):
		t.Fatal("stalled stream never failed")
	}
}

func mustURL(s string) *url.URL {
	u, err := url.Parse(s)
	if err != nil {
		panic(err)
	}
	return u
}

func TestEnvelopeMessagesAreRedacted(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["getSong"] = func(w http.ResponseWriter, _ url.Values) { fail(w, 0, "bad request apiKey="+testKey) }
	src, _ := newSource(t, srv)
	_, err := src.Resolve(t.Context(), source.TrackRef{Source: src.ID(), ID: "s1"})
	if err == nil || strings.Contains(err.Error(), testKey) {
		t.Fatalf("got %v", err)
	}
}

func TestXMLErrorEnvelope(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["getCoverArt"] = func(w http.ResponseWriter, _ url.Values) {
		w.Header().Set("Content-Type", "text/xml; charset=utf-8")
		_, _ = io.WriteString(w, `<subsonic-response status="failed" version="1.16.1"><error code="70" message="art not found"/></subsonic-response>`)
	}
	f.handlers["stream"] = func(w http.ResponseWriter, _ url.Values) {
		w.Header().Set("Content-Type", "application/xml")
		_, _ = io.WriteString(w, `<subsonic-response status="failed"><error code="44" message="key revoked"/></subsonic-response>`)
	}
	bin, _ := fakeFFmpeg(t)
	src, _ := newSource(t, srv, func(c *Config) { c.FFmpeg = bin })
	if _, _, err := src.Art(t.Context(), source.ArtRef{Source: src.ID(), ID: "a"}); !errors.Is(err, source.ErrNotFound) {
		t.Fatalf("xml 70: %v", err)
	}
	if _, err := src.Open(t.Context(), source.TrackRef{Source: src.ID(), ID: "s"}, 0); !errors.Is(err, ErrAuth) {
		t.Fatalf("xml 44: %v", err)
	}
}

func TestStalledErrorEnvelopeIsBounded(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	release := make(chan struct{})
	t.Cleanup(func() { close(release) })
	f.handlers["stream"] = func(w http.ResponseWriter, _ url.Values) {
		w.Header().Set("Content-Type", "application/json")
		_, _ = io.WriteString(w, `{"subsonic-response":`)
		w.(http.Flusher).Flush()
		<-release
	}
	bin, _ := fakeFFmpeg(t)
	src, _ := newSource(t, srv, func(c *Config) { c.FFmpeg, c.IdleTimeout = bin, 200*time.Millisecond })
	done := make(chan error, 1)
	go func() {
		_, err := src.Open(t.Context(), source.TrackRef{Source: src.ID(), ID: "s"}, 0)
		done <- err
	}()
	select {
	case err := <-done:
		if err == nil {
			t.Fatal("stalled envelope: want error")
		}
	case <-time.After(10 * time.Second):
		t.Fatal("Open hung on a stalled error document")
	}
}

func TestOutageAfterReadyBacksOff(t *testing.T) {
	f, _ := newFake(t, extAPIKey, extFormPost)
	var mu sync.Mutex
	down := false
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		d := down
		mu.Unlock()
		if d {
			http.Error(w, "down", http.StatusBadGateway)
			return
		}
		f.ServeHTTP(w, r)
	}))
	defer srv.Close()
	src, _ := newSource(t, srv)
	now := time.Unix(1000, 0)
	src.now = func() time.Time { return now }
	if err := src.Probe(t.Context()); err != nil {
		t.Fatal(err)
	}
	mu.Lock()
	down = true
	mu.Unlock()
	if _, err := src.Resolve(t.Context(), source.TrackRef{Source: src.ID(), ID: "s"}); !errors.Is(err, source.ErrUnavailable) {
		t.Fatalf("outage: %v", err)
	}
	before := len(f.requests("getSong")) + len(f.requests("ping"))
	if _, err := src.Resolve(t.Context(), source.TrackRef{Source: src.ID(), ID: "s"}); !errors.Is(err, source.ErrUnavailable) {
		t.Fatalf("during backoff: %v", err)
	}
	if err := src.Probe(t.Context()); err == nil {
		t.Fatal("Probe reported ready during an outage")
	}
	if after := len(f.requests("getSong")) + len(f.requests("ping")); after != before {
		t.Fatal("contacted the server during backoff")
	}
	mu.Lock()
	down = false
	mu.Unlock()
	now = now.Add(maxBackoff)
	if err := src.Probe(t.Context()); err != nil {
		t.Fatalf("recovered: %v", err)
	}
}

func TestCancelledCallerDoesNotBackOff(t *testing.T) {
	_, srv := newFake(t, extAPIKey, extFormPost)
	src, _ := newSource(t, srv)
	ctx, cancel := context.WithCancel(t.Context())
	cancel()
	if err := src.Probe(ctx); err == nil {
		t.Fatal("cancelled probe: want error")
	}
	if err := src.Probe(t.Context()); err != nil {
		t.Fatalf("a cancelled caller put the source into backoff: %v", err)
	}
}

func TestArtExposesOversize(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["getCoverArt"] = func(w http.ResponseWriter, _ url.Values) {
		w.Header().Set("Content-Type", "image/png")
		_, _ = w.Write(make([]byte, maxArt+100))
	}
	src, _ := newSource(t, srv)
	rc, _, err := src.Art(t.Context(), source.ArtRef{Source: src.ID(), ID: "a"})
	if err != nil {
		t.Fatal(err)
	}
	defer rc.Close()
	if n, _ := io.Copy(io.Discard, rc); n <= maxArt {
		t.Fatalf("read %d bytes; the proxy cannot tell the image was too big", n)
	}
}

func TestOpenSpoolsMP4(t *testing.T) {
	ffmpeg, err := exec.LookPath("ffmpeg")
	if err != nil {
		t.Skip("ffmpeg not installed")
	}
	m4a := filepath.Join(t.TempDir(), "tail-moov.m4a")
	if out, err := exec.Command(ffmpeg, "-hide_banner", "-loglevel", "error", "-f", "lavfi", "-i",
		"sine=frequency=440:sample_rate=44100:duration=3", "-c:a", "aac", "-ac", "2", m4a).CombinedOutput(); err != nil {
		t.Fatalf("encode: %v: %s", err, out)
	}
	audio, err := os.ReadFile(m4a)
	if err != nil {
		t.Fatal(err)
	}
	for _, typ := range []string{"audio/mp4", "application/octet-stream", ""} {
		t.Run("type="+typ, func(t *testing.T) {
			f, srv := newFake(t, extAPIKey, extFormPost)
			f.handlers["stream"] = func(w http.ResponseWriter, _ url.Values) {
				w.Header()["Content-Type"] = []string{typ}
				_, _ = w.Write(audio)
			}
			tmp := t.TempDir()
			t.Setenv("TMPDIR", tmp)
			src, _ := newSource(t, srv, func(c *Config) { c.FFmpeg = ffmpeg })
			r, err := src.Open(t.Context(), source.TrackRef{Source: src.ID(), ID: "s"}, time.Second)
			if err != nil {
				t.Fatal(err)
			}
			n, err := io.Copy(io.Discard, r)
			_ = r.Close()
			if err != nil {
				t.Fatal(err)
			}
			if got := float64(n) / pcmPerSecond; got < 1.9 || got > 2.1 {
				t.Fatalf("decoded %.2f s of a 3 s m4a from 1 s", got)
			}
			if left, _ := os.ReadDir(tmp); len(left) != 0 {
				t.Fatalf("spool files left behind: %v", left)
			}
		})
	}
}

func TestMissingItemsDoNotDisableTheSource(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["getCoverArt"] = func(w http.ResponseWriter, _ url.Values) { http.NotFound(w, nil) }
	src, _ := newSource(t, srv)
	for range 3 {
		if _, _, err := src.Art(t.Context(), source.ArtRef{Source: src.ID(), ID: "nope"}); !errors.Is(err, source.ErrNotFound) || errors.Is(err, source.ErrUnavailable) {
			t.Fatalf("HTTP 404 art: %v", err)
		}
	}
	if err := src.ensure(t.Context()); err != nil {
		t.Fatalf("missing art took the source down: %v", err)
	}
}

func TestConcurrentFailuresBackOffOnce(t *testing.T) {
	f, _ := newFake(t, extAPIKey, extFormPost)
	var mu sync.Mutex
	down := false
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		d := down
		mu.Unlock()
		if d {
			http.Error(w, "down", http.StatusBadGateway)
			return
		}
		f.ServeHTTP(w, r)
	}))
	defer srv.Close()
	src, _ := newSource(t, srv)
	if err := src.Probe(t.Context()); err != nil {
		t.Fatal(err)
	}
	mu.Lock()
	down = true
	mu.Unlock()
	var wg sync.WaitGroup
	for range 10 {
		wg.Go(func() {
			_, err := src.Resolve(t.Context(), source.TrackRef{Source: src.ID(), ID: "s"})
			_ = src.guard(t.Context(), source.ErrNotFound)
			if !errors.Is(err, source.ErrUnavailable) {
				t.Errorf("outage: %v", err)
			}
		})
	}
	wg.Wait()
	src.mu.Lock()
	defer src.mu.Unlock()
	if src.ready || src.backoff != minBackoff {
		t.Fatalf("ready=%v backoff=%v after one outage, want down with %v", src.ready, src.backoff, minBackoff)
	}
}

func TestCancelledWaiterLeavesASlowProbe(t *testing.T) {
	release := make(chan struct{})
	f, _ := newFake(t, extAPIKey, extFormPost)
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		<-release
		f.ServeHTTP(w, r)
	}))
	defer srv.Close()
	defer close(release)
	src, _ := newSource(t, srv)
	go func() { _ = src.Probe(context.Background()) }()
	for {
		src.mu.Lock()
		p := src.probing
		src.mu.Unlock()
		if p != nil {
			break
		}
		time.Sleep(time.Millisecond)
	}
	ctx, cancel := context.WithTimeout(t.Context(), 50*time.Millisecond)
	defer cancel()
	start := time.Now()
	if err := src.ensure(ctx); !errors.Is(err, context.DeadlineExceeded) {
		t.Fatalf("got %v", err)
	}
	if waited := time.Since(start); waited > 2*time.Second {
		t.Fatalf("cancelled caller waited %v for another caller's probe", waited)
	}
}

func TestCachedArtistsRefusedAfterAuthFailure(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["getArtists"] = func(w http.ResponseWriter, _ url.Values) {
		ok(w, map[string]any{"artists": map[string]any{"index": []any{}}})
	}
	f.handlers["getSong"] = func(w http.ResponseWriter, _ url.Values) { fail(w, 44, "revoked") }
	src, _ := newSource(t, srv)
	if _, err := src.Browse(t.Context(), source.NodeRef{Source: src.ID()}, source.Page{}); err != nil {
		t.Fatal(err)
	}
	if _, err := src.Resolve(t.Context(), source.TrackRef{Source: src.ID(), ID: "s"}); !errors.Is(err, ErrAuth) {
		t.Fatalf("revoked: %v", err)
	}
	if _, err := src.Browse(t.Context(), source.NodeRef{Source: src.ID()}, source.Page{}); !errors.Is(err, ErrAuth) {
		t.Fatalf("cached browse after a revoked key: %v", err)
	}
}

func TestNon200AuthEnvelopeLocksOut(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["getSong"] = func(w http.ResponseWriter, _ url.Values) {
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusUnauthorized)
		_, _ = w.Write(envelope(map[string]any{"status": "failed", "error": map[string]any{"code": 44, "message": "revoked"}}))
	}
	src, _ := newSource(t, srv)
	if _, err := src.Resolve(t.Context(), source.TrackRef{Source: src.ID(), ID: "s"}); !errors.Is(err, ErrAuth) {
		t.Fatalf("401 with code 44: %v", err)
	}
	pings := len(f.requests("ping"))
	if err := src.Probe(t.Context()); !errors.Is(err, ErrAuth) {
		t.Fatalf("after lockout: %v", err)
	}
	if len(f.requests("ping")) != pings {
		t.Fatal("probed again with a rejected key")
	}
}

func truncated(w http.ResponseWriter, typ, partial string) {
	w.Header().Set("Content-Type", typ)
	w.Header().Set("Content-Length", "100000")
	_, _ = io.WriteString(w, partial)
	if fl, ok := w.(http.Flusher); ok {
		fl.Flush()
	}
	panic(http.ErrAbortHandler)
}

func TestBrokenBodiesBackOff(t *testing.T) {
	for name, read := range map[string]func(*Source) error{
		"catalogue": func(src *Source) error {
			_, err := src.Resolve(context.Background(), source.TrackRef{Source: src.ID(), ID: "s"})
			return err
		},
		"art": func(src *Source) error {
			body, _, err := src.Art(context.Background(), source.ArtRef{Source: src.ID(), ID: "a"})
			if err != nil {
				return err
			}
			defer body.Close()
			_, err = io.ReadAll(body)
			return err
		},
	} {
		t.Run(name, func(t *testing.T) {
			f, srv := newFake(t, extAPIKey, extFormPost)
			f.handlers["getSong"] = func(w http.ResponseWriter, _ url.Values) {
				truncated(w, "application/json", `{"subsonic-response":{"status":"ok","song":{`)
			}
			f.handlers["getCoverArt"] = func(w http.ResponseWriter, _ url.Values) {
				truncated(w, "image/png", "\x89PNG")
			}
			src, _ := newSource(t, srv)
			if err := src.Probe(t.Context()); err != nil {
				t.Fatal(err)
			}
			if err := read(src); !errors.Is(err, source.ErrUnavailable) {
				t.Fatalf("broken body: %v", err)
			}
			src.mu.Lock()
			ready := src.ready
			src.mu.Unlock()
			if ready {
				t.Fatal("source still ready after a broken body")
			}
		})
	}
}

func TestArtistWaiterIsCancellable(t *testing.T) {
	release := make(chan struct{})
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["getArtists"] = func(w http.ResponseWriter, _ url.Values) {
		<-release
		ok(w, map[string]any{"artists": map[string]any{"index": []any{}}})
	}
	src, _ := newSource(t, srv)
	defer close(release)
	if err := src.Probe(t.Context()); err != nil {
		t.Fatal(err)
	}
	go func() { _, _ = src.Browse(context.Background(), source.NodeRef{Source: src.ID()}, source.Page{}) }()
	for {
		src.rootMu.Lock()
		loading := src.rootLoading
		src.rootMu.Unlock()
		if loading != nil {
			break
		}
		time.Sleep(time.Millisecond)
	}
	ctx, cancel := context.WithTimeout(t.Context(), 50*time.Millisecond)
	defer cancel()
	start := time.Now()
	if _, err := src.Browse(ctx, source.NodeRef{Source: src.ID()}, source.Page{}); !errors.Is(err, context.DeadlineExceeded) {
		t.Fatalf("got %v", err)
	}
	if waited := time.Since(start); waited > 2*time.Second {
		t.Fatalf("cancelled browse waited %v", waited)
	}
}

func TestArtistPagesAreCopies(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["getArtists"] = func(w http.ResponseWriter, _ url.Values) {
		ok(w, map[string]any{"artists": map[string]any{"index": []any{
			map[string]any{"artist": []any{map[string]any{"id": "a1", "name": "One"}}},
		}}})
	}
	src, _ := newSource(t, srv)
	root := source.NodeRef{Source: src.ID()}
	res, err := src.Browse(t.Context(), root, source.Page{})
	if err != nil || len(res.Nodes) != 1 {
		t.Fatalf("%+v, %v", res, err)
	}
	res.Nodes[0].Title = "changed"
	again, err := src.Browse(t.Context(), root, source.Page{})
	if err != nil || again.Nodes[0].Title != "One" {
		t.Fatalf("cache shared with a caller: %+v, %v", again, err)
	}
}

func TestNon200GenericEnvelopeBacksOff(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["getSong"] = func(w http.ResponseWriter, _ url.Values) {
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusServiceUnavailable)
		_, _ = w.Write(envelope(map[string]any{"status": "failed", "error": map[string]any{"code": 0, "message": "busy"}}))
	}
	src, _ := newSource(t, srv)
	if err := src.Probe(t.Context()); err != nil {
		t.Fatal(err)
	}
	_, err := src.Resolve(t.Context(), source.TrackRef{Source: src.ID(), ID: "s"})
	var ae *APIError
	if !errors.Is(err, source.ErrUnavailable) || !errors.As(err, &ae) {
		t.Fatalf("503 with code 0: %v", err)
	}
	src.mu.Lock()
	ready := src.ready
	src.mu.Unlock()
	if ready {
		t.Fatal("source still ready after a 503")
	}
}

func TestEncodedKeyIsRedacted(t *testing.T) {
	const key = "nds_a+b/c=d"
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_ = r.ParseForm()
		if strings.HasSuffix(r.URL.Path, "/getOpenSubsonicExtensions") {
			ok(w, map[string]any{"openSubsonic": true, "openSubsonicExtensions": []extension{{Name: extAPIKey, Versions: []int{1}}}})
			return
		}
		fail(w, 44, "bad request "+url.Values{"apiKey": {key}}.Encode())
	}))
	defer srv.Close()
	src, logs := newSource(t, srv, func(c *Config) { c.APIKey = key })
	err := src.Probe(t.Context())
	if !errors.Is(err, ErrAuth) {
		t.Fatalf("got %v", err)
	}
	for _, s := range []string{err.Error(), logs.String()} {
		if strings.Contains(s, url.QueryEscape(key)) || strings.Contains(s, key) {
			t.Fatalf("key leaked: %s", s)
		}
	}
}

func TestXMLAuthFailureOnCatalogueCall(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["getSong"] = func(w http.ResponseWriter, _ url.Values) {
		w.Header().Set("Content-Type", "text/xml")
		_, _ = io.WriteString(w, `<subsonic-response status="failed"><error code="44" message="revoked"/></subsonic-response>`)
	}
	src, _ := newSource(t, srv)
	if _, err := src.Resolve(t.Context(), source.TrackRef{Source: src.ID(), ID: "s"}); !errors.Is(err, ErrAuth) {
		t.Fatalf("xml 44 on getSong: %v", err)
	}
}

func TestBadRequestDoesNotDisableTheSource(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["getCoverArt"] = func(w http.ResponseWriter, _ url.Values) {
		http.Error(w, "id too long", http.StatusRequestURITooLong)
	}
	src, _ := newSource(t, srv)
	if err := src.Probe(t.Context()); err != nil {
		t.Fatal(err)
	}
	_, _, err := src.Art(t.Context(), source.ArtRef{Source: src.ID(), ID: strings.Repeat("x", 100)})
	if err == nil || errors.Is(err, source.ErrUnavailable) {
		t.Fatalf("414: %v", err)
	}
	src.mu.Lock()
	ready := src.ready
	src.mu.Unlock()
	if !ready {
		t.Fatal("one bad request took the source down")
	}
}

func TestEnvelopesWithoutAJSONType(t *testing.T) {
	authFail := envelope(map[string]any{"status": "failed", "error": map[string]any{"code": 44, "message": "revoked"}})
	for name, h := range map[string]func(w http.ResponseWriter, _ url.Values){
		"art, no type": func(w http.ResponseWriter, _ url.Values) {
			w.Header()["Content-Type"] = nil
			_, _ = w.Write(authFail)
		},
		"art, octet-stream": func(w http.ResponseWriter, _ url.Values) {
			w.Header().Set("Content-Type", "application/octet-stream")
			_, _ = w.Write(authFail)
		},
		"art, 401 text/plain": func(w http.ResponseWriter, _ url.Values) {
			w.Header().Set("Content-Type", "text/plain")
			w.WriteHeader(http.StatusUnauthorized)
			_, _ = w.Write(authFail)
		},
	} {
		t.Run(name, func(t *testing.T) {
			f, srv := newFake(t, extAPIKey, extFormPost)
			f.handlers["getCoverArt"] = h
			src, _ := newSource(t, srv)
			if _, _, err := src.Art(t.Context(), source.ArtRef{Source: src.ID(), ID: "a"}); !errors.Is(err, ErrAuth) {
				t.Fatalf("got %v", err)
			}
		})
	}
	t.Run("catalogue, xml as text/plain", func(t *testing.T) {
		f, srv := newFake(t, extAPIKey, extFormPost)
		f.handlers["getSong"] = func(w http.ResponseWriter, _ url.Values) {
			w.Header().Set("Content-Type", "text/plain")
			_, _ = io.WriteString(w, `<?xml version="1.0"?><subsonic-response status="failed"><error code="44" message="revoked"/></subsonic-response>`)
		}
		src, _ := newSource(t, srv)
		if _, err := src.Resolve(t.Context(), source.TrackRef{Source: src.ID(), ID: "s"}); !errors.Is(err, ErrAuth) {
			t.Fatalf("got %v", err)
		}
	})
}

func TestStatusTextIsRedacted(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["getSong"] = func(w http.ResponseWriter, _ url.Values) {
		ok(w, map[string]any{"status": "bad " + testKey})
	}
	src, logs := newSource(t, srv)
	_, err := src.Resolve(t.Context(), source.TrackRef{Source: src.ID(), ID: "s"})
	if err == nil || strings.Contains(err.Error(), testKey) || strings.Contains(logs.String(), testKey) {
		t.Fatalf("key leaked: %v", err)
	}
}

func TestPartialOutageBacksOffExponentially(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["getSong"] = func(w http.ResponseWriter, _ url.Values) {
		http.Error(w, "busy", http.StatusServiceUnavailable)
	}
	f.handlers["getArtists"] = func(w http.ResponseWriter, _ url.Values) {
		ok(w, map[string]any{"artists": map[string]any{"index": []any{}}})
	}
	src, _ := newSource(t, srv)
	now := time.Unix(1000, 0)
	src.now = func() time.Time { return now }
	backoff := func() time.Duration {
		src.mu.Lock()
		defer src.mu.Unlock()
		return src.backoff
	}
	for _, want := range []time.Duration{minBackoff, 2 * minBackoff, 4 * minBackoff} {
		if _, err := src.Resolve(t.Context(), source.TrackRef{Source: src.ID(), ID: "s"}); !errors.Is(err, source.ErrUnavailable) {
			t.Fatalf("503: %v", err)
		}
		if got := backoff(); got != want {
			t.Fatalf("backoff %v, want %v", got, want)
		}
		now = now.Add(want)
	}
	if _, err := src.Browse(t.Context(), source.NodeRef{Source: src.ID()}, source.Page{}); err != nil {
		t.Fatal(err)
	}
	if got := backoff(); got != 0 {
		t.Fatalf("backoff %v after a success, want 0", got)
	}
}

func TestCompleteArtResetsBackoff(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	f.handlers["getCoverArt"] = func(w http.ResponseWriter, _ url.Values) {
		w.Header().Set("Content-Type", "image/png")
		_, _ = w.Write([]byte("\x89PNG\r\n\x1a\n"))
	}
	src, _ := newSource(t, srv)
	if err := src.Probe(t.Context()); err != nil {
		t.Fatal(err)
	}
	src.mu.Lock()
	src.backoff = maxBackoff
	src.mu.Unlock()
	body, _, err := src.Art(t.Context(), source.ArtRef{Source: src.ID(), ID: "a"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := io.ReadAll(body); err != nil {
		t.Fatal(err)
	}
	body.Close()
	src.mu.Lock()
	defer src.mu.Unlock()
	if src.backoff != 0 {
		t.Fatalf("backoff %v after a complete transfer", src.backoff)
	}
}

func TestHealth(t *testing.T) {
	f, srv := newFake(t, extAPIKey, extFormPost)
	src, _ := newSource(t, srv)
	if ready, problem := src.Health(); ready || problem != "" {
		t.Fatalf("before contact: ready=%v problem=%q", ready, problem)
	}
	if src.BaseURL() != srv.URL {
		t.Fatalf("BaseURL = %q, want %q", src.BaseURL(), srv.URL)
	}
	if err := src.Probe(t.Context()); err != nil {
		t.Fatal(err)
	}
	if ready, problem := src.Health(); !ready || problem != "" {
		t.Fatalf("after probe: ready=%v problem=%q", ready, problem)
	}
	f.handlers["getSong"] = func(w http.ResponseWriter, _ url.Values) { fail(w, 44, "key revoked") }
	_, _ = src.Resolve(t.Context(), source.TrackRef{Source: src.ID(), ID: "s1"})
	if ready, problem := src.Health(); ready || !strings.Contains(problem, "key revoked") {
		t.Fatalf("after auth failure: ready=%v problem=%q", ready, problem)
	}
}
