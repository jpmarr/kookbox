package main

import (
	"net/http"
	"net/url"
	"slices"
	"strings"
	"testing"

	"github.com/jpmarr/kookbox/internal/source/local"
	"github.com/jpmarr/kookbox/internal/source/spotify"
)

const (
	appA = "0123456789abcdef0123456789abcdef"
	appB = "fedcba9876543210fedcba9876543210"
)

func storedClientFixture(t *testing.T) *spotifyFixture {
	f := newSpotifyFixture(t)
	f.svc.env.clientID = ""
	return f
}

func (f *spotifyFixture) setClient(id string) {
	f.t.Helper()
	if code, out, _ := f.call("owner", "PUT", "/api/spotify/client", map[string]any{"clientId": id}); code != http.StatusNoContent {
		f.t.Fatalf("set client id %q: %d %v", id, code, out)
	}
}

func TestSpotifyClientIDIsEnteredInTheApp(t *testing.T) {
	f := storedClientFixture(t)
	if _, out, _ := f.call("owner", "GET", "/api/spotify", nil); out["configured"] != false || out["clientId"] != "" || out["clientIdFromEnv"] != false {
		t.Fatalf("unconfigured status: %v", out)
	}
	if _, out, _ := f.call("guest", "GET", "/api/rooms/main/spotify", nil); out["configured"] != false ||
		out["reason"] != "Spotify isn't set up on this server" {
		t.Fatalf("unconfigured room: %v", out)
	}
	f.call("owner", "POST", "/api/spotify/terms", map[string]any{})
	if code, out, _ := f.call("owner", "POST", "/api/spotify/link", map[string]any{}); code != http.StatusConflict || !strings.Contains(out["error"].(string), "client ID") {
		t.Fatalf("link without a client id: %d %v", code, out)
	}

	for _, c := range []struct {
		user string
		body any
		want int
	}{
		{"", map[string]any{"clientId": appA}, http.StatusUnauthorized},
		{"host", map[string]any{"clientId": appA}, http.StatusForbidden},
		{"guest", map[string]any{"clientId": appA}, http.StatusForbidden},
		{"display", map[string]any{"clientId": appA}, http.StatusForbidden},
		{"owner", map[string]any{}, http.StatusBadRequest},
		{"owner", map[string]any{"clientId": nil}, http.StatusBadRequest},
		{"owner", map[string]any{"client_id": ""}, http.StatusBadRequest},
		{"owner", map[string]any{"clientId": "not-an-id"}, http.StatusBadRequest},
	} {
		if code, _, _ := f.call(c.user, "PUT", "/api/spotify/client", c.body); code != c.want {
			t.Errorf("%s %v: %d, want %d", c.user, c.body, code, c.want)
		}
	}

	f.setClient(" " + strings.ToUpper(appA) + " ")
	if _, out, _ := f.call("owner", "GET", "/api/spotify", nil); out["configured"] != true || out["clientId"] != appA {
		t.Fatalf("configured status: %v", out)
	}
	_, out, _ := f.call("owner", "POST", "/api/spotify/link", map[string]any{})
	u, _ := url.Parse(out["url"].(string))
	if got := u.Query().Get("client_id"); got != appA {
		t.Fatalf("authorize client_id = %q", got)
	}
	if _, out, _ := f.call("guest", "GET", "/api/rooms/main/spotify", nil); out["configured"] != true || out["clientId"] != nil {
		t.Fatalf("member room view: %v", out)
	}
}

func TestSpotifyChangingTheClientIDUnlinks(t *testing.T) {
	f := storedClientFixture(t)
	f.setClient(appA)
	f.link()
	f.enable()
	_, evs := f.playOn()
	f.setClient(appA)
	acct, _ := f.st.GetSpotifyAccount(t.Context())
	if acct.RefreshToken == nil || acct.LinkedClientID != appA {
		t.Fatalf("saving the same id must keep the link: %+v", acct)
	}

	f.setClient(appB)
	if ev := waitEvent(t, evs); ev.Err == nil {
		t.Fatalf("playback not stopped: %+v", ev)
	}
	acct, _ = f.st.GetSpotifyAccount(t.Context())
	rs, _ := f.st.GetRoomSpotify(t.Context(), f.room)
	if acct.RefreshToken != nil || acct.ClientID != appB || rs.Enabled != 0 || rs.DeviceID != "" {
		t.Fatalf("after change: account %+v room %+v", acct, rs)
	}

	f.setClient("")
	if _, out, _ := f.call("owner", "GET", "/api/spotify", nil); out["configured"] != false || out["linked"] != false {
		t.Fatalf("cleared: %v", out)
	}
	if err := f.svc.Playable(t.Context(), f.room, spotify.ID); err == nil || err.Error() != errNotSetUp.Error() {
		t.Fatalf("playable when cleared: %v", err)
	}
}

func TestSpotifyConsentStartedOnTheOldAppIsRefused(t *testing.T) {
	f := storedClientFixture(t)
	f.setClient(appA)
	f.call("owner", "POST", "/api/spotify/terms", map[string]any{})
	_, out, _ := f.call("owner", "POST", "/api/spotify/link", map[string]any{})
	u, _ := url.Parse(out["url"].(string))
	f.setClient(appB)
	_, _, resp := f.call("owner", "GET", "/api/spotify/callback?code=good&state="+url.QueryEscape(u.Query().Get("state")), nil)
	if loc := resp.Get("Location"); loc == "/?spotify=linked" {
		t.Fatal("a consent for the old app was installed")
	}
	if acct, _ := f.st.GetSpotifyAccount(t.Context()); acct.RefreshToken != nil {
		t.Fatal("token stored")
	}
}

func TestSpotifyEnvClientIDOverridesTheApp(t *testing.T) {
	f := storedClientFixture(t)
	f.setClient(appA)
	f.link()
	f.svc.env.clientID = appB
	_, out, _ := f.call("owner", "GET", "/api/spotify", nil)
	if out["clientId"] != appB || out["clientIdFromEnv"] != true || out["relinkNeeded"] != true {
		t.Fatalf("env override over a link to another app: %v", out)
	}
	if code, _, _ := f.call("owner", "PUT", "/api/spotify/client", map[string]any{"clientId": ""}); code != http.StatusConflict {
		t.Fatalf("change while env-managed: %d", code)
	}
	f.svc.env.clientID = ""
	if _, out, _ := f.call("owner", "GET", "/api/spotify", nil); out["relinkNeeded"] != false {
		t.Fatalf("back on the linked app: %v", out)
	}
}

func TestSpotifyIsAConfiguredSourceOnlyWithAClientID(t *testing.T) {
	f := storedClientFixture(t)
	cat := newCatalog(f.st, discard(), local.New(f.st, ""), nil, f.svc)
	if slices.Contains(cat.Configured(), spotify.ID) {
		t.Fatalf("unconfigured: %v", cat.Configured())
	}
	f.setClient(appA)
	if !slices.Contains(cat.Configured(), spotify.ID) {
		t.Fatalf("configured: %v", cat.Configured())
	}
}
