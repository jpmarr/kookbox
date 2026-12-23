package main

import (
	"bytes"
	"cmp"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"testing/fstest"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/seal"
	"github.com/jpmarr/kookbox/internal/source/local"
	"github.com/jpmarr/kookbox/internal/source/spotify"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func TestSpotifyFromEnv(t *testing.T) {
	cfg, err := spotifyFromEnv(fakeEnv{}.env(), ":8080")
	if err != nil || cfg.clientID != "" || cfg.key.Valid() || cfg.redirect.String() != "http://127.0.0.1:8080/api/spotify/callback" {
		t.Fatalf("no settings: %+v, %v", cfg, err)
	}
	if cfg, err := spotifyFromEnv(fakeEnv{"KOOKBOX_SPOTIFY_CLIENT_ID": "c"}.env(), ":8080"); err != nil || cfg.clientID != "c" || cfg.key.Valid() {
		t.Fatalf("client id without key: %+v, %v", cfg, err)
	}
	e := fakeEnv{"KOOKBOX_SPOTIFY_CLIENT_ID": "c", "KOOKBOX_SECRET_KEY": seal.GenerateKey()}
	cfg, err = spotifyFromEnv(e.env(), ":9090")
	if err != nil {
		t.Fatal(err)
	}
	if cfg.redirect.String() != "http://127.0.0.1:9090/api/spotify/callback" || cfg.handover != defaultHandover || !cfg.key.Valid() {
		t.Fatalf("cfg = %+v", cfg)
	}
	if _, ok := e["KOOKBOX_SECRET_KEY"]; ok {
		t.Fatal("secret key left in the environment")
	}
	for name, extra := range map[string]fakeEnv{
		"localhost":    {"KOOKBOX_SPOTIFY_REDIRECT_URI": "http://localhost:8080/api/spotify/callback"},
		"lan http":     {"KOOKBOX_SPOTIFY_REDIRECT_URI": "http://192.168.1.2:8080/api/spotify/callback"},
		"wrong path":   {"KOOKBOX_SPOTIFY_REDIRECT_URI": "https://k.example/callback"},
		"bad handover": {"KOOKBOX_SPOTIFY_HANDOVER": "1m"},
		"bad key":      {"KOOKBOX_SECRET_KEY": "c2hvcnQ="},
	} {
		e := fakeEnv{"KOOKBOX_SPOTIFY_CLIENT_ID": "c", "KOOKBOX_SECRET_KEY": seal.GenerateKey()}
		for k, v := range extra {
			e[k] = v
		}
		if _, err := spotifyFromEnv(e.env(), ":8080"); err == nil {
			t.Errorf("%s: accepted", name)
		}
	}
	e = fakeEnv{"KOOKBOX_SPOTIFY_CLIENT_ID": "c", "KOOKBOX_SECRET_KEY": seal.GenerateKey(),
		"KOOKBOX_SPOTIFY_REDIRECT_URI": "https://k.example/api/spotify/callback"}
	if cfg, err := spotifyFromEnv(e.env(), ":8080"); err != nil || cfg.redirect.Host != "k.example" {
		t.Fatalf("https redirect: %v %v", cfg, err)
	}
}

const (
	testTrackID = "4cOdK2wGLETKBW3PvgPWqT"
	testImageID = "ab67616d0000b2738863bc11d2aa12b54f5aeb36"
	testAlbumID = "6N9PS4QXF1D0OWPk0Sxtb4"
)

// fakeConnect is the Spotify account's playback state as the fake API sees it.
type fakeConnect struct {
	mu      sync.Mutex
	uri     string
	playing bool
	playErr string
	// offline drops the device: it isn't listed, and calls to it answer 404 without a reason.
	offline bool
	stuck   bool
	log     []string
	onPause func()
	// progress, if set, replaces the fixed 1 s position; volume is reported when set.
	progress func() int64
	volume   *int
	// scope, if set, replaces the playback-only grant.
	scope string
	// from is the position the last play asked for.
	from int64
}

func (d *fakeConnect) record(s string) {
	d.mu.Lock()
	d.log = append(d.log, s)
	d.mu.Unlock()
}

func (d *fakeConnect) calls() []string {
	d.mu.Lock()
	defer d.mu.Unlock()
	return append([]string(nil), d.log...)
}

func (d *fakeConnect) setOffline(on bool) {
	d.mu.Lock()
	d.offline = on
	d.mu.Unlock()
}

func (d *fakeConnect) missing(w http.ResponseWriter) bool {
	d.mu.Lock()
	defer d.mu.Unlock()
	if d.offline {
		writeAPI(w, http.StatusNotFound, map[string]any{"error": map[string]any{"status": 404, "message": "Device not found"}})
	}
	return d.offline
}

func (d *fakeConnect) routes(mux *http.ServeMux) {
	mux.HandleFunc("GET /v1/me/player", func(w http.ResponseWriter, _ *http.Request) {
		d.mu.Lock()
		defer d.mu.Unlock()
		if d.uri == "" {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		progress := int64(1000)
		if d.progress != nil {
			progress = d.progress()
		}
		device := map[string]any{"id": "dev-1"}
		if d.volume != nil {
			device["volume_percent"] = *d.volume
		}
		writeAPI(w, http.StatusOK, map[string]any{"device": device, "is_playing": d.playing,
			"progress_ms": progress, "item": map[string]any{"uri": d.uri, "duration_ms": 213560}})
	})
	mux.HandleFunc("PUT /v1/me/player/play", func(w http.ResponseWriter, r *http.Request) {
		d.record("play")
		if d.missing(w) {
			return
		}
		var body struct {
			URIs       []string `json:"uris"`
			PositionMS int64    `json:"position_ms"`
		}
		_ = json.NewDecoder(r.Body).Decode(&body)
		d.mu.Lock()
		defer d.mu.Unlock()
		if d.playErr != "" {
			writeAPI(w, http.StatusNotFound, map[string]any{"error": map[string]any{"status": 404, "reason": d.playErr}})
			return
		}
		if len(body.URIs) > 0 {
			d.uri, d.from = body.URIs[0], body.PositionMS
		}
		d.playing = true
		w.WriteHeader(http.StatusNoContent)
	})
	mux.HandleFunc("PUT /v1/me/player/pause", func(w http.ResponseWriter, _ *http.Request) {
		d.record("pause")
		if d.missing(w) {
			return
		}
		if d.onPause != nil {
			d.onPause()
		}
		d.mu.Lock()
		d.playing = d.playing && d.stuck
		d.mu.Unlock()
		w.WriteHeader(http.StatusNoContent)
	})
	for _, path := range []string{"PUT /v1/me/player/repeat", "PUT /v1/me/player/volume"} {
		mux.HandleFunc(path, func(w http.ResponseWriter, _ *http.Request) {
			if !d.missing(w) {
				w.WriteHeader(http.StatusNoContent)
			}
		})
	}
}

func fakeSpotifyAPI(t *testing.T, dev *fakeConnect) *httptest.Server {
	track := map[string]any{
		"id": testTrackID, "name": "Never", "duration_ms": 213560, "track_number": 1, "disc_number": 1,
		"artists":      []any{map[string]any{"name": "Rick"}},
		"album":        map[string]any{"id": testAlbumID, "name": "Whenever", "total_tracks": 3, "images": []any{map[string]any{"url": "https://i.scdn.co/image/" + testImageID, "width": 640}}},
		"external_ids": map[string]any{"isrc": "GBARL8700052"},
	}
	mux := http.NewServeMux()
	mux.HandleFunc("POST /accounts/api/token", func(w http.ResponseWriter, _ *http.Request) {
		dev.mu.Lock()
		scope := cmp.Or(dev.scope, spotify.RequiredScopes)
		dev.mu.Unlock()
		writeAPI(w, http.StatusOK, map[string]any{"access_token": "access", "refresh_token": "refresh", "expires_in": 3600, "scope": scope})
	})
	mux.HandleFunc("GET /v1/tracks/{id}", func(w http.ResponseWriter, r *http.Request) {
		if r.PathValue("id") != testTrackID {
			writeAPI(w, http.StatusNotFound, map[string]any{"error": map[string]any{"status": 404}})
			return
		}
		writeAPI(w, http.StatusOK, track)
	})
	mux.HandleFunc("GET /v1/search", func(w http.ResponseWriter, _ *http.Request) {
		writeAPI(w, http.StatusOK, map[string]any{"tracks": map[string]any{"items": []any{track}}})
	})
	mux.HandleFunc("GET /v1/me/player/devices", func(w http.ResponseWriter, _ *http.Request) {
		devices := []any{map[string]any{"id": "dev-1", "name": "Mac", "type": "Computer"}}
		dev.mu.Lock()
		if dev.offline {
			devices = nil
		}
		dev.mu.Unlock()
		writeAPI(w, http.StatusOK, map[string]any{"devices": devices})
	})
	mux.HandleFunc("GET /v1/albums/{id}/tracks", func(w http.ResponseWriter, r *http.Request) {
		if r.PathValue("id") != testAlbumID {
			writeAPI(w, http.StatusNotFound, map[string]any{"error": map[string]any{"status": 404}})
			return
		}
		rick := []any{map[string]any{"name": "Rick"}}
		writeAPI(w, http.StatusOK, map[string]any{"items": []any{
			map[string]any{"id": testTrackID, "name": "Never", "duration_ms": 213560, "track_number": 1, "disc_number": 1, "artists": rick},
			map[string]any{"id": importTrackID(901), "name": "Gonna", "duration_ms": 200000, "track_number": 2, "disc_number": 1, "artists": rick},
			map[string]any{"id": importTrackID(903), "name": "Duet", "duration_ms": 200000, "track_number": 4, "disc_number": 1,
				"artists": []any{map[string]any{"name": "Rick"}, map[string]any{"name": "Guest"}}},
			map[string]any{"id": importTrackID(902), "name": "Gone", "track_number": 3, "disc_number": 1, "artists": rick, "is_playable": false},
		}, "next": nil})
	})
	dev.routes(mux)
	playlistRoutes(mux)
	srv := httptest.NewServer(mux)
	t.Cleanup(srv.Close)
	return srv
}

// headerAuth authenticates by the X-User header: "owner" is the server owner; others are members.
type headerAuth struct{ rooms map[string]int64 }

func (headerAuth) Authenticate(_ http.ResponseWriter, r *http.Request) (auth.Principal, error) {
	switch u := r.Header.Get("X-User"); u {
	case "":
		return auth.Principal{}, auth.ErrUnauthenticated
	case "owner":
		return auth.Principal{UserID: "owner", DeviceID: "owner-dev", ServerOwner: true}, nil
	case "display":
		return auth.Principal{UserID: "owner", DeviceID: "owner-dev", ServerOwner: true, Display: 1}, nil
	default:
		return auth.Principal{UserID: u, DeviceID: u + "-dev"}, nil
	}
}

func (a headerAuth) RoomID(_ context.Context, slug string) (int64, error) {
	id, ok := a.rooms[slug]
	if !ok {
		return 0, auth.ErrNotFound
	}
	return id, nil
}

// testPerms: "host" manages the room, "guest" is a listener, anyone else is a stranger.
type testPerms struct{ rules.Listener }

func (testPerms) Allows(user string, p rules.Permission) bool {
	switch user {
	case "host":
		return true
	case "guest":
		return p != rules.ManageRoom
	}
	return false
}

type spotifyFixture struct {
	t    *testing.T
	st   *store.Store
	svc  *spotifyService
	h    http.Handler
	room int64
	dev  *fakeConnect
}

func newSpotifyFixture(t *testing.T) *spotifyFixture {
	t.Helper()
	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	r, err := st.EnsureRoom(t.Context(), "main", "Main")
	if err != nil {
		t.Fatal(err)
	}
	for _, u := range []string{"owner", "host", "guest"} {
		if _, err := st.DB.ExecContext(t.Context(), `INSERT INTO users (id, name, server_owner, created_at) VALUES (?, ?, ?, 1)`, u, u, u == "owner"); err != nil {
			t.Fatal(err)
		}
		if _, err := st.DB.ExecContext(t.Context(), `INSERT INTO devices (id, user_id, token_hash, label, created_at, last_seen_at, expires_at)
			VALUES (?, ?, ?, 'x', 1, 1, 9999999999999)`, u+"-dev", u, []byte(u)); err != nil {
			t.Fatal(err)
		}
	}
	dev := &fakeConnect{}
	api := fakeSpotifyAPI(t, dev)
	key, _ := seal.ParseKey(seal.GenerateKey())
	redirect, _ := url.Parse("http://127.0.0.1:8080/api/spotify/callback")
	cfg := &spotifyEnv{clientID: "client", redirect: redirect, key: key,
		accountsURL: api.URL + "/accounts", apiURL: api.URL + "/v1", imageURL: api.URL + "/image"}
	other, err := st.CreateRoom(t.Context(), db.CreateRoomParams{Slug: "other", Name: "Other", CreatedAt: 1})
	if err != nil {
		t.Fatal(err)
	}
	svc, err := newSpotifyService(t.Context(), cfg, st, headerAuth{rooms: map[string]int64{"main": r.ID, "other": other.ID}}, func(int64) rules.Permissions { return testPerms{} }, discard(), nil)
	if err != nil {
		t.Fatal(err)
	}
	svc.timings = spotify.Timings{StartPoll: 5 * time.Millisecond, StartTimeout: time.Second, MidPoll: 50 * time.Millisecond,
		StopSettle: 10 * time.Millisecond}
	svc.stopWithin = 500 * time.Millisecond
	return &spotifyFixture{t: t, st: st, svc: svc, h: svc.handler(), room: r.ID, dev: dev}
}

func (f *spotifyFixture) call(user, method, path string, body any) (int, map[string]any, http.Header) {
	f.t.Helper()
	var rd io.Reader
	if body != nil {
		b, _ := json.Marshal(body)
		rd = bytes.NewReader(b)
	}
	req := httptest.NewRequest(method, "http://127.0.0.1:8080"+path, rd)
	if body != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	if user != "" {
		req.Header.Set("X-User", user)
	}
	w := httptest.NewRecorder()
	f.h.ServeHTTP(w, req)
	out := map[string]any{}
	_ = json.Unmarshal(w.Body.Bytes(), &out)
	return w.Code, out, w.Header()
}

func (f *spotifyFixture) link() {
	f.t.Helper()
	if code, _, _ := f.call("owner", "POST", "/api/spotify/terms", map[string]any{}); code != http.StatusNoContent {
		f.t.Fatalf("terms: %d", code)
	}
	code, out, _ := f.call("owner", "POST", "/api/spotify/link", map[string]any{})
	if code != http.StatusOK {
		f.t.Fatalf("link: %d %v", code, out)
	}
	u, _ := url.Parse(out["url"].(string))
	code, _, resp := f.call("owner", "GET", "/api/spotify/callback?code=good&state="+url.QueryEscape(u.Query().Get("state")), nil)
	if code != http.StatusSeeOther || resp.Get("Location") != "/?spotify=linked" {
		f.t.Fatalf("callback: %d %s", code, resp.Get("Location"))
	}
}

func (f *spotifyFixture) enable() {
	f.t.Helper()
	code, out, _ := f.call("owner", "PUT", "/api/rooms/main/spotify", map[string]any{"deviceId": "dev-1", "deviceName": "Mac", "enabled": true})
	if code != http.StatusNoContent {
		f.t.Fatalf("enable: %d %v", code, out)
	}
}

func TestSpotifyLinkFlow(t *testing.T) {
	f := newSpotifyFixture(t)
	if code, _, _ := f.call("", "GET", "/api/spotify", nil); code != http.StatusUnauthorized {
		t.Fatalf("anonymous status: %d", code)
	}
	if code, _, _ := f.call("host", "GET", "/api/spotify", nil); code != http.StatusForbidden {
		t.Fatalf("room owner status: %d", code)
	}
	if code, out, _ := f.call("owner", "POST", "/api/spotify/link", map[string]any{}); code != http.StatusConflict {
		t.Fatalf("link before terms: %d %v", code, out)
	}
	f.call("owner", "POST", "/api/spotify/terms", map[string]any{})

	req := httptest.NewRequest(http.MethodPost, "http://localhost:8080/api/spotify/link", strings.NewReader("{}"))
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("X-User", "owner")
	w := httptest.NewRecorder()
	f.h.ServeHTTP(w, req)
	if w.Code != http.StatusConflict || !strings.Contains(w.Body.String(), "127.0.0.1:8080") {
		t.Fatalf("link from another host: %d %s", w.Code, w.Body)
	}

	_, out, _ := f.call("owner", "POST", "/api/spotify/link", map[string]any{})
	u, _ := url.Parse(out["url"].(string))
	state := u.Query().Get("state")
	if _, _, resp := f.call("host", "GET", "/api/spotify/callback?code=good&state="+url.QueryEscape(state), nil); resp.Get("Location") != "/?spotify=failed" {
		t.Fatalf("callback by a non-owner: %s", resp.Get("Location"))
	}
	f.link()
	code, out, _ := f.call("owner", "GET", "/api/spotify", nil)
	if code != http.StatusOK || out["linked"] != true || out["termsAcked"] != true {
		t.Fatalf("status: %d %v", code, out)
	}
	if code, _, _ := f.call("owner", "DELETE", "/api/spotify", nil); code != http.StatusNoContent {
		t.Fatalf("unlink: %d", code)
	}
	acct, _ := f.st.GetSpotifyAccount(t.Context())
	if acct.RefreshToken != nil {
		t.Fatal("token kept after unlink")
	}
}

func TestSpotifyLinksFromLocalhostThroughTheLoopbackCallback(t *testing.T) {
	f := newSpotifyFixture(t)
	f.svc.env.public, _ = url.Parse("http://localhost:8080")
	f.h = f.svc.handler()
	f.call("owner", "POST", "/api/spotify/terms", map[string]any{})
	at := func(host, user, method, path, body string) *httptest.ResponseRecorder {
		req := httptest.NewRequest(method, "http://"+host+path, strings.NewReader(body))
		if body != "" {
			req.Header.Set("Content-Type", "application/json")
		}
		if user != "" {
			req.Header.Set("X-User", user)
		}
		w := httptest.NewRecorder()
		f.h.ServeHTTP(w, req)
		return w
	}
	if w := at("192.168.1.5:8080", "owner", "POST", "/api/spotify/link", "{}"); w.Code != http.StatusConflict ||
		!strings.Contains(w.Body.String(), "http://localhost:8080") {
		t.Fatalf("link from a LAN address: %d %s", w.Code, w.Body)
	}
	w := at("localhost:8080", "owner", "POST", "/api/spotify/link", "{}")
	if w.Code != http.StatusOK {
		t.Fatalf("link from localhost: %d %s", w.Code, w.Body)
	}
	var out map[string]string
	_ = json.Unmarshal(w.Body.Bytes(), &out)
	u, _ := url.Parse(out["url"])
	query := "code=good&state=" + url.QueryEscape(u.Query().Get("state"))

	w = at("127.0.0.1:8080", "", "GET", "/api/spotify/callback?"+query, "")
	if want := "http://localhost:8080/api/spotify/callback?" + query; w.Code != http.StatusSeeOther || w.Header().Get("Location") != want {
		t.Fatalf("loopback callback: %d %q, want %q", w.Code, w.Header().Get("Location"), want)
	}
	if w := at("127.0.0.1:8080", "owner", "GET", "/api/spotify/callback?"+query, ""); w.Code != http.StatusSeeOther ||
		!strings.HasPrefix(w.Header().Get("Location"), "http://localhost:8080/") {
		t.Fatalf("a loopback session must not consume the attempt: %d %q", w.Code, w.Header().Get("Location"))
	}
	if w := at("localhost:8080", "", "GET", "/api/spotify/callback?"+query, ""); w.Header().Get("Location") != "/?spotify=failed" {
		t.Fatalf("signed-out callback on localhost must not hop again: %s", w.Header().Get("Location"))
	}
	if w := at("localhost:8080", "owner", "GET", "/api/spotify/callback?"+query, ""); w.Header().Get("Location") != "/?spotify=linked" {
		t.Fatalf("callback on localhost: %s", w.Header().Get("Location"))
	}
}

func TestSpotifyNeverHandsCodesToAPlainHTTPLANAddress(t *testing.T) {
	f := newSpotifyFixture(t)
	f.svc.env.public, _ = url.Parse("http://192.168.1.5:8080")
	f.h = f.svc.handler()
	req := httptest.NewRequest(http.MethodGet, "http://127.0.0.1:8080/api/spotify/callback?code=c&state=s", nil)
	w := httptest.NewRecorder()
	f.h.ServeHTTP(w, req)
	if loc := w.Header().Get("Location"); loc != "/?spotify=failed" {
		t.Fatalf("callback handed off to %q", loc)
	}
	_, out, _ := f.call("owner", "GET", "/api/spotify", nil)
	if out["linkHere"] != true || out["linkFrom"] != "http://127.0.0.1:8080" {
		t.Fatalf("status: %v", out)
	}
}

func TestLoopbackPagesGoToLocalhost(t *testing.T) {
	pages := http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(http.StatusOK) })
	signedOut := func(http.ResponseWriter, *http.Request) bool { return true }
	signedIn := func(http.ResponseWriter, *http.Request) bool { return false }
	page := func(target, mode string) *http.Request {
		r := httptest.NewRequest(http.MethodGet, target, nil)
		r.Header.Set("Sec-Fetch-Mode", mode)
		return r
	}
	w := httptest.NewRecorder()
	toLocalhost("http://localhost:8080", signedIn, pages).ServeHTTP(w, page("http://127.0.0.1:8080/room/main", "navigate"))
	if w.Code != http.StatusOK {
		t.Fatalf("signed-in loopback session was moved: %d %s", w.Code, w.Header().Get("Location"))
	}
	w = httptest.NewRecorder()
	toLocalhost("http://localhost:8080", signedOut, pages).ServeHTTP(w, page("http://127.0.0.1:8080/room/main", "cors"))
	if w.Code != http.StatusOK {
		t.Fatalf("a non-navigation fetch was moved: %d %s", w.Code, w.Header().Get("Location"))
	}
	for _, tc := range []struct {
		public, method, url, want string
	}{
		{"http://localhost:8080", "GET", "http://127.0.0.1:8080/room/main?x=1", "http://localhost:8080/room/main?x=1"},
		{"http://localhost:8080", "GET", "http://[::1]:8080/", "http://localhost:8080/"},
		{"http://localhost:8080", "GET", "http://localhost:8080/", ""},
		{"http://localhost:8080", "GET", "http://192.168.1.5:8080/", ""},
		{"http://localhost:8080", "GET", "http://127.0.0.1:9090/", ""},
		{"http://localhost:8080", "POST", "http://127.0.0.1:8080/", ""},
		{"http://localhost:8080", "GET", "http://127.0.0.1:8080/display", ""},
		{"http://localhost:8080", "GET", "http://127.0.0.1:8080/display/pair", ""},
		{"http://localhost:8080", "GET", "http://127.0.0.1:8080/favicon.png", ""},
		{"http://localhost:8080", "GET", "http://127.0.0.1:8080/displays", "http://localhost:8080/displays"},
		{"https://kookbox.example", "GET", "http://127.0.0.1:8080/", ""},
	} {
		w := httptest.NewRecorder()
		r := httptest.NewRequest(tc.method, tc.url, nil)
		r.Header.Set("Accept", "text/html")
		toLocalhost(tc.public, signedOut, pages).ServeHTTP(w, r)
		if got := w.Header().Get("Location"); got != tc.want {
			t.Errorf("%s %s (public %s): redirect %q, want %q", tc.method, tc.url, tc.public, got, tc.want)
		}
	}
}

