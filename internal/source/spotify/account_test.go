package spotify

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/url"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
)

func TestBeginLinkURL(t *testing.T) {
	fx := newFixture(t)
	raw, err := fx.a.BeginLink(context.Background(), "u1", "d1")
	if err != nil {
		t.Fatal(err)
	}
	u, _ := url.Parse(raw)
	q := u.Query()
	if q.Get("scope") != Scopes || q.Get("code_challenge_method") != "S256" || q.Get("redirect_uri") != "http://127.0.0.1:8080/api/spotify/callback" {
		t.Fatalf("authorize query = %v", q)
	}
	if len(q.Get("state")) < 40 || q.Get("code_challenge") == "" || q.Has("client_secret") {
		t.Fatalf("weak or missing PKCE parameters: %v", q)
	}
	for _, p := range fx.q.pending {
		if bytes.Contains(p.Verifier, []byte(q.Get("code_challenge"))) {
			t.Fatal("pending row holds the challenge")
		}
	}
}

func TestLinkStoresSealedToken(t *testing.T) {
	fx := newFixture(t)
	before := fx.q.acct.Generation
	fx.link(t)
	if bytes.Contains(fx.q.acct.RefreshToken, []byte("refresh-1")) {
		t.Fatal("refresh token stored in plaintext")
	}
	if fx.q.acct.Generation != before+1 || fx.a.generation != fx.q.acct.Generation {
		t.Fatalf("generation %d → %d, cached %d", before, fx.q.acct.Generation, fx.a.generation)
	}
	st, err := fx.a.Status(context.Background())
	if err != nil || !st.Linked || len(st.ExtraScopes) != 0 {
		t.Fatalf("status = %+v, %v", st, err)
	}
	if want := fx.now.Add(180 * 24 * time.Hour); !st.ExpiresAt.Equal(want) {
		t.Fatalf("ExpiresAt = %v, want %v", st.ExpiresAt, want)
	}
}

func TestCompleteLinkRejects(t *testing.T) {
	cases := map[string]func(fx *fixture, state string) error{
		"unknown state": func(fx *fixture, _ string) error {
			return fx.a.CompleteLink(context.Background(), "nope", "good-code", "u1", "d1")
		},
		"other user": func(fx *fixture, s string) error {
			return fx.a.CompleteLink(context.Background(), s, "good-code", "u2", "d1")
		},
		"other device": func(fx *fixture, s string) error {
			return fx.a.CompleteLink(context.Background(), s, "good-code", "u1", "d2")
		},
		"expired": func(fx *fixture, s string) error {
			*fx.now = fx.now.Add(11 * time.Minute)
			return fx.a.CompleteLink(context.Background(), s, "good-code", "u1", "d1")
		},
		"unlinked meanwhile": func(fx *fixture, s string) error {
			if err := fx.a.Unlink(context.Background()); err != nil {
				t.Fatal(err)
			}
			return fx.a.CompleteLink(context.Background(), s, "good-code", "u1", "d1")
		},
	}
	for name, run := range cases {
		t.Run(name, func(t *testing.T) {
			fx := newFixture(t)
			state := fx.begin(t)
			if err := run(fx, state); !errors.Is(err, ErrLinkExpired) {
				t.Fatalf("err = %v, want ErrLinkExpired", err)
			}
			if fx.q.acct.RefreshToken != nil {
				t.Fatal("account linked")
			}
		})
	}
}

func TestStateIsSingleUse(t *testing.T) {
	fx := newFixture(t)
	state := fx.begin(t)
	if err := fx.a.CompleteLink(context.Background(), state, "bad-code", "u1", "d1"); err == nil {
		t.Fatal("bad code accepted")
	}
	if err := fx.a.CompleteLink(context.Background(), state, "good-code", "u1", "d1"); !errors.Is(err, ErrLinkExpired) {
		t.Fatalf("reused state: err = %v", err)
	}
}

