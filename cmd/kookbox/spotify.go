package main

import (
	"cmp"
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"mime"
	"net/http"
	"net/url"
	"regexp"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/spotify"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type spotifyAuth interface {
	Authenticate(w http.ResponseWriter, r *http.Request) (auth.Principal, error)
	RoomID(ctx context.Context, slug string) (int64, error)
}

type spotifyService struct {
	env *spotifyEnv
	*spotify.Source
	acct       *spotify.Account
	st         *store.Store
	auth       spotifyAuth
	perms      func(roomID int64) rules.Permissions
	log        *slog.Logger
	timings    spotify.Timings
	stopWithin time.Duration
	stored     atomic.Pointer[string]

	// held refuses every start while the account's credentials change.
	held    atomic.Bool
	holding sync.Mutex
	mu      sync.Mutex
	players map[*spotifyPlayer]struct{}
	// faults holds playback failures by device id until the device plays, comes back online or is saved again.
	faults map[string]*room.UnavailableError
	// devicePoll is how often an offline device is looked for.
	devicePoll time.Duration
	quota      *time.Timer
	onChange   func()
	imports    *playlistImporter
}

// spotifyPlayer is a Connect player the service can recheck when room settings change.
type spotifyPlayer struct {
	*spotify.ConnectPlayer
	s       *spotifyService
	allowed func(ctx context.Context) error
}

func (p *spotifyPlayer) Stop() {
	p.s.mu.Lock()
	delete(p.s.players, p)
	p.s.mu.Unlock()
	p.ConnectPlayer.Stop()
}

var (
	_ spotifyRemote = spotifyOff{}
	_ spotifyRemote = (*spotifyService)(nil)
	_ deviceRouter  = (*spotifyService)(nil)
)

func newSpotifyService(ctx context.Context, cfg *spotifyEnv, st *store.Store, authn spotifyAuth, perms func(int64) rules.Permissions, logger *slog.Logger, onChange func()) (*spotifyService, error) {
	row, err := st.GetSpotifyAccount(ctx)
	if err != nil {
		return nil, err
	}
	s := &spotifyService{env: cfg, st: st, auth: authn, perms: perms, log: logger,
		players: map[*spotifyPlayer]struct{}{}, faults: map[string]*room.UnavailableError{}, devicePoll: 15 * time.Second, stopWithin: 8 * time.Second, onChange: onChange}
	s.stored.Store(&row.ClientID)
	s.acct = spotify.NewAccount(spotify.Config{
		ClientID: s.clientID, RedirectURI: cfg.redirect.String(), Key: cfg.key, Queries: st.Queries, Logger: logger,
		AccountsURL: cfg.accountsURL, APIURL: cfg.apiURL, ImageURL: cfg.imageURL, Transport: cfg.transport, LinkGuard: s.withPlaybackStopped,
		OnChange: s.accountChanged,
	})
	s.Source = spotify.NewSource(s.acct)
	s.imports = newPlaylistImporter(st, logger, s.changed)
	if until := time.UnixMilli(row.QuotaUntil); until.After(time.Now()) {
		s.wakeAt(until)
	}
	return s, nil
}

func (s *spotifyService) changed() {
	if s.onChange != nil {
		s.onChange()
	}
}

func (s *spotifyService) accountChanged() {
	if st, err := s.acct.Status(context.Background()); err == nil && !st.QuotaUntil.IsZero() {
		s.wakeAt(st.QuotaUntil)
	}
	s.changed()
}

func (s *spotifyService) wakeAt(until time.Time) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.quota != nil {
		s.quota.Stop()
	}
	s.quota = time.AfterFunc(time.Until(until), s.changed)
}

func (s *spotifyService) clientID() string {
	return cmp.Or(s.env.clientID, *s.stored.Load())
}

func (s *spotifyService) Admit(ctx context.Context, roomID int64, src, id string) (int64, error) {
	if src != spotify.ID || !spotify.ValidTrackID(id) {
		return 0, room.ErrGone
	}
	if err := s.Playable(ctx, roomID, src); err != nil {
		return 0, err
	}
	t, err := s.Resolve(ctx, source.TrackRef{Source: spotify.ID, ID: id})
	if errors.Is(err, source.ErrNotFound) {
		return 0, room.ErrGone
	}
	if err != nil {
		return 0, s.unavailable(err)
	}
	return admitPending(ctx, s.st, t)
}