func TestSpotifyRoomSettings(t *testing.T) {
	f := newSpotifyFixture(t)
	if code, _, _ := f.call("owner", "PUT", "/api/rooms/main/spotify", map[string]any{"deviceId": "dev-1", "enabled": true}); code != http.StatusConflict {
		t.Fatalf("enable before linking: %d", code)
	}
	f.link()
	if code, _, _ := f.call("owner", "PUT", "/api/rooms/main/spotify", map[string]any{"enabled": true}); code != http.StatusConflict {
		t.Fatalf("enable without a device: %d", code)
	}
	if code, _, _ := f.call("host", "PUT", "/api/rooms/main/spotify", map[string]any{"deviceId": "dev-1"}); code != http.StatusForbidden {
		t.Fatalf("room owner chose the device: %d", code)
	}
	if code, _, _ := f.call("host", "GET", "/api/rooms/main/spotify/devices", nil); code != http.StatusForbidden {
		t.Fatalf("room owner listed devices: %d", code)
	}
	code, out, _ := f.call("owner", "GET", "/api/rooms/main/spotify/devices", nil)
	if code != http.StatusOK || !strings.Contains(fmt.Sprint(out["devices"]), "dev-1") {
		t.Fatalf("devices: %d %v", code, out)
	}
	f.enable()

	code, out, _ = f.call("guest", "GET", "/api/rooms/main/spotify", nil)
	if code != http.StatusOK || out["available"] != true || out["deviceId"] != nil || out["canManage"] != false {
		t.Fatalf("guest view: %d %v", code, out)
	}
	if code, _, _ := f.call("stranger", "GET", "/api/rooms/main/spotify", nil); code != http.StatusNotFound {
		t.Fatalf("stranger view: %d", code)
	}
	if code, _, _ := f.call("guest", "PUT", "/api/rooms/main/spotify", map[string]any{"venueUse": true}); code != http.StatusForbidden {
		t.Fatalf("guest set venue use: %d", code)
	}
	if code, _, _ := f.call("host", "PUT", "/api/rooms/main/spotify", map[string]any{"venueUse": true}); code != http.StatusNoContent {
		t.Fatalf("host set venue use: %d", code)
	}
	_, out, _ = f.call("guest", "GET", "/api/rooms/main/spotify", nil)
	if out["available"] != false || !strings.Contains(out["reason"].(string), "venue") {
		t.Fatalf("venue room: %v", out)
	}
}

