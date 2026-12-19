// Package spotify is the Spotify Connect source: host-only OAuth, the Web API catalogue, and a Connect device player.
package spotify

import (
	"cmp"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"database/sql"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"net/url"
	"slices"
	"strings"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/seal"
	"github.com/jpmarr/kookbox/internal/store/db"
)

const (
	// ID is the source id.
	ID = "spotify"
	// RequiredScopes are the playback scopes a link must hold.
	RequiredScopes = "user-read-playback-state user-modify-playback-state"
	// PlaylistScopes let the host import their own playlists; links without them still play.
	PlaylistScopes = "playlist-read-private playlist-read-collaborative"
	// Scopes are the only scopes Kookbox asks for.
	Scopes = RequiredScopes + " " + PlaylistScopes
	// TermsVersion names the Spotify developer terms the admin acknowledges.
	TermsVersion = "2027-01-07"
	// PolicyURL is shown beside the terms notice.
	PolicyURL = "https://developer.spotify.com/policy"

	refreshLifetime = 180 * 24 * time.Hour
	pendingTTL      = 10 * time.Minute
	tokenSlack      = time.Minute
	refreshTimeout  = 15 * time.Second
	refreshAD       = "spotify:refresh:v1"
	pkceAD          = "spotify:pkce:v1:"
)

// Errors callers map to host-facing states.
var (
	ErrNotLinked       = errors.New("spotify: not linked")
	ErrRelink          = errors.New("spotify: re-link needed")
	ErrQuota           = errors.New("spotify: quota exceeded")
	ErrPremiumRequired = errors.New("spotify: Premium required")
	ErrNoActiveDevice  = errors.New("spotify: no active device")
	ErrLinkExpired     = errors.New("spotify: link attempt expired or unknown")
	ErrScope           = errors.New("spotify: the playback scopes were not granted")
	ErrNotConfigured   = errors.New("spotify: no client ID")
)

// Queries is the persistence the account needs.
type Queries interface {
	GetSpotifyAccount(ctx context.Context) (db.SpotifyAccount, error)
	LinkSpotifyAccount(ctx context.Context, arg db.LinkSpotifyAccountParams) (int64, error)
	StoreSpotifyRefresh(ctx context.Context, arg db.StoreSpotifyRefreshParams) (int64, error)
	MarkSpotifyRelink(ctx context.Context, generation int64) error
	SetSpotifyQuotaUntil(ctx context.Context, arg db.SetSpotifyQuotaUntilParams) (int64, error)
	UnlinkSpotifyAccount(ctx context.Context) (int64, error)
	AckSpotifyTerms(ctx context.Context, termsAck string) error
	InsertSpotifyPending(ctx context.Context, arg db.InsertSpotifyPendingParams) error
	TakeSpotifyPending(ctx context.Context, state string) (db.SpotifyOauthPending, error)
	PruneSpotifyPending(ctx context.Context, before int64) error
	DeleteSpotifyPending(ctx context.Context) error
}

// Config configures the account.
type Config struct {
	// ClientID returns the current client ID, or "" while Spotify isn't set up.
	ClientID    func() string
	RedirectURI string
	Key         seal.Key
	Queries     Queries
	Logger      *slog.Logger
	// Zero values use Spotify's endpoints, http.DefaultTransport and time.Now.
	AccountsURL string
	APIURL      string
	ImageURL    string
	Transport   http.RoundTripper
	Now         func() time.Time
	// LinkGuard, if set, runs install once a consent attempt has been verified, e.g. after stopping playback.
	LinkGuard func(ctx context.Context, install func() error) error
	// OnChange, if set, runs after the account is marked for relinking or starts a quota rest.
	OnChange func()
}

// Account holds the host's link and hands out access tokens.
type Account struct {
	cfg      Config
	http     *http.Client
	log      *slog.Logger
	now      func() time.Time
	minRetry time.Duration

	mu         sync.Mutex
	access     string
	expiry     time.Time
	generation int64
}

// NewAccount returns the account. It does not contact Spotify.
func NewAccount(cfg Config) *Account {
	cfg.AccountsURL = strings.TrimRight(cmp.Or(cfg.AccountsURL, "https://accounts.spotify.com"), "/")
	cfg.APIURL = strings.TrimRight(cmp.Or(cfg.APIURL, "https://api.spotify.com/v1"), "/")
	cfg.ImageURL = strings.TrimRight(cmp.Or(cfg.ImageURL, "https://i.scdn.co/image"), "/")
	log := cfg.Logger
	if log == nil {
		log = slog.New(slog.DiscardHandler)
	}
	now := cfg.Now
	if now == nil {
		now = time.Now
	}
	if cfg.ClientID == nil {
		cfg.ClientID = func() string { return "" }
	}
	tr := cfg.Transport
	if tr == nil {
		tr = http.DefaultTransport
	}
	return &Account{cfg: cfg, http: &http.Client{Transport: tr, Timeout: 15 * time.Second}, log: log, now: now, minRetry: time.Second}
}

