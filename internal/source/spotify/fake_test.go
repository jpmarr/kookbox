package spotify

import (
	"context"
	"database/sql"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/seal"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type memQueries struct {
	mu      sync.Mutex
	acct    db.SpotifyAccount
	pending map[string]db.SpotifyOauthPending
}

func newMemQueries() *memQueries {
	return &memQueries{acct: db.SpotifyAccount{ID: 1}, pending: map[string]db.SpotifyOauthPending{}}
}

func (q *memQueries) GetSpotifyAccount(context.Context) (db.SpotifyAccount, error) {
	q.mu.Lock()
	defer q.mu.Unlock()
	return q.acct, nil
}

func (q *memQueries) LinkSpotifyAccount(_ context.Context, p db.LinkSpotifyAccountParams) (int64, error) {
	q.mu.Lock()
	defer q.mu.Unlock()
	if q.acct.Generation != p.Generation {
		return 0, nil
	}
	q.acct.RefreshToken, q.acct.Scope, q.acct.LinkedBy, q.acct.ConsentedAt = p.RefreshToken, p.Scope, p.LinkedBy, p.ConsentedAt
	q.acct.RelinkNeeded, q.acct.QuotaUntil = 0, 0
	return 1, nil
}

func (q *memQueries) StoreSpotifyRefresh(_ context.Context, p db.StoreSpotifyRefreshParams) (int64, error) {
	q.mu.Lock()
	defer q.mu.Unlock()
	if q.acct.Generation != p.Generation || q.acct.RefreshToken == nil {
		return 0, nil
	}
	q.acct.RefreshToken, q.acct.Scope = p.RefreshToken, p.Scope
	return 1, nil
}

func (q *memQueries) MarkSpotifyRelink(_ context.Context, gen int64) error {
	q.mu.Lock()
	defer q.mu.Unlock()
	if q.acct.Generation == gen {
		q.acct.RelinkNeeded = 1
	}
	return nil
}

func (q *memQueries) SetSpotifyQuotaUntil(_ context.Context, until int64) error {
	q.mu.Lock()
	defer q.mu.Unlock()
	q.acct.QuotaUntil = until
	return nil
}

func (q *memQueries) UnlinkSpotifyAccount(context.Context) (int64, error) {
	q.mu.Lock()
	defer q.mu.Unlock()
	q.acct = db.SpotifyAccount{ID: 1, Generation: q.acct.Generation + 1, TermsAck: q.acct.TermsAck}
	return q.acct.Generation, nil
}

func (q *memQueries) AckSpotifyTerms(_ context.Context, v string) error {
	q.mu.Lock()
	defer q.mu.Unlock()
	q.acct.TermsAck = v
	return nil
}

func (q *memQueries) InsertSpotifyPending(_ context.Context, p db.InsertSpotifyPendingParams) error {
	q.mu.Lock()
	defer q.mu.Unlock()
	q.pending[p.State] = db.SpotifyOauthPending(p)
	return nil
}

func (q *memQueries) TakeSpotifyPending(_ context.Context, state string) (db.SpotifyOauthPending, error) {
	q.mu.Lock()
	defer q.mu.Unlock()
	p, ok := q.pending[state]
	if !ok {
		return p, sql.ErrNoRows
	}
	delete(q.pending, state)
	return p, nil
}

func (q *memQueries) PruneSpotifyPending(_ context.Context, before int64) error {
	q.mu.Lock()
	defer q.mu.Unlock()
	for k, p := range q.pending {
		if p.CreatedAt < before {
			delete(q.pending, k)
		}
	}
	return nil
}

func (q *memQueries) DeleteSpotifyPending(context.Context) error {
	q.mu.Lock()
	defer q.mu.Unlock()
	clear(q.pending)
	return nil
}

// fakeSpotify serves the token endpoint and whichever API handlers a test registers.
type fakeSpotify struct {
	t   *testing.T
	srv *httptest.Server

	mu         sync.Mutex
	scope      string
	refreshes  int
	rotate     bool
	grantError string
	refresh    string
	accessN    int
	api        map[string]http.HandlerFunc
	calls      []string
}