func TestSpotifyAdmitAddsToLibraryOutOfBackgroundPlay(t *testing.T) {
	f := newSpotifyFixture(t)
	var ue *room.UnavailableError
	if _, err := f.svc.Admit(t.Context(), f.room, "spotify", testTrackID); !errors.As(err, &ue) {
		t.Fatalf("admit before setup: %v", err)
	}
	f.link()
	f.enable()
	id, err := f.svc.Admit(t.Context(), f.room, "spotify", testTrackID)
	if err != nil {
		t.Fatal(err)
	}
	again, err := f.svc.Admit(t.Context(), f.room, "spotify", testTrackID)
	if err != nil || again != id {
		t.Fatalf("second admit: %d %v", again, err)
	}
	var autoplay int
	var ref string
	if err := f.st.DB.QueryRowContext(t.Context(), `SELECT autoplay, source_ref FROM tracks WHERE id = ?`, id).Scan(&autoplay, &ref); err != nil {
		t.Fatal(err)
	}
	if autoplay != 0 || ref != testTrackID {
		t.Fatalf("autoplay %d ref %q", autoplay, ref)
	}
	tr, err := room.NewSQLStore(f.st).Track(t.Context(), id)
	if err != nil || tr.Link != "https://open.spotify.com/track/"+testTrackID || tr.Artist != "Rick" {
		t.Fatalf("track = %+v, %v", tr, err)
	}
	if got, err := f.svc.trackID(t.Context(), tr); err != nil || got != testTrackID {
		t.Fatalf("trackID = %q, %v", got, err)
	}
	for _, bad := range []string{"../../me", "0000000000000000000000"} {
		if _, err := f.svc.Admit(t.Context(), f.room, "spotify", bad); !errors.Is(err, room.ErrGone) {
			t.Errorf("admit %q: %v", bad, err)
		}
	}
}