func TestScopeChecks(t *testing.T) {
	fx := newFixture(t)
	fx.f.scope = "user-read-playback-state"
	state := fx.begin(t)
	if err := fx.a.CompleteLink(context.Background(), state, "good-code", "u1", "d1"); !errors.Is(err, ErrScope) {
		t.Fatalf("narrow scope: err = %v", err)
	}

	fx = newFixture(t)
	fx.f.scope = Scopes + " streaming user-read-email"
	fx.link(t)
	st, _ := fx.a.Status(context.Background())
	if strings.Join(st.ExtraScopes, " ") != "streaming user-read-email" || !st.PlaylistsGranted {
		t.Fatalf("status = %+v", st)
	}
}

func TestPlaybackOnlyLinkStillWorks(t *testing.T) {
	fx := newFixture(t)
	fx.f.scope = RequiredScopes
	fx.link(t)
	*fx.now = fx.now.Add(time.Hour)
	if _, _, err := fx.a.token(context.Background()); err != nil {
		t.Fatalf("token err = %v", err)
	}
	st, _ := fx.a.Status(context.Background())
	if !st.Linked || st.RelinkNeeded || st.PlaylistsGranted || len(st.ExtraScopes) != 0 {
		t.Fatalf("status = %+v", st)
	}
}

func TestRefresh(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	tok, _, err := fx.a.token(context.Background())
	if err != nil || fx.f.refreshes != 0 {
		t.Fatalf("cached token: %q %v, refreshes %d", tok, err, fx.f.refreshes)
	}
	*fx.now = fx.now.Add(time.Hour)
	fx.f.rotate = true
	if _, _, err := fx.a.token(context.Background()); err != nil || fx.f.refreshes != 1 {
		t.Fatalf("refresh: %v, refreshes %d", err, fx.f.refreshes)
	}
	*fx.now = fx.now.Add(time.Hour)
	if _, _, err := fx.a.token(context.Background()); err != nil || fx.f.refreshes != 2 {
		t.Fatalf("refresh with rotated token: %v, refreshes %d", err, fx.f.refreshes)
	}
}

func TestRefreshKeepsTokenWhenOmitted(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	before := bytes.Clone(fx.q.acct.RefreshToken)
	*fx.now = fx.now.Add(time.Hour)
	if _, _, err := fx.a.token(context.Background()); err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(before, fx.q.acct.RefreshToken) {
		t.Fatal("stored token changed although Spotify did not rotate it")
	}
}

func TestInvalidGrantNeedsRelink(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	*fx.now = fx.now.Add(time.Hour)
	fx.f.grantError = "invalid_grant"
	if _, _, err := fx.a.token(context.Background()); !errors.Is(err, ErrRelink) {
		t.Fatalf("err = %v", err)
	}
	st, _ := fx.a.Status(context.Background())
	if !st.RelinkNeeded {
		t.Fatal("relink not recorded")
	}
}

func TestUnlinkStopsTokens(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	if err := fx.a.Unlink(context.Background()); err != nil {
		t.Fatal(err)
	}
	if _, _, err := fx.a.token(context.Background()); !errors.Is(err, ErrNotLinked) {
		t.Fatalf("err = %v", err)
	}
	if fx.q.acct.RefreshToken != nil || fx.q.acct.LinkedBy.Valid {
		t.Fatal("account data kept after unlink")
	}
}