func newFakeSpotify(t *testing.T) *fakeSpotify {
	f := &fakeSpotify{t: t, scope: Scopes, refresh: "refresh-1", api: map[string]http.HandlerFunc{}}
	f.srv = httptest.NewServer(http.HandlerFunc(f.serve))
	t.Cleanup(f.srv.Close)
	return f
}

func (f *fakeSpotify) handle(pattern string, h http.HandlerFunc) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.api[pattern] = h
}

func (f *fakeSpotify) callLog() []string {
	f.mu.Lock()
	defer f.mu.Unlock()
	return append([]string(nil), f.calls...)
}

func (f *fakeSpotify) serve(w http.ResponseWriter, r *http.Request) {
	if r.URL.Path == "/accounts/api/token" {
		f.token(w, r)
		return
	}
	f.mu.Lock()
	key := r.Method + " " + strings.TrimPrefix(r.URL.Path, "/v1")
	f.calls = append(f.calls, key)
	h := f.api[key]
	f.mu.Unlock()
	if h == nil {
		http.NotFound(w, r)
		return
	}
	if !strings.HasPrefix(r.Header.Get("Authorization"), "Bearer access-") {
		w.WriteHeader(http.StatusUnauthorized)
		return
	}
	h(w, r)
}

func (f *fakeSpotify) token(w http.ResponseWriter, r *http.Request) {
	_ = r.ParseForm()
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.grantError != "" {
		w.WriteHeader(http.StatusBadRequest)
		_ = json.NewEncoder(w).Encode(map[string]string{"error": f.grantError})
		return
	}
	switch r.Form.Get("grant_type") {
	case "authorization_code":
		if r.Form.Get("code") != "good-code" || r.Form.Get("code_verifier") == "" {
			w.WriteHeader(http.StatusBadRequest)
			_ = json.NewEncoder(w).Encode(map[string]string{"error": "invalid_grant"})
			return
		}
	case "refresh_token":
		if r.Form.Get("refresh_token") != f.refresh {
			w.WriteHeader(http.StatusBadRequest)
			_ = json.NewEncoder(w).Encode(map[string]string{"error": "invalid_grant"})
			return
		}
		f.refreshes++
	}
	f.accessN++
	body := map[string]any{"access_token": "access-" + string(rune('a'+f.accessN)), "expires_in": 3600, "scope": f.scope}
	if r.Form.Get("grant_type") == "authorization_code" || f.rotate {
		if f.rotate {
			f.refresh = f.refresh + "x"
		}
		body["refresh_token"] = f.refresh
	}
	_ = json.NewEncoder(w).Encode(body)
}

type fixture struct {
	f   *fakeSpotify
	q   *memQueries
	a   *Account
	now *time.Time
}

func newFixture(t *testing.T) *fixture {
	t.Helper()
	f := newFakeSpotify(t)
	q := newMemQueries()
	key, err := seal.ParseKey(seal.GenerateKey())
	if err != nil {
		t.Fatal(err)
	}
	now := time.Date(2026, 12, 17, 12, 0, 0, 0, time.UTC)
	fx := &fixture{f: f, q: q, now: &now}
	fx.a = NewAccount(Config{
		ClientID: "client", RedirectURI: "http://127.0.0.1:8080/api/spotify/callback", Key: key, Queries: q,
		AccountsURL: f.srv.URL + "/accounts", APIURL: f.srv.URL + "/v1", ImageURL: f.srv.URL + "/image",
		Now: func() time.Time { return *fx.now },
	})
	fx.a.minRetry = time.Millisecond
	return fx
}

// link runs the consent flow for user u1 on device d1.
func (fx *fixture) link(t *testing.T) {
	t.Helper()
	state := fx.begin(t)
	if err := fx.a.CompleteLink(context.Background(), state, "good-code", "u1", "d1"); err != nil {
		t.Fatal(err)
	}
}

func (fx *fixture) begin(t *testing.T) string {
	t.Helper()
	raw, err := fx.a.BeginLink(context.Background(), "u1", "d1")
	if err != nil {
		t.Fatal(err)
	}
	u, err := url.Parse(raw)
	if err != nil {
		t.Fatal(err)
	}
	return u.Query().Get("state")
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}