func TestSpotifySearchNeedsAPlayableRoom(t *testing.T) {
	f := newSpotifyFixture(t)
	s := &sourceSearcher{lib: &fakeLibrary{}, cat: newCatalog(f.st, discard(), local.New(f.st, ""), nil, f.svc), roomID: f.svc.roomID}
	q := &kookboxv1.Search{Query: "never", Source: "spotify"}
	if _, e := s.Search(t.Context(), auth.Principal{UserID: "guest"}, "", q); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_DENIED {
		t.Fatalf("no room: %v", e)
	}
	if _, e := s.Search(t.Context(), auth.Principal{UserID: "guest"}, "main", q); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
		t.Fatalf("not set up: %v", e)
	}
	f.link()
	f.enable()
	out, e := s.Search(t.Context(), auth.Principal{UserID: "guest"}, "main", q)
	if e != nil || len(out.Tracks) != 1 {
		t.Fatalf("search: %v %v", out, e)
	}
	tr := out.Tracks[0]
	if tr.GetRef().GetId() != testTrackID || tr.GetLink() == "" || tr.GetArtUrl() != "/art/spotify/"+testImageID {
		t.Fatalf("track = %v", tr)
	}
	if _, e := s.Search(t.Context(), auth.Principal{}, "main", &kookboxv1.Search{Query: "x", Source: "youtube"}); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
		t.Fatalf("unknown source: %v", e)
	}
}

