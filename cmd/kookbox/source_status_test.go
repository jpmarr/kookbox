package main

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/source/spotify"
	"github.com/jpmarr/kookbox/internal/source/subsonic"
)

func subsonicAt(t *testing.T, name, base string) *subsonic.Source {
	t.Helper()
	u, err := url.Parse(base)
	if err != nil {
		t.Fatal(err)
	}
	return subsonic.New(subsonic.Config{Name: name, BaseURL: u, APIKey: "key", Logger: discard()})
}

func getSources(t *testing.T, h http.Handler, user string) (int, []sourceStatusJSON) {
	t.Helper()
	req := httptest.NewRequest(http.MethodGet, "/api/sources", nil)
	if user != "" {
		req.Header.Set("X-User", user)
	}
	w := httptest.NewRecorder()
	h.ServeHTTP(w, req)
	var out struct{ Sources []sourceStatusJSON }
	_ = json.Unmarshal(w.Body.Bytes(), &out)
	return w.Code, out.Sources
}

func TestSourceStatuses(t *testing.T) {
	ok := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		body := `{"subsonic-response":{"status":"ok","version":"1.16.1"}}`
		if r.URL.Path == "/rest/getOpenSubsonicExtensions" {
			body = `{"subsonic-response":{"status":"ok","version":"1.16.1","openSubsonic":true,
				"openSubsonicExtensions":[{"name":"apiKeyAuthentication","versions":[1]},{"name":"formPost","versions":[1]}]}}`
		}
		_, _ = w.Write([]byte(body))
	}))
	t.Cleanup(ok.Close)
	gone := httptest.NewServer(http.NotFoundHandler())
	gone.Close()

	home, down, fresh := subsonicAt(t, "home", ok.URL), subsonicAt(t, "down", gone.URL), subsonicAt(t, "fresh", ok.URL)
	if err := home.Probe(t.Context()); err != nil {
		t.Fatal(err)
	}
	_ = down.Probe(t.Context())

	sp := spotify.Status{}
	h := &sourceStatuses{
		auth: headerAuth{}, roots: []string{"/music", "/more"}, subsonic: []*subsonic.Source{home, down, fresh},
		spotify: func(context.Context) (spotify.Status, error) { return sp, nil }, log: discard(),
	}

	code, got := getSources(t, h, "owner")
	if code != http.StatusOK || len(got) != 5 {
		t.Fatalf("got %d %+v", code, got)
	}
	want := []sourceStatusJSON{
		{ID: "local", Label: "Local files", Status: statusConfigured, Detail: "/music, /more"},
		{ID: "subsonic:home", Label: "home", Status: statusReady, Detail: ok.URL},
		{ID: "subsonic:down", Label: "down", Status: statusUnavailable},
		{ID: "subsonic:fresh", Label: "fresh", Status: statusChecking, Detail: ok.URL},
		{ID: "spotify", Label: "Spotify", Status: statusOff, Detail: "Add a client ID under Spotify account"},
	}
	for i, w := range want {
		g := got[i]
		if w.Detail == "" {
			if g.Detail == "" {
				t.Errorf("%s: want a problem in the detail", g.ID)
			}
			g.Detail = ""
		}
		if g != w {
			t.Errorf("row %d: got %+v, want %+v", i, got[i], w)
		}
	}

	for _, tc := range []struct {
		st     spotify.Status
		status string
		detail string
	}{
		{spotify.Status{Configured: true}, statusUnavailable, "Not linked"},
		{spotify.Status{Configured: true, Linked: true, RelinkNeeded: true}, statusUnavailable, "Needs linking again"},
		{spotify.Status{Configured: true, Linked: true, ExpiresAt: time.Now().Add(-time.Hour)}, statusUnavailable, "Needs linking again"},
		{spotify.Status{Configured: true, Linked: true, QuotaUntil: time.Now().Add(time.Hour)}, statusUnavailable, "Rate-limited by Spotify for now"},
		{spotify.Status{Configured: true, Linked: true, ExpiresAt: time.Now().Add(time.Hour)}, statusReady, ""},
	} {
		if got := spotifyStatus(tc.st); got.Status != tc.status || got.Detail != tc.detail {
			t.Errorf("%+v: got %+v", tc.st, got)
		}
	}

	h.roots, h.subsonic = nil, nil
	_, got = getSources(t, h, "owner")
	if got[0].Status != statusOff || got[0].Detail != "Set KOOKBOX_MUSIC" ||
		got[1] != (sourceStatusJSON{ID: "subsonic", Label: "Subsonic / Navidrome", Status: statusOff, Detail: "Set KOOKBOX_SUBSONIC"}) {
		t.Errorf("nothing configured: %+v", got)
	}

	for user, want := range map[string]int{"": http.StatusUnauthorized, "guest": http.StatusForbidden, "display": http.StatusForbidden} {
		if code, _ := getSources(t, h, user); code != want {
			t.Errorf("user %q: got %d, want %d", user, code, want)
		}
	}
}