func TestAPIErrors(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	var limited int
	fx.f.handle("GET /me/player/devices", func(w http.ResponseWriter, _ *http.Request) {
		limited++
		w.Header().Set("Retry-After", "0")
		writeJSON(w, http.StatusTooManyRequests, map[string]any{"error": map[string]any{"status": 429}})
	})
	_, err := fx.a.Devices(context.Background())
	var ae *APIError
	if !errors.As(err, &ae) || ae.Status != 429 || limited != maxRetries+1 {
		t.Fatalf("rate limit: err = %v, attempts %d", err, limited)
	}

	fx.f.handle("PUT /me/player/play", func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusForbidden, map[string]any{"error": map[string]any{"status": 403, "reason": "PREMIUM_REQUIRED"}})
	})
	if err := fx.a.Play(context.Background(), "dev", URI("0123456789abcdefghijkl"), 0); !errors.Is(err, ErrPremiumRequired) {
		t.Fatalf("premium: err = %v", err)
	}

	quota := 0
	fx.f.handle("GET /me/player", func(w http.ResponseWriter, _ *http.Request) {
		quota++
		writeJSON(w, http.StatusTooManyRequests, map[string]any{"error": map[string]any{"status": 429, "reason": "QUOTA_EXCEEDED"}})
	})
	if _, err := fx.a.State(context.Background()); !errors.Is(err, ErrQuota) || quota != 1 {
		t.Fatalf("quota: err = %v, attempts %d", err, quota)
	}
	if _, err := fx.a.Devices(context.Background()); !errors.Is(err, ErrQuota) {
		t.Fatalf("calls continue during the quota stop: %v", err)
	}
	*fx.now = fx.now.Add(time.Hour)
	st, _ := fx.a.Status(context.Background())
	if !st.QuotaUntil.IsZero() {
		t.Fatal("quota stop outlived the hour")
	}
}

func TestQuotaFromReplacedLinkIgnored(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	var changes atomic.Int32
	fx.a.cfg.OnChange = func() { changes.Add(1) }
	arrived, release := make(chan struct{}), make(chan struct{})
	var calls atomic.Int32
	fx.f.handle("GET /me/player", func(w http.ResponseWriter, _ *http.Request) {
		if calls.Add(1) == 1 {
			close(arrived)
			<-release
			writeJSON(w, http.StatusTooManyRequests, map[string]any{"error": map[string]any{"status": 429, "reason": "QUOTA_EXCEEDED"}})
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"is_playing": false})
	})
	done := make(chan error, 1)
	go func() {
		_, err := fx.a.State(context.Background())
		done <- err
	}()
	<-arrived
	fx.link(t)
	close(release)
	if err := <-done; !errors.Is(err, ErrQuota) {
		t.Fatalf("stale call: err = %v", err)
	}
	if st, _ := fx.a.Status(context.Background()); !st.QuotaUntil.IsZero() {
		t.Fatalf("stale quota answer rested the new link until %v", st.QuotaUntil)
	}
	if n := changes.Load(); n != 0 {
		t.Fatalf("%d change notifications for a stale quota answer", n)
	}
	if _, err := fx.a.State(context.Background()); err != nil {
		t.Fatalf("new link blocked: %v", err)
	}
}

func TestUnauthorizedRefreshesOnce(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	calls := 0
	fx.f.handle("GET /me/player/devices", func(w http.ResponseWriter, _ *http.Request) {
		calls++
		if calls == 1 {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"devices": []any{}})
	})
	if _, err := fx.a.Devices(context.Background()); err != nil || calls != 2 || fx.f.refreshes != 1 {
		t.Fatalf("err = %v, calls %d, refreshes %d", err, calls, fx.f.refreshes)
	}
}

func TestUnreadableTokenNeedsRelink(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	fx.q.acct.RefreshToken = []byte("not sealed with this key")
	*fx.now = fx.now.Add(time.Hour)
	if _, _, err := fx.a.token(context.Background()); !errors.Is(err, ErrRelink) {
		t.Fatalf("token err = %v", err)
	}
	if st, _ := fx.a.Status(context.Background()); !st.RelinkNeeded {
		t.Fatal("not marked for re-link")
	}
}