func TestSpotifyDeviceFollowsRoomSettings(t *testing.T) {
	f := newSpotifyFixture(t)
	f.link()
	f.enable()
	id, err := f.svc.Device(t.Context(), "main")
	if err != nil || id != "dev-1" {
		t.Fatalf("device %q, %v", id, err)
	}
	f.call("owner", "PUT", "/api/rooms/main/spotify", map[string]any{"enabled": false})
	if _, err := f.svc.Device(t.Context(), "main"); err == nil {
		t.Fatal("device of a disabled room")
	}
}

func TestMuxRoutesSpotify(t *testing.T) {
	hit := http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(http.StatusTeapot) })
	mux, _ := newMux(fstest.MapFS{}, "test", options{spotify: hit})
	for _, path := range []string{"/api/spotify", "/api/spotify/callback", "/api/rooms/main/spotify", "/api/rooms/main/spotify/devices"} {
		w := httptest.NewRecorder()
		mux.ServeHTTP(w, httptest.NewRequest(http.MethodGet, path, nil))
		if w.Code != http.StatusTeapot {
			t.Errorf("%s: %d", path, w.Code)
		}
	}
}

// playOn starts a Spotify track on a Connect player for the main room and waits for it to start.
func (f *spotifyFixture) playOn() (devicePlayer, chan room.PlayerEvent) {
	f.t.Helper()
	id, err := f.svc.Admit(f.t.Context(), f.room, "spotify", testTrackID)
	if err != nil {
		f.t.Fatal(err)
	}
	evs := make(chan room.PlayerEvent, 8)
	p := f.svc.NewPlayer("main", "dev-1", func(ev room.PlayerEvent) { evs <- ev })
	f.t.Cleanup(p.Stop)
	p.Cue(&room.Item{EntryID: "e1", Track: room.Track{ID: id, Source: "spotify"}})
	if ev := waitEvent(f.t, evs); ev.Kind != room.Started {
		f.t.Fatalf("event %+v", ev)
	}
	return p, evs
}