func (s *spotifyService) Playable(ctx context.Context, roomID int64, src string) error {
	if src != spotify.ID {
		return nil
	}
	_, err := s.roomDevice(ctx, roomID)
	return err
}

func (s *spotifyService) roomDevice(ctx context.Context, roomID int64) (string, error) {
	if s.held.Load() {
		return "", &room.UnavailableError{Reason: "the host is changing the Spotify link"}
	}
	if s.clientID() == "" {
		return "", errNotSetUp
	}
	rs, err := s.st.GetRoomSpotify(ctx, roomID)
	switch {
	case errors.Is(err, sql.ErrNoRows), err == nil && (rs.Enabled == 0 || rs.DeviceID == ""):
		return "", &room.UnavailableError{Reason: "Spotify isn't set up in this room"}
	case err != nil:
		return "", err
	case rs.VenueUse != 0:
		return "", &room.UnavailableError{Reason: "Spotify is off in this room because it is marked for venue or commercial use"}
	}
	st, err := s.acct.Status(ctx)
	if err != nil {
		return "", err
	}
	switch {
	case !st.Linked:
		return "", &room.UnavailableError{Reason: "the host hasn't linked Spotify"}
	case st.RelinkNeeded:
		return "", &room.UnavailableError{Reason: "the host needs to link Spotify again"}
	case !st.QuotaUntil.IsZero():
		return "", &room.UnavailableError{Reason: "Spotify is resting until " + st.QuotaUntil.Format("15:04")}
	}
	s.mu.Lock()
	fault := s.faults[rs.DeviceID]
	s.mu.Unlock()
	if fault != nil {
		return "", fault
	}
	return rs.DeviceID, nil
}

func (s *spotifyService) unavailable(err error) error {
	reasons := map[error]string{
		spotify.ErrNotLinked:       "the host hasn't linked Spotify",
		spotify.ErrRelink:          "the host needs to link Spotify again",
		spotify.ErrQuota:           "Spotify is resting for the rest of the hour",
		spotify.ErrPremiumRequired: "the host's Spotify account needs Premium",
		spotify.ErrNoActiveDevice:  "the room's Spotify device is offline",
		spotify.ErrScope:           "the host needs to link Spotify again",
		spotify.ErrNotConfigured:   errNotSetUp.Reason,
	}
	for e, reason := range reasons {
		if errors.Is(err, e) {
			return &room.UnavailableError{Reason: reason}
		}
	}
	s.log.Warn("spotify call failed", "err", err)
	return &room.UnavailableError{Reason: "Spotify isn't answering right now"}
}

func (s *spotifyService) roomID(ctx context.Context, slug string) (int64, error) {
	return s.auth.RoomID(ctx, slug)
}

var errNotSetUp = &room.UnavailableError{Reason: "Spotify isn't set up on this server"}

// spotifyOff stands in when there is no Spotify service, so tracks admitted earlier can't be requested.
type spotifyOff struct{}

func (spotifyOff) Admit(context.Context, int64, string, string) (int64, error) {
	return 0, room.ErrGone
}

func (spotifyOff) Playable(_ context.Context, _ int64, src string) error {
	if src == spotify.ID {
		return errNotSetUp
	}
	return nil
}

func (s *spotifyService) Owns(src string) bool { return src == spotify.ID }

func (s *spotifyService) Device(ctx context.Context, slug string) (string, error) {
	id, err := s.auth.RoomID(ctx, slug)
	if err != nil {
		return "", err
	}
	return s.roomDevice(ctx, id)
}