// Status is the host-facing link state.
type Status struct {
	Configured   bool
	Linked       bool
	RelinkNeeded bool
	// ExtraScopes lists grants beyond Scopes, which the host should revoke.
	ExtraScopes []string
	// PlaylistsGranted reports a link that may read the host's playlists.
	PlaylistsGranted bool
	ConsentedAt      time.Time
	ExpiresAt        time.Time
	QuotaUntil       time.Time
	TermsAcked       bool
	TermsVersion     string
}

// Status reads the link state.
func (a *Account) Status(ctx context.Context) (Status, error) {
	row, err := a.cfg.Queries.GetSpotifyAccount(ctx)
	if err != nil {
		return Status{}, err
	}
	st := Status{
		Configured:   a.cfg.ClientID() != "",
		Linked:       row.RefreshToken != nil,
		RelinkNeeded: row.RelinkNeeded != 0 || a.otherApp(row),
		TermsAcked:   row.TermsAck == TermsVersion,
		TermsVersion: TermsVersion,
	}
	if st.Linked {
		st.ExtraScopes = extraScopes(row.Scope)
		st.PlaylistsGranted = hasScopes(row.Scope, PlaylistScopes)
	}
	if row.ConsentedAt.Valid {
		st.ConsentedAt = time.UnixMilli(row.ConsentedAt.Int64)
		st.ExpiresAt = st.ConsentedAt.Add(refreshLifetime)
	}
	if row.QuotaUntil > a.now().UnixMilli() {
		st.QuotaUntil = time.UnixMilli(row.QuotaUntil)
	}
	return st, nil
}

// otherApp reports a token issued to a different client ID than the current one.
func (a *Account) otherApp(row db.SpotifyAccount) bool {
	return row.RefreshToken != nil && row.LinkedClientID != "" && row.LinkedClientID != a.cfg.ClientID()
}

// AckTerms records that the host has read the current terms.
func (a *Account) AckTerms(ctx context.Context) error {
	return a.cfg.Queries.AckSpotifyTerms(ctx, TermsVersion)
}

// BeginLink starts a consent attempt bound to one signed-in device and returns the Spotify authorize URL.
func (a *Account) BeginLink(ctx context.Context, userID, deviceID string) (string, error) {
	clientID := a.cfg.ClientID()
	if clientID == "" {
		return "", ErrNotConfigured
	}
	now := a.now()
	if err := a.cfg.Queries.PruneSpotifyPending(ctx, now.Add(-pendingTTL).UnixMilli()); err != nil {
		return "", err
	}
	row, err := a.cfg.Queries.GetSpotifyAccount(ctx)
	if err != nil {
		return "", err
	}
	state := randomString(32)
	verifier := randomString(64)
	sealed, err := a.cfg.Key.Seal([]byte(verifier), pkceAD+state)
	if err != nil {
		return "", err
	}
	if err := a.cfg.Queries.InsertSpotifyPending(ctx, db.InsertSpotifyPendingParams{
		State: state, Verifier: sealed, UserID: userID, DeviceID: deviceID,
		Generation: row.Generation, CreatedAt: now.UnixMilli(),
	}); err != nil {
		return "", err
	}
	sum := sha256.Sum256([]byte(verifier))
	q := url.Values{
		"client_id":             {clientID},
		"response_type":         {"code"},
		"redirect_uri":          {a.cfg.RedirectURI},
		"scope":                 {Scopes},
		"state":                 {state},
		"code_challenge_method": {"S256"},
		"code_challenge":        {base64.RawURLEncoding.EncodeToString(sum[:])},
	}
	return a.cfg.AccountsURL + "/authorize?" + q.Encode(), nil
}