func waitEvent(t *testing.T, evs chan room.PlayerEvent) room.PlayerEvent {
	t.Helper()
	select {
	case ev := <-evs:
		return ev
	case <-time.After(3 * time.Second):
		t.Fatal("no player event")
		return room.PlayerEvent{}
	}
}

func TestSpotifyUnlinkStopsPlaybackFirst(t *testing.T) {
	f := newSpotifyFixture(t)
	f.link()
	f.enable()
	_, evs := f.playOn()
	linkedAtPause := false
	f.dev.mu.Lock()
	f.dev.onPause = func() {
		acct, _ := f.st.GetSpotifyAccount(context.Background())
		linkedAtPause = acct.RefreshToken != nil
	}
	f.dev.mu.Unlock()
	if code, _, _ := f.call("owner", "DELETE", "/api/spotify", nil); code != http.StatusNoContent {
		t.Fatalf("unlink: %d", code)
	}
	if !linkedAtPause {
		t.Fatal("device paused after the credentials were gone, or not at all")
	}
	if ev := waitEvent(t, evs); ev.Kind != room.Ended || ev.Err == nil {
		t.Fatalf("event %+v", ev)
	}
}

func TestSpotifyVenueFlagRevokesPlayback(t *testing.T) {
	f := newSpotifyFixture(t)
	f.link()
	f.enable()
	_, evs := f.playOn()
	if code, _, _ := f.call("host", "PUT", "/api/rooms/main/spotify", map[string]any{"venueUse": true}); code != http.StatusNoContent {
		t.Fatalf("venue: %d", code)
	}
	if ev := waitEvent(t, evs); ev.Kind != room.Ended || !strings.Contains(fmt.Sprint(ev.Err), "venue") {
		t.Fatalf("event %+v", ev)
	}
	if calls := f.dev.calls(); calls[len(calls)-1] != "pause" {
		t.Fatalf("calls %v", calls)
	}
}