func (s *spotifyService) NewPlayer(slug, deviceID string, emit func(room.PlayerEvent)) devicePlayer {
	p := &spotifyPlayer{s: s, allowed: func(ctx context.Context) error {
		id, err := s.Device(ctx, slug)
		if err == nil && id != deviceID {
			err = &room.UnavailableError{Reason: "the room's Spotify device changed"}
		}
		return err
	}}
	p.ConnectPlayer = spotify.NewConnectPlayer(spotify.PlayerConfig{
		Remote: s.acct, DeviceID: deviceID, TrackID: s.trackID, Allowed: p.allowed,
		Emit: func(ev room.PlayerEvent) {
			emit(s.notePlayback(deviceID, ev))
		},
		Logger: s.log.With("room", slug), Timings: s.timings,
	})
	s.mu.Lock()
	s.players[p] = struct{}{}
	s.mu.Unlock()
	return p
}

// notePlayback records failures the host must fix on the device or account, so requests stop until then.
// It returns the event with the failure explained to the room.
func (s *spotifyService) notePlayback(deviceID string, ev room.PlayerEvent) room.PlayerEvent {
	var fault *room.UnavailableError
	switch {
	case ev.Kind == room.Started:
	case errors.Is(ev.Err, spotify.ErrNoActiveDevice):
		fault = &room.UnavailableError{Offline: true,
			Reason: "the room's Spotify device is offline: open Spotify on it. If it doesn't come back, choose it again in the Spotify settings"}
	case errors.Is(ev.Err, spotify.ErrPremiumRequired):
		fault = &room.UnavailableError{Reason: "the host's Spotify account needs Premium"}
	default:
		return ev
	}
	s.mu.Lock()
	was := s.faults[deviceID]
	if fault == nil {
		delete(s.faults, deviceID)
	} else {
		s.faults[deviceID] = fault
	}
	s.mu.Unlock()
	if (was == nil) != (fault == nil) || was != nil && was.Reason != fault.Reason {
		s.changed()
	}
	if fault == nil {
		return ev
	}
	if fault.Offline {
		s.awaitDevice(deviceID, fault)
	}
	ev.Err = errors.Join(ev.Err, fault)
	return ev
}

// awaitDevice clears fault once Spotify lists the device again.
func (s *spotifyService) awaitDevice(deviceID string, fault *room.UnavailableError) {
	time.AfterFunc(s.devicePoll, func() {
		current := func() bool { return s.faults[deviceID] == fault }
		s.mu.Lock()
		waiting := current()
		s.mu.Unlock()
		if !waiting {
			return
		}
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		devs, err := s.acct.Devices(ctx)
		if err != nil || !slices.ContainsFunc(devs, func(d spotify.Device) bool { return d.ID == deviceID }) {
			s.awaitDevice(deviceID, fault)
			return
		}
		s.mu.Lock()
		back := current()
		if back {
			delete(s.faults, deviceID)
		}
		s.mu.Unlock()
		if back {
			s.log.Info("spotify device is back online")
			s.changed()
		}
	})
}

var errStillPlaying = errors.New("spotify playback did not stop")

// recheck makes every Connect player stop what its room may no longer play, and waits until they have.
func (s *spotifyService) recheck(ctx context.Context, within time.Duration) error {
	ctx, cancel := context.WithTimeout(ctx, within)
	defer cancel()
	s.mu.Lock()
	players := make([]*spotifyPlayer, 0, len(s.players))
	for p := range s.players {
		players = append(players, p)
	}
	s.mu.Unlock()
	var done []<-chan struct{}
	for _, p := range players {
		// Players still allowed are left alone, so a busy one can't hold up an unrelated change.
		if p.allowed(ctx) != nil {
			done = append(done, p.Recheck())
		}
	}
	for _, d := range done {
		select {
		case <-d:
		case <-ctx.Done():
			return errStillPlaying
		}
	}
	return nil
}

// withPlaybackStopped stops all Spotify playback and refuses new starts while f changes the credentials.
func (s *spotifyService) withPlaybackStopped(ctx context.Context, f func() error) error {
	s.holding.Lock()
	defer s.holding.Unlock()
	defer s.changed()
	s.held.Store(true)
	defer s.held.Store(false)
	s.changed()
	if err := s.recheck(ctx, s.stopWithin); err != nil {
		return err
	}
	s.imports.stop()
	return f()
}