func TestRotatedTokenIsStoredWhenTheCallerGivesUp(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	before := string(fx.q.acct.RefreshToken)
	*fx.now = fx.now.Add(time.Hour)
	fx.f.rotate = true
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, _, err := fx.a.token(ctx); err != nil {
		t.Fatalf("token err = %v", err)
	}
	if string(fx.q.acct.RefreshToken) == before {
		t.Fatal("rotated refresh token not stored")
	}
}

func TestLostScopesNeedRelink(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	*fx.now = fx.now.Add(time.Hour)
	fx.f.scope = "user-read-playback-state"
	if _, _, err := fx.a.token(context.Background()); !errors.Is(err, ErrScope) {
		t.Fatalf("token err = %v", err)
	}
	if st, _ := fx.a.Status(context.Background()); !st.RelinkNeeded {
		t.Fatal("not marked for re-link")
	}
}

func TestSupersededLinkAttemptIsRefused(t *testing.T) {
	fx := newFixture(t)
	first, second := fx.begin(t), fx.begin(t)
	if err := fx.a.CompleteLink(context.Background(), first, "good-code", "u1", "d1"); err != nil {
		t.Fatal(err)
	}
	guarded := false
	fx.a.cfg.LinkGuard = func(_ context.Context, install func() error) error {
		guarded = true
		return install()
	}
	if err := fx.a.CompleteLink(context.Background(), second, "good-code", "u1", "d1"); !errors.Is(err, ErrLinkExpired) || guarded {
		t.Fatalf("second attempt: err %v, guard ran %v", err, guarded)
	}
}

func TestRateLimitLongerThanTheCallReturnsItsWait(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	var calls int
	fx.f.handle("GET /me/player", func(w http.ResponseWriter, _ *http.Request) {
		calls++
		w.Header().Set("Retry-After", "120")
		writeJSON(w, http.StatusTooManyRequests, map[string]any{"error": map[string]any{"status": 429}})
	})
	ctx, cancel := context.WithTimeout(context.Background(), time.Second)
	defer cancel()
	_, err := fx.a.State(ctx)
	var ae *APIError
	if !errors.As(err, &ae) || ae.Status != 429 || ae.RetryAfter != 120*time.Second || calls != 1 {
		t.Fatalf("err = %v, attempts %d", err, calls)
	}
}

func TestPlayerCallsToAMissingDevice(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	for _, path := range []string{"play", "pause", "repeat", "volume"} {
		fx.f.handle("PUT /me/player/"+path, func(w http.ResponseWriter, _ *http.Request) {
			writeJSON(w, http.StatusNotFound, map[string]any{"error": map[string]any{"status": 404, "message": "Device not found"}})
		})
	}
	ctx := context.Background()
	for name, err := range map[string]error{
		"play":   fx.a.Play(ctx, "dev", URI("0123456789abcdefghijkl"), 0),
		"resume": fx.a.Resume(ctx, "dev"),
		"pause":  fx.a.Pause(ctx, "dev"),
		"repeat": fx.a.RepeatOff(ctx, "dev"),
		"volume": fx.a.SetVolume(ctx, "dev", 50),
	} {
		if !errors.Is(err, ErrNoActiveDevice) || errors.Is(err, source.ErrNotFound) || !strings.Contains(err.Error(), "Device not found") {
			t.Errorf("%s: err = %v", name, err)
		}
	}
}

func TestPlaySendsAPositionOnlyPartWayThrough(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	var body map[string]any
	fx.f.handle("PUT /me/player/play", func(w http.ResponseWriter, r *http.Request) {
		body = nil
		_ = json.NewDecoder(r.Body).Decode(&body)
		w.WriteHeader(http.StatusNoContent)
	})
	for from, want := range map[time.Duration]any{0: nil, 90 * time.Second: 90000.0} {
		if err := fx.a.Play(t.Context(), "dev", URI("0123456789abcdefghijkl"), from); err != nil {
			t.Fatal(err)
		}
		if body["position_ms"] != want {
			t.Errorf("from %v: sent %v", from, body)
		}
	}
}