func TestSpotifyPlaybackFaultsBlockRequestsUntilReselected(t *testing.T) {
	f := newSpotifyFixture(t)
	f.link()
	f.enable()
	id, err := f.svc.Admit(t.Context(), f.room, "spotify", testTrackID)
	if err != nil {
		t.Fatal(err)
	}
	f.dev.mu.Lock()
	f.dev.playErr = "NO_ACTIVE_DEVICE"
	f.dev.mu.Unlock()
	evs := make(chan room.PlayerEvent, 8)
	p := f.svc.NewPlayer("main", "dev-1", func(ev room.PlayerEvent) { evs <- ev })
	t.Cleanup(p.Stop)
	p.Cue(&room.Item{EntryID: "e1", Track: room.Track{ID: id, Source: "spotify"}})
	if ev := waitEvent(t, evs); ev.Kind != room.Failed || !errors.Is(ev.Err, spotify.ErrNoActiveDevice) {
		t.Fatalf("event %+v", ev)
	}
	_, out, _ := f.call("guest", "GET", "/api/rooms/main/spotify", nil)
	if out["available"] != false || !strings.Contains(fmt.Sprint(out["reason"]), "offline") {
		t.Fatalf("after the fault: %v", out)
	}
	f.enable()
	if _, out, _ := f.call("guest", "GET", "/api/rooms/main/spotify", nil); out["available"] != true {
		t.Fatalf("after reselecting: %v", out)
	}
}

func TestSpotifyQueueSurvivesAnOfflineDevice(t *testing.T) {
	f := newSpotifyFixture(t)
	f.link()
	f.enable()
	f.dev.setOffline(true)
	rs := room.NewSQLStore(f.st)
	var order []*room.Entry
	for i, by := range []string{"guest", "", "guest"} {
		id, err := f.st.UpsertTrack(t.Context(), db.UpsertTrackParams{Source: spotify.ID, SourceRef: importTrackID(i), Title: fmt.Sprint(i), DurationMs: 213560, Now: 1})
		if err != nil {
			t.Fatal(err)
		}
		e := &room.Entry{Track: room.Track{ID: id, Source: spotify.ID}, Kind: room.Filler, RequestedBy: by}
		if by != "" {
			e.Kind = room.Request
		}
		order = append(order, e)
	}
	if err := rs.Commit(t.Context(), f.room, room.Change{Order: order}, time.Now()); err != nil {
		t.Fatal(err)
	}
	queued := func() (ids []int64) {
		entries, _, err := rs.Load(t.Context(), f.room)
		if err != nil {
			t.Fatal(err)
		}
		for _, e := range entries {
			ids = append(ids, e.ID)
		}
		return ids
	}
	before := queued()

	f.svc.devicePoll = 20 * time.Millisecond
	r := room.New(room.Config{ID: f.room, Slug: "main", Store: rs, Players: segmentPlayers(room.TimerPlayers, f.svc, 0),
		Permissions: testPerms{}, Logger: discard(), Upcoming: 2, Remote: newCatalog(f.st, discard(), nil, nil, f.svc), FailureBackoff: 20 * time.Millisecond})
	f.svc.onChange = r.LibraryChanged
	ctx, cancel := context.WithCancel(context.Background())
	go func() { _ = r.Run(ctx) }()
	t.Cleanup(func() {
		cancel()
		<-r.Done()
	})

	reason := func() string {
		_, out, _ := f.call("guest", "GET", "/api/rooms/main/spotify", nil)
		return fmt.Sprint(out["reason"])
	}
	eventually(t, "the offline reason", func() bool { return strings.Contains(reason(), "offline") })
	time.Sleep(200 * time.Millisecond)
	if after := queued(); !slices.Equal(after, before) {
		t.Fatalf("queue %v while offline, want %v", after, before)
	}

	f.dev.setOffline(false)
	eventually(t, "the first song", func() bool {
		f.dev.mu.Lock()
		defer f.dev.mu.Unlock()
		return f.dev.playing && f.dev.uri == spotify.URI(importTrackID(0))
	})
	if got := reason(); got != "<nil>" {
		t.Fatalf("still unavailable: %s", got)
	}
}

func eventually(t *testing.T, what string, ok func() bool) {
	t.Helper()
	for end := time.Now().Add(5 * time.Second); !ok(); time.Sleep(5 * time.Millisecond) {
		if time.Now().After(end) {
			t.Fatalf("timed out waiting for %s", what)
		}
	}
}

func TestSpotifyOffRejectsAdmittedTracks(t *testing.T) {
	var ue *room.UnavailableError
	if err := (spotifyOff{}).Playable(t.Context(), 1, "spotify"); !errors.As(err, &ue) {
		t.Fatalf("Playable = %v", err)
	}
	if err := (spotifyOff{}).Playable(t.Context(), 1, "subsonic"); err != nil {
		t.Fatalf("Playable(subsonic) = %v", err)
	}
	if _, err := (spotifyOff{}).Admit(t.Context(), 1, "spotify", testTrackID); !errors.Is(err, room.ErrGone) {
		t.Fatalf("Admit = %v", err)
	}
}

func TestSpotifyUnlinkKeepsCredentialsWhilePlaybackWontStop(t *testing.T) {
	f := newSpotifyFixture(t)
	f.link()
	f.enable()
	f.playOn()
	f.dev.mu.Lock()
	f.dev.stuck = true
	f.dev.mu.Unlock()
	if code, _, _ := f.call("owner", "DELETE", "/api/spotify", nil); code != http.StatusServiceUnavailable {
		t.Fatalf("unlink: %d", code)
	}
	if acct, _ := f.st.GetSpotifyAccount(t.Context()); acct.RefreshToken == nil {
		t.Fatal("credentials deleted while Spotify still played")
	}
}

func TestSpotifyRelinkStopsPlaybackFirst(t *testing.T) {
	f := newSpotifyFixture(t)
	f.link()
	f.enable()
	_, evs := f.playOn()
	f.link()
	if ev := waitEvent(t, evs); ev.Kind != room.Ended || ev.Err == nil {
		t.Fatalf("event %+v", ev)
	}
}