func (s *spotifyService) trackID(ctx context.Context, t room.Track) (string, error) {
	v, err := s.st.GetTrackView(ctx, t.ID)
	if err != nil {
		return "", err
	}
	if v.Source != spotify.ID || v.RemovedAt.Valid {
		return "", source.ErrNotFound
	}
	return v.SourceRef, nil
}

func nullInt(n int) sql.NullInt64 { return sql.NullInt64{Int64: int64(n), Valid: n > 0} }

func (s *spotifyService) handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /api/spotify", s.owner(s.serveStatus))
	mux.HandleFunc("POST /api/spotify/link", s.owner(s.serveLink))
	mux.HandleFunc("POST /api/spotify/terms", s.owner(s.serveTerms))
	mux.HandleFunc("DELETE /api/spotify", s.owner(s.serveUnlink))
	mux.HandleFunc("PUT /api/spotify/client", s.owner(s.serveClient))
	mux.HandleFunc("GET /api/spotify/playlists", s.owner(s.servePlaylists))
	mux.HandleFunc("POST /api/spotify/imports", s.owner(s.serveImport))
	mux.HandleFunc("GET /api/spotify/imports/current", s.owner(s.serveImportStatus))
	mux.HandleFunc("DELETE /api/spotify/imports/current", s.owner(s.serveImportCancel))
	mux.HandleFunc("GET "+spotifyCallbackPath, s.serveCallback)
	mux.HandleFunc("GET /api/rooms/{room}/spotify", s.inRoom(s.serveRoom))
	mux.HandleFunc("GET /api/rooms/{room}/spotify/devices", s.inRoom(s.serveDevices))
	mux.HandleFunc("PUT /api/rooms/{room}/spotify", s.inRoom(s.serveSetRoom))
	return http.NewCrossOriginProtection().Handler(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		if (r.Method == http.MethodPost || r.Method == http.MethodPut) && !isJSONRequest(r) {
			writeAPIError(w, http.StatusUnsupportedMediaType, "send JSON")
			return
		}
		mux.ServeHTTP(w, r)
	}))
}

// sameHost reports whether a request's Host names the redirect URI's host, default ports included.
func sameHost(host string, u *url.URL) bool {
	def := "80"
	if u.Scheme == "https" {
		def = "443"
	}
	r := url.URL{Host: host}
	return strings.EqualFold(r.Hostname(), u.Hostname()) && cmp.Or(r.Port(), def) == cmp.Or(u.Port(), def)
}

// handBack is the http://localhost public URL a loopback callback returns the browser to, if there is one.
func (s *spotifyService) handBack() *url.URL {
	p := s.env.public
	if p != nil && p.Scheme == "http" && strings.EqualFold(p.Hostname(), "localhost") && isLoopbackIP(s.env.redirect.Hostname()) {
		return p
	}
	return nil
}

func (s *spotifyService) linkFrom() *url.URL {
	return cmp.Or(s.handBack(), s.env.redirect)
}

func (s *spotifyService) linkHere(host string) bool {
	return sameHost(host, s.linkFrom())
}

func isJSONRequest(r *http.Request) bool {
	mt, _, _ := mime.ParseMediaType(r.Header.Get("Content-Type"))
	return mt == "application/json"
}

func writeAPI(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

func writeAPIError(w http.ResponseWriter, status int, msg string) {
	writeAPI(w, status, map[string]string{"error": msg})
}

func (s *spotifyService) principal(w http.ResponseWriter, r *http.Request) (auth.Principal, bool) {
	return apiPrincipal(s.auth, w, r)
}

func (s *spotifyService) owner(h func(http.ResponseWriter, *http.Request, auth.Principal)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		p, ok := s.principal(w, r)
		if !ok {
			return
		}
		if !p.ServerOwner {
			writeAPIError(w, http.StatusForbidden, "only the server owner can manage Spotify")
			return
		}
		h(w, r, p)
	}
}