// CompleteLink finishes a consent attempt. The state is consumed whether or not the link succeeds.
func (a *Account) CompleteLink(ctx context.Context, state, code, userID, deviceID string) error {
	clientID := a.cfg.ClientID()
	if clientID == "" {
		return ErrNotConfigured
	}
	p, err := a.cfg.Queries.TakeSpotifyPending(ctx, state)
	if errors.Is(err, sql.ErrNoRows) {
		return ErrLinkExpired
	}
	if err != nil {
		return err
	}
	if p.UserID != userID || p.DeviceID != deviceID || a.now().Sub(time.UnixMilli(p.CreatedAt)) > pendingTTL {
		return ErrLinkExpired
	}
	row, err := a.cfg.Queries.GetSpotifyAccount(ctx)
	if err != nil {
		return err
	}
	if row.Generation != p.Generation {
		return ErrLinkExpired
	}
	verifier, err := a.cfg.Key.Open(p.Verifier, pkceAD+state)
	if err != nil {
		return ErrLinkExpired
	}
	tok, err := a.exchange(ctx, url.Values{
		"grant_type":    {"authorization_code"},
		"code":          {code},
		"redirect_uri":  {a.cfg.RedirectURI},
		"client_id":     {clientID},
		"code_verifier": {string(verifier)},
	})
	if err != nil {
		return err
	}
	if tok.refresh == "" || missingScopes(tok.scope) {
		return ErrScope
	}
	sealed, err := a.cfg.Key.Seal([]byte(tok.refresh), refreshAD)
	if err != nil {
		return err
	}
	install := func() error {
		// Holding mu waits out any refresh of the old link; the new generation then shuts out its stale writes.
		a.mu.Lock()
		defer a.mu.Unlock()
		n, err := a.cfg.Queries.LinkSpotifyAccount(ctx, db.LinkSpotifyAccountParams{
			RefreshToken: sealed, Scope: tok.scope, Generation: p.Generation,
			LinkedBy:       sql.NullString{String: userID, Valid: true},
			ConsentedAt:    sql.NullInt64{Int64: a.now().UnixMilli(), Valid: true},
			LinkedClientID: clientID,
		})
		if err != nil {
			return err
		}
		if n == 0 {
			return ErrLinkExpired
		}
		a.access, a.expiry, a.generation = tok.access, tok.expiry, p.Generation+1
		return nil
	}
	if a.cfg.LinkGuard != nil {
		err = a.cfg.LinkGuard(ctx, install)
	} else {
		err = install()
	}
	if err != nil {
		return err
	}
	if extra := extraScopes(tok.scope); len(extra) > 0 {
		a.log.Warn("spotify granted more scopes than requested; remove access at spotify.com/account/apps or use a dedicated app", "extra", extra)
	}
	return nil
}

// Unlink forgets the host's tokens and invalidates any refresh or consent in flight.
func (a *Account) Unlink(ctx context.Context) error {
	if _, err := a.cfg.Queries.UnlinkSpotifyAccount(ctx); err != nil {
		return err
	}
	a.Forget()
	return a.cfg.Queries.DeleteSpotifyPending(ctx)
}

// Forget drops the cached access token, for callers that unlink in their own transaction.
func (a *Account) Forget() {
	a.mu.Lock()
	a.access, a.expiry = "", time.Time{}
	a.mu.Unlock()
}

func (a *Account) token(ctx context.Context) (string, int64, error) {
	clientID := a.cfg.ClientID()
	if clientID == "" {
		return "", 0, ErrNotConfigured
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	row, err := a.cfg.Queries.GetSpotifyAccount(ctx)
	if err != nil {
		return "", 0, err
	}
	switch {
	case row.RefreshToken == nil:
		a.access = ""
		return "", 0, ErrNotLinked
	case row.RelinkNeeded != 0, a.otherApp(row):
		return "", 0, ErrRelink
	case row.QuotaUntil > a.now().UnixMilli():
		return "", 0, ErrQuota
	}
	if a.access != "" && a.generation == row.Generation && a.expiry.Sub(a.now()) > tokenSlack {
		return a.access, row.Generation, nil
	}
	refresh, err := a.cfg.Key.Open(row.RefreshToken, refreshAD)
	if err != nil {
		a.log.Error("spotify: stored token unreadable (was KOOKBOX_SECRET_KEY or secret.key changed?); link Spotify again", "err", err)
		if err := a.markRelink(ctx, row.Generation); err != nil {
			return "", 0, err
		}
		return "", 0, ErrRelink
	}
	// Spotify may rotate the refresh token, so a caller giving up must not stop the new one being stored.
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), refreshTimeout)
	defer cancel()
	tok, err := a.exchange(ctx, url.Values{
		"grant_type":    {"refresh_token"},
		"refresh_token": {string(refresh)},
		"client_id":     {clientID},
	})
	var te *tokenError
	if errors.As(err, &te) && te.code == "invalid_grant" {
		if err := a.markRelink(ctx, row.Generation); err != nil {
			return "", 0, err
		}
		return "", 0, ErrRelink
	}
	if err != nil {
		return "", 0, err
	}
	if missingScopes(tok.scope) {
		if err := a.markRelink(ctx, row.Generation); err != nil {
			return "", 0, err
		}
		return "", 0, ErrScope
	}
	stored := row.RefreshToken
	if tok.refresh != "" && tok.refresh != string(refresh) {
		if stored, err = a.cfg.Key.Seal([]byte(tok.refresh), refreshAD); err != nil {
			return "", 0, err
		}
	}
	n, err := a.cfg.Queries.StoreSpotifyRefresh(ctx, db.StoreSpotifyRefreshParams{RefreshToken: stored, Scope: tok.scope, LinkedClientID: clientID, Generation: row.Generation})
	if err != nil {
		return "", 0, err
	}
	if n == 0 {
		return "", 0, ErrNotLinked
	}
	if extra := extraScopes(tok.scope); len(extra) > 0 {
		a.log.Warn("spotify refresh returned extra scopes", "extra", extra)
	}
	a.access, a.expiry, a.generation = tok.access, tok.expiry, row.Generation
	return a.access, row.Generation, nil
}