func TestSpotifyStaleCallbackLeavesPlaybackAlone(t *testing.T) {
	f := newSpotifyFixture(t)
	f.link()
	f.enable()
	_, evs := f.playOn()
	_, _, resp := f.call("owner", "GET", "/api/spotify/callback?code=good&state=stale", nil)
	if resp.Get("Location") != "/?spotify=expired" {
		t.Fatalf("callback: %s", resp.Get("Location"))
	}
	select {
	case ev := <-evs:
		t.Fatalf("stale callback stopped playback: %+v", ev)
	case <-time.After(200 * time.Millisecond):
	}
}

func TestSpotifyRejectedEnableKeepsTheActiveRoom(t *testing.T) {
	f := newSpotifyFixture(t)
	f.link()
	f.enable()
	if code, _, _ := f.call("owner", "PUT", "/api/rooms/other/spotify", map[string]any{"enabled": true}); code != http.StatusConflict {
		t.Fatalf("enable without a device: %d", code)
	}
	if _, err := f.svc.Device(t.Context(), "main"); err != nil {
		t.Fatalf("main lost Spotify: %v", err)
	}
	if code, _, _ := f.call("owner", "PUT", "/api/rooms/other/spotify", map[string]any{"deviceId": "dev-1", "enabled": true}); code != http.StatusNoContent {
		t.Fatalf("move to other: %d", code)
	}
	if _, err := f.svc.Device(t.Context(), "main"); err == nil {
		t.Fatal("main kept Spotify after another room took it")
	}
}

func TestSameHostUsesEffectivePorts(t *testing.T) {
	for _, c := range []struct {
		host, redirect string
		want           bool
	}{
		{"kookbox.example", "https://kookbox.example:443/api/spotify/callback", true},
		{"kookbox.example:443", "https://kookbox.example/api/spotify/callback", true},
		{"127.0.0.1:8080", "http://127.0.0.1:8080/api/spotify/callback", true},
		{"127.0.0.1", "http://127.0.0.1:8080/api/spotify/callback", false},
		{"localhost:8080", "http://127.0.0.1:8080/api/spotify/callback", false},
	} {
		u, _ := url.Parse(c.redirect)
		if got := sameHost(c.host, u); got != c.want {
			t.Errorf("sameHost(%q, %q) = %v", c.host, c.redirect, got)
		}
	}
}

func TestSpotifyTransferKeepsTheRoomWhilePlaybackWontStop(t *testing.T) {
	f := newSpotifyFixture(t)
	f.link()
	f.enable()
	f.playOn()
	f.dev.mu.Lock()
	f.dev.stuck = true
	f.dev.mu.Unlock()
	if code, _, _ := f.call("owner", "PUT", "/api/rooms/other/spotify", map[string]any{"deviceId": "dev-1", "enabled": true}); code != http.StatusServiceUnavailable {
		t.Fatalf("transfer: %d", code)
	}
	rs, err := f.st.GetRoomSpotify(t.Context(), f.room)
	if err != nil || rs.Enabled == 0 {
		t.Fatalf("main after a failed transfer: %+v %v", rs, err)
	}
	code, out, _ := f.call("host", "PUT", "/api/rooms/main/spotify", map[string]any{"venueUse": true})
	if code != http.StatusServiceUnavailable || !strings.Contains(fmt.Sprint(out["error"]), "Saved") {
		t.Fatalf("venue while stuck: %d %v", code, out)
	}
}

func TestSpotifyFillerFollowsWhetherTheRoomCanPlay(t *testing.T) {
	f := newSpotifyFixture(t)
	var changes atomic.Int32
	f.svc.onChange = func() { changes.Add(1) }
	cat := newCatalog(f.st, discard(), local.New(f.st, ""), nil, f.svc)
	if got := cat.Unplayable(t.Context(), f.room); !slices.Equal(got, []string{"spotify"}) {
		t.Fatalf("before setup: %v", got)
	}
	f.link()
	f.enable()
	if got := cat.Unplayable(t.Context(), f.room); len(got) != 0 {
		t.Fatalf("linked and enabled: %v", got)
	}
	if changes.Load() < 2 {
		t.Fatalf("%d change notifications for link and enable", changes.Load())
	}
	before := changes.Load()
	until := time.Now().Add(50 * time.Millisecond)
	acct, err := f.st.GetSpotifyAccount(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	if n, err := f.st.SetSpotifyQuotaUntil(t.Context(), db.SetSpotifyQuotaUntilParams{QuotaUntil: until.UnixMilli(), Generation: acct.Generation - 1}); err != nil || n != 0 {
		t.Fatalf("stale generation wrote the quota stop: %d %v", n, err)
	}
	if got, _ := f.st.GetSpotifyAccount(t.Context()); got.QuotaUntil != acct.QuotaUntil {
		t.Fatalf("stale generation changed quota_until to %d", got.QuotaUntil)
	}
	if n, err := f.st.SetSpotifyQuotaUntil(t.Context(), db.SetSpotifyQuotaUntilParams{QuotaUntil: until.UnixMilli(), Generation: acct.Generation}); err != nil || n != 1 {
		t.Fatalf("current generation: %d %v", n, err)
	}
	f.svc.accountChanged()
	if got := cat.Unplayable(t.Context(), f.room); !slices.Equal(got, []string{"spotify"}) {
		t.Fatalf("resting: %v", got)
	}
	deadline := time.Now().Add(2 * time.Second)
	for changes.Load() < before+2 && time.Now().Before(deadline) {
		time.Sleep(5 * time.Millisecond)
	}
	if changes.Load() < before+2 {
		t.Fatal("rooms weren't told when the quota ended")
	}
	if got := cat.Unplayable(t.Context(), f.room); len(got) != 0 {
		t.Fatalf("after the quota: %v", got)
	}
}