func (s *spotifyService) inRoom(h func(http.ResponseWriter, *http.Request, auth.Principal, int64)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		p, ok := s.principal(w, r)
		if !ok {
			return
		}
		id, err := s.auth.RoomID(r.Context(), r.PathValue("room"))
		if err != nil || !p.ServerOwner && !s.perms(id).Allows(p.UserID, rules.Join) {
			writeAPIError(w, http.StatusNotFound, "not found")
			return
		}
		h(w, r, p, id)
	}
}

type spotifyStatusJSON struct {
	Configured       bool     `json:"configured"`
	ClientID         string   `json:"clientId"`
	ClientIDFromEnv  bool     `json:"clientIdFromEnv"`
	Linked           bool     `json:"linked"`
	RelinkNeeded     bool     `json:"relinkNeeded"`
	ExtraScopes      []string `json:"extraScopes"`
	ConsentedAt      *int64   `json:"consentedAt"`
	ExpiresAt        *int64   `json:"expiresAt"`
	QuotaUntil       *int64   `json:"quotaUntil"`
	TermsAcked       bool     `json:"termsAcked"`
	TermsVersion     string   `json:"termsVersion"`
	PolicyURL        string   `json:"policyUrl"`
	PlaylistsGranted bool     `json:"playlistsGranted"`
	RedirectURI      string   `json:"redirectUri"`
	LinkHere         bool     `json:"linkHere"`
	LinkFrom         string   `json:"linkFrom"`
}

func origin(u *url.URL) string {
	return u.Scheme + "://" + u.Host
}

func millis(t time.Time) *int64 {
	if t.IsZero() {
		return nil
	}
	ms := t.UnixMilli()
	return &ms
}

func (s *spotifyService) serveStatus(w http.ResponseWriter, r *http.Request, _ auth.Principal) {
	st, err := s.acct.Status(r.Context())
	if err != nil {
		s.log.Error("spotify status", "err", err)
		writeAPIError(w, http.StatusInternalServerError, "something went wrong")
		return
	}
	writeAPI(w, http.StatusOK, spotifyStatusJSON{
		Configured: st.Configured, ClientID: s.clientID(), ClientIDFromEnv: s.env.clientID != "",
		Linked: st.Linked, RelinkNeeded: st.RelinkNeeded, ExtraScopes: append([]string{}, st.ExtraScopes...),
		ConsentedAt: millis(st.ConsentedAt), ExpiresAt: millis(st.ExpiresAt), QuotaUntil: millis(st.QuotaUntil),
		TermsAcked: st.TermsAcked, TermsVersion: st.TermsVersion, PolicyURL: spotify.PolicyURL, PlaylistsGranted: st.PlaylistsGranted,
		RedirectURI: s.env.redirect.String(), LinkHere: s.linkHere(r.Host), LinkFrom: origin(s.linkFrom()),
	})
}

func (s *spotifyService) serveLink(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	if !s.linkHere(r.Host) {
		writeAPIError(w, http.StatusConflict, fmt.Sprintf("open Kookbox at %s to link Spotify", origin(s.linkFrom())))
		return
	}
	// A client ID change bumps the generation under holding, so no attempt can start on the old app after it.
	s.holding.Lock()
	defer s.holding.Unlock()
	st, err := s.acct.Status(r.Context())
	switch {
	case err == nil && !st.Configured:
		writeAPIError(w, http.StatusConflict, "enter a Spotify client ID first")
		return
	case err == nil && !st.TermsAcked:
		writeAPIError(w, http.StatusConflict, "acknowledge the Spotify terms first")
		return
	}
	link := ""
	if err == nil {
		link, err = s.acct.BeginLink(r.Context(), p.UserID, p.DeviceID)
	}
	if err != nil {
		s.log.Error("spotify link", "err", err)
		writeAPIError(w, http.StatusInternalServerError, "something went wrong")
		return
	}
	writeAPI(w, http.StatusOK, map[string]string{"url": link})
}