func (a *Account) invalidate(access string) {
	a.mu.Lock()
	if a.access == access {
		a.access = ""
	}
	a.mu.Unlock()
}

func (a *Account) markRelink(ctx context.Context, generation int64) error {
	if err := a.cfg.Queries.MarkSpotifyRelink(ctx, generation); err != nil {
		return err
	}
	a.changed()
	return nil
}

func (a *Account) changed() {
	if a.cfg.OnChange != nil {
		a.cfg.OnChange()
	}
}

func (a *Account) quotaExceeded(ctx context.Context, generation int64) {
	next := a.now().Truncate(time.Hour).Add(time.Hour)
	n, err := a.cfg.Queries.SetSpotifyQuotaUntil(ctx, db.SetSpotifyQuotaUntilParams{QuotaUntil: next.UnixMilli(), Generation: generation})
	switch {
	case err != nil:
		a.log.Warn("spotify: recording the quota stop failed", "err", err)
	case n == 0:
		a.log.Debug("spotify: quota answer for a replaced link ignored")
		return
	default:
		a.changed()
	}
	a.log.Warn("spotify quota exceeded; Spotify is paused until the next hour", "until", next)
}

type grant struct {
	access, refresh, scope string
	expiry                 time.Time
}

type tokenError struct {
	status int
	code   string
}

func (e *tokenError) Error() string {
	return fmt.Sprintf("spotify token endpoint %d: %s", e.status, e.code)
}

func (a *Account) exchange(ctx context.Context, form url.Values) (grant, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, a.cfg.AccountsURL+"/api/token", strings.NewReader(form.Encode()))
	if err != nil {
		return grant{}, err
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	resp, err := a.http.Do(req)
	if err != nil {
		return grant{}, fmt.Errorf("spotify token endpoint: %w", redactURLError(err))
	}
	defer resp.Body.Close()
	var body struct {
		AccessToken  string `json:"access_token"`
		RefreshToken string `json:"refresh_token"`
		ExpiresIn    int    `json:"expires_in"`
		Scope        string `json:"scope"`
		Error        string `json:"error"`
	}
	if err := json.NewDecoder(io.LimitReader(resp.Body, 64<<10)).Decode(&body); err != nil {
		return grant{}, &tokenError{status: resp.StatusCode, code: "unreadable response"}
	}
	if resp.StatusCode != http.StatusOK || body.AccessToken == "" {
		return grant{}, &tokenError{status: resp.StatusCode, code: cmp.Or(safeCode(body.Error), "no access token")}
	}
	return grant{
		access:  body.AccessToken,
		refresh: body.RefreshToken,
		scope:   body.Scope,
		expiry:  a.now().Add(time.Duration(body.ExpiresIn) * time.Second),
	}, nil
}

func missingScopes(granted string) bool { return !hasScopes(granted, RequiredScopes) }

func hasScopes(granted, want string) bool {
	have := strings.Fields(granted)
	for _, s := range strings.Fields(want) {
		if !slices.Contains(have, s) {
			return false
		}
	}
	return true
}

func extraScopes(granted string) []string {
	want := strings.Fields(Scopes)
	var extra []string
	for _, s := range strings.Fields(granted) {
		if !slices.Contains(want, s) {
			extra = append(extra, s)
		}
	}
	slices.Sort(extra)
	return extra
}

func safeCode(s string) string {
	if len(s) > 40 || strings.ContainsFunc(s, func(r rune) bool { return r != '_' && (r < 'a' || r > 'z') }) {
		return "error"
	}
	return s
}

func redactURLError(err error) error {
	var ue *url.Error
	if errors.As(err, &ue) {
		return ue.Err
	}
	return err
}

func randomString(n int) string {
	b := make([]byte, n)
	_, _ = rand.Read(b)
	return base64.RawURLEncoding.EncodeToString(b)
}