func (s *spotifyService) serveCallback(w http.ResponseWriter, r *http.Request) {
	if back := s.handBack(); back != nil && !sameHost(r.Host, back) {
		// Spotify only returns to a loopback IP over http, but the link was started, and its session lives, on localhost.
		http.Redirect(w, r, origin(back)+spotifyCallbackPath+"?"+r.URL.RawQuery, http.StatusSeeOther)
		return
	}
	p, err := s.auth.Authenticate(w, r)
	q := r.URL.Query()
	r.URL.RawQuery = ""
	state, code := q.Get("state"), q.Get("code")
	result := "failed"
	if err == nil && p.ServerOwner && p.Display == 0 && state != "" && code != "" && q.Get("error") == "" {
		err := s.acct.CompleteLink(r.Context(), state, code, p.UserID, p.DeviceID)
		switch {
		case err == nil:
			result = "linked"
			s.log.Info("spotify linked", "user", p.UserID)
		case errors.Is(err, spotify.ErrLinkExpired):
			result = "expired"
		case errors.Is(err, spotify.ErrScope):
			result = "scope"
		default:
			s.log.Warn("spotify link failed", "err", err)
		}
	} else if q.Get("error") == "access_denied" {
		result = "denied"
	}
	http.Redirect(w, r, "/?spotify="+result, http.StatusSeeOther)
}

func (s *spotifyService) serveTerms(w http.ResponseWriter, r *http.Request, _ auth.Principal) {
	if err := s.acct.AckTerms(r.Context()); err != nil {
		writeAPIError(w, http.StatusInternalServerError, "something went wrong")
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *spotifyService) serveUnlink(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	err := s.withPlaybackStopped(r.Context(), func() error {
		return s.unlinkAll(r.Context(), nil)
	})
	switch {
	case errors.Is(err, errStillPlaying):
		writeAPIError(w, http.StatusServiceUnavailable, "Spotify playback couldn't be stopped, so it is still linked; try again")
		return
	case err != nil:
		s.log.Error("spotify unlink", "err", err)
		writeAPIError(w, http.StatusInternalServerError, "something went wrong")
		return
	}
	s.mu.Lock()
	clear(s.faults)
	s.mu.Unlock()
	s.log.Info("spotify unlinked", "user", p.UserID)
	w.WriteHeader(http.StatusNoContent)
}

// unlinkAll forgets the token, consent attempts and every room's device, in one transaction with also.
func (s *spotifyService) unlinkAll(ctx context.Context, also func(q *db.Queries) error) error {
	err := s.st.InTx(ctx, func(q *db.Queries) error {
		if _, err := q.UnlinkSpotifyAccount(ctx); err != nil {
			return err
		}
		if err := q.DeleteSpotifyPending(ctx); err != nil {
			return err
		}
		if err := q.ClearRoomSpotifyDevices(ctx); err != nil {
			return err
		}
		if also != nil {
			return also(q)
		}
		return nil
	})
	if err == nil {
		s.acct.Forget()
	}
	return err
}

var spotifyClientIDPattern = regexp.MustCompile(`^[0-9a-f]{32}$`)

func (s *spotifyService) serveClient(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	if s.env.clientID != "" {
		writeAPIError(w, http.StatusConflict, "the client ID is set by KOOKBOX_SPOTIFY_CLIENT_ID on the server")
		return
	}
	var in struct {
		ClientID *string `json:"clientId"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 4<<10)).Decode(&in); err != nil || in.ClientID == nil {
		writeAPIError(w, http.StatusBadRequest, "invalid request")
		return
	}
	id := strings.ToLower(strings.TrimSpace(*in.ClientID))
	if id != "" && !spotifyClientIDPattern.MatchString(id) {
		writeAPIError(w, http.StatusBadRequest, "a Spotify client ID is 32 letters and digits, from your app's page at developer.spotify.com")
		return
	}
	if id == *s.stored.Load() {
		w.WriteHeader(http.StatusNoContent)
		return
	}
	err := s.withPlaybackStopped(r.Context(), func() error {
		if id == *s.stored.Load() {
			return nil
		}
		if err := s.unlinkAll(r.Context(), func(q *db.Queries) error { return q.SetSpotifyClientID(r.Context(), id) }); err != nil {
			return err
		}
		s.stored.Store(&id)
		return nil
	})
	switch {
	case errors.Is(err, errStillPlaying):
		writeAPIError(w, http.StatusServiceUnavailable, "Spotify playback couldn't be stopped, so the client ID is unchanged; try again")
		return
	case err != nil:
		s.log.Error("spotify client id", "err", err)
		writeAPIError(w, http.StatusInternalServerError, "something went wrong")
		return
	}
	s.mu.Lock()
	clear(s.faults)
	s.mu.Unlock()
	s.log.Info("spotify client id changed", "user", p.UserID, "configured", id != "")
	w.WriteHeader(http.StatusNoContent)
}

type roomSpotifyJSON struct {
	Configured bool    `json:"configured"`
	Available  bool    `json:"available"`
	Reason     string  `json:"reason,omitempty"`
	CanManage  bool    `json:"canManage"`
	VenueUse   bool    `json:"venueUse"`
	Enabled    *bool   `json:"enabled,omitempty"`
	DeviceID   *string `json:"deviceId,omitempty"`
	DeviceName *string `json:"deviceName,omitempty"`
}

func (s *spotifyService) serveRoom(w http.ResponseWriter, r *http.Request, p auth.Principal, roomID int64) {
	out := roomSpotifyJSON{Configured: s.clientID() != "", Available: true, CanManage: s.perms(roomID).Allows(p.UserID, rules.ManageRoom) || p.ServerOwner}
	err := s.Playable(r.Context(), roomID, spotify.ID)
	var ue *room.UnavailableError
	switch {
	case errors.As(err, &ue):
		out.Available, out.Reason = false, ue.Reason
	case err != nil:
		writeAPIError(w, http.StatusInternalServerError, "something went wrong")
		return
	}
	rs, err := s.st.GetRoomSpotify(r.Context(), roomID)
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		writeAPIError(w, http.StatusInternalServerError, "something went wrong")
		return
	}
	out.VenueUse = rs.VenueUse != 0
	if p.ServerOwner {
		enabled := rs.Enabled != 0
		out.Enabled, out.DeviceID, out.DeviceName = &enabled, &rs.DeviceID, &rs.DeviceName
	}
	writeAPI(w, http.StatusOK, out)
}

func (s *spotifyService) serveDevices(w http.ResponseWriter, r *http.Request, p auth.Principal, _ int64) {
	if !p.ServerOwner {
		writeAPIError(w, http.StatusForbidden, "only the server owner can choose the Spotify device")
		return
	}
	devs, err := s.acct.Devices(r.Context())
	if err != nil {
		var ue *room.UnavailableError
		errors.As(s.unavailable(err), &ue)
		writeAPIError(w, http.StatusServiceUnavailable, ue.Reason)
		return
	}
	type deviceJSON struct {
		ID     string `json:"id"`
		Name   string `json:"name"`
		Type   string `json:"type"`
		Active bool   `json:"active"`
	}
	out := []deviceJSON{}
	for _, d := range devs {
		if d.ID != "" {
			out = append(out, deviceJSON{ID: d.ID, Name: d.Name, Type: d.Type, Active: d.IsActive})
		}
	}
	writeAPI(w, http.StatusOK, map[string]any{"devices": out})
}

type setRoomSpotifyJSON struct {
	DeviceID   *string `json:"deviceId"`
	DeviceName *string `json:"deviceName"`
	Enabled    *bool   `json:"enabled"`
	VenueUse   *bool   `json:"venueUse"`
}

func (s *spotifyService) serveSetRoom(w http.ResponseWriter, r *http.Request, p auth.Principal, roomID int64) {
	var in setRoomSpotifyJSON
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 4<<10)).Decode(&in); err != nil {
		writeAPIError(w, http.StatusBadRequest, "invalid request")
		return
	}
	ownerOnly := in.DeviceID != nil || in.DeviceName != nil || in.Enabled != nil
	switch {
	case ownerOnly && !p.ServerOwner:
		writeAPIError(w, http.StatusForbidden, "only the server owner can choose the Spotify device")
		return
	case in.VenueUse != nil && !p.ServerOwner && !s.perms(roomID).Allows(p.UserID, rules.ManageRoom):
		writeAPIError(w, http.StatusForbidden, "not allowed")
		return
	case in.DeviceID != nil && len(*in.DeviceID) > 200, in.DeviceName != nil && len(*in.DeviceName) > 200:
		writeAPIError(w, http.StatusBadRequest, "invalid request")
		return
	}
	s.holding.Lock()
	defer s.holding.Unlock()
	defer s.changed()
	if in.Enabled != nil && *in.Enabled {
		st, err := s.acct.Status(r.Context())
		if err != nil || !st.Configured || !st.Linked || !st.TermsAcked {
			writeAPIError(w, http.StatusConflict, "link Spotify and acknowledge its terms first")
			return
		}
	}
	update := func(q *db.Queries) (db.RoomSpotify, error) {
		rs, err := q.GetRoomSpotify(r.Context(), roomID)
		if errors.Is(err, sql.ErrNoRows) {
			rs, err = db.RoomSpotify{RoomID: roomID}, nil
		}
		if err != nil {
			return rs, err
		}
		in.apply(&rs)
		if rs.Enabled != 0 && rs.DeviceID == "" {
			return rs, errNoDevice
		}
		return rs, nil
	}
	_, err := update(s.st.Queries)
	var losing []db.RoomSpotify
	if err == nil && in.Enabled != nil && *in.Enabled {
		losing, err = s.otherEnabledRooms(r.Context(), roomID)
		// The room losing Spotify must stop before this one may start.
		if err == nil {
			err = s.st.DisableOtherRoomSpotify(r.Context(), roomID)
		}
		if err == nil {
			s.changed()
			err = s.recheck(r.Context(), s.stopWithin)
		}
	}
	if err == nil {
		err = s.st.InTx(r.Context(), func(q *db.Queries) error {
			rs, err := update(q)
			if err != nil {
				return err
			}
			return q.UpsertRoomSpotify(r.Context(), db.UpsertRoomSpotifyParams(rs))
		})
	}
	if err != nil {
		s.restoreRooms(losing)
	}
	switch {
	case errors.Is(err, errNoDevice):
		writeAPIError(w, http.StatusConflict, "choose a Spotify device first")
		return
	case errors.Is(err, errStillPlaying):
		writeAPIError(w, http.StatusServiceUnavailable, "Spotify is still playing in another room; try again")
		return
	case err != nil:
		s.log.Error("spotify room settings", "err", err)
		writeAPIError(w, http.StatusInternalServerError, "something went wrong")
		return
	}
	if in.DeviceID != nil || in.Enabled != nil {
		s.mu.Lock()
		clear(s.faults)
		s.mu.Unlock()
	}
	s.changed()
	if err := s.recheck(r.Context(), s.stopWithin); err != nil {
		writeAPIError(w, http.StatusServiceUnavailable, "Saved, but Spotify hasn't confirmed it stopped playing: check the device")
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *spotifyService) otherEnabledRooms(ctx context.Context, roomID int64) ([]db.RoomSpotify, error) {
	rows, err := s.st.ListRoomSpotify(ctx)
	if err != nil {
		return nil, err
	}
	var out []db.RoomSpotify
	for _, rs := range rows {
		if rs.Enabled != 0 && rs.RoomID != roomID {
			out = append(out, rs)
		}
	}
	return out, nil
}

func (s *spotifyService) restoreRooms(rows []db.RoomSpotify) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	for _, rs := range rows {
		if err := s.st.UpsertRoomSpotify(ctx, db.UpsertRoomSpotifyParams(rs)); err != nil {
			s.log.Error("spotify room settings: restoring a room", "room", rs.RoomID, "err", err)
		}
	}
}

var errNoDevice = errors.New("no device")

func (in setRoomSpotifyJSON) apply(rs *db.RoomSpotify) {
	if in.DeviceID != nil {
		rs.DeviceID = *in.DeviceID
	}
	if in.DeviceName != nil {
		rs.DeviceName = *in.DeviceName
	}
	if in.Enabled != nil {
		rs.Enabled = boolInt(*in.Enabled)
	}
	if in.VenueUse != nil {
		rs.VenueUse = boolInt(*in.VenueUse)
	}
}

func boolInt(b bool) int64 {
	if b {
		return 1
	}
	return 0
}
