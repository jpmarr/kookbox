package auth

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"net/netip"
	"strings"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

const (
	sessionTTL     = 180 * 24 * time.Hour
	slideEvery     = time.Hour
	bootstrapTTL   = 30 * time.Minute
	minInviteTTL   = time.Minute
	maxInviteTTL   = 30 * 24 * time.Hour
	maxInviteUses  = 1000
	sweepInterval  = time.Hour
	pairingTTL     = 5 * time.Minute
	claimGrace     = time.Minute
	handoffTTL     = 60 * time.Second
	joinRequestTTL = 24 * time.Hour
	staleInviteAge = 24 * time.Hour
	sessionCookie  = "kookbox_session"
	legacyCookie   = "__Host-kookbox_session"
)

// Config configures a Service.
type Config struct {
	Store          *store.Store
	DevAuth        bool
	TrustedProxies []netip.Prefix
	Logger         *slog.Logger
	Now            func() time.Time
	// PublicURL's host is a passkey relying party ID.
	PublicURL string
	// JoinURL returns the origin of links other devices open from QR codes; nil means PublicURL.
	JoinURL func() string
	// HTTPSName returns the built-in https name's origin once it works, else ""; its host is another relying party ID.
	HTTPSName       func() string
	DisablePasskeys bool
}

// Service owns users, devices, memberships, invites and stream keys.
type Service struct {
	cfg    Config
	st     *store.Store
	access *Access

	// mu orders every write: commit, then the cache update and notifications.
	mu sync.Mutex

	subsMu      sync.Mutex
	subs        map[int]func(Revocation)
	memberSubs  map[int]func(roomID int64, userID string)
	profileSubs map[int]func(userID string)
	nextID      int

	keysMu     sync.RWMutex
	streamKeys map[int64][]byte
	sinkKeys   map[int64]sinkKey

	streamsMu sync.Mutex
	streams   map[*streamConn]struct{}

	joinCodes map[int64]*joinCode
	passkeys  *passkeys

	failures      *limiter
	joins         *limiter
	actions       *limiter
	pictureSlot   chan struct{}
	claims        *limiter
	handoffs      *limiter
	previews      *limiter
	passkeyLogins *limiter
}

// New loads the access cache from the store. With dev auth off it revokes every dev device.
func New(ctx context.Context, cfg Config) (*Service, error) {
	if cfg.Logger == nil {
		cfg.Logger = slog.Default()
	}
	if cfg.Now == nil {
		cfg.Now = time.Now
	}
	s := &Service{
		cfg: cfg, st: cfg.Store, access: newAccess(cfg.DevAuth),
		subs: map[int]func(Revocation){}, memberSubs: map[int]func(int64, string){}, profileSubs: map[int]func(string){}, streamKeys: map[int64][]byte{}, sinkKeys: map[int64]sinkKey{}, streams: map[*streamConn]struct{}{},
		joinCodes: map[int64]*joinCode{},
		failures:  newLimiter(30, 10), joins: newLimiter(10, 5), actions: newLimiter(60, 20), claims: newLimiter(60, 30), handoffs: newLimiter(20, 10),
		pictureSlot:   make(chan struct{}, 2),
		passkeyLogins: newLimiter(20, 10),
		previews:      newLimiter(60, 30),
	}
	if !cfg.DisablePasskeys {
		var err error
		if s.passkeys, err = newPasskeys(cfg.PublicURL, cfg.HTTPSName); err != nil {
			cfg.Logger.Warn("passkeys off: the public URL's host can't be a passkey relying party ID", "url", cfg.PublicURL, "err", err)
		}
	}
	if !cfg.DevAuth {
		if _, err := s.st.RevokeDevDevices(ctx, s.nowNull()); err != nil {
			return nil, err
		}
	}
	return s, s.load(ctx)
}

func (s *Service) load(ctx context.Context) error {
	users, err := s.st.ListUsers(ctx)
	if err != nil {
		return err
	}
	for _, u := range users {
		s.access.setUser(u.ID, u.Name, u.ServerOwner == 1)
		s.access.setAvatar(u.ID, u.Avatar.String)
	}
	members, err := s.st.ListMemberships(ctx)
	if err != nil {
		return err
	}
	overrides, err := s.st.ListOverrides(ctx)
	if err != nil {
		return err
	}
	type key struct {
		room int64
		user string
	}
	byKey := map[key]member{}
	for _, m := range members {
		role, ok := rules.ParseRole(m.Role)
		if !ok {
			continue
		}
		byKey[key{m.RoomID, m.UserID}] = member{role: role}
	}
	for _, o := range overrides {
		k := key{o.RoomID, o.UserID}
		m, ok := byKey[k]
		p, pok := rules.ParsePermission(o.Permission)
		if !ok || !pok {
			continue
		}
		if o.Allow == 1 {
			m.allow = m.allow.With(p)
		} else {
			m.deny = m.deny.With(p)
		}
		byKey[k] = m
	}
	for k, m := range byKey {
		s.access.setMember(k.room, k.user, m)
	}
	displays, err := s.st.ListDisplayUsers(ctx)
	if err != nil {
		return err
	}
	for _, d := range displays {
		s.access.setDisplay(d.UserID, d.DisplayRoomID.Int64)
	}
	keys, err := s.st.ListStreamKeys(ctx)
	if err != nil {
		return err
	}
	for _, k := range keys {
		s.streamKeys[k.RoomID] = k.KeyHash
	}
	return nil
}

// Access returns the permission cache.
func (s *Service) Access() *Access { return s.access }

func (s *Service) now() time.Time { return s.cfg.Now() }

func (s *Service) nowNull() sql.NullInt64 {
	return sql.NullInt64{Int64: s.now().UnixMilli(), Valid: true}
}

func nullString(v string) sql.NullString { return sql.NullString{String: v, Valid: v != ""} }

func (s *Service) absURL(path string) string {
	origin := s.cfg.PublicURL
	if s.cfg.JoinURL != nil {
		origin = s.cfg.JoinURL()
	}
	return strings.TrimSuffix(origin, "/") + path
}

func hasSessionCookie(r *http.Request) bool {
	_, err := r.Cookie(sessionCookie)
	_, legacyErr := r.Cookie(legacyCookie)
	return err == nil || legacyErr == nil
}

// cookieSession uses the first session cookie that is still valid, so a stale one can't hide a good legacy one.
func (s *Service) cookieSession(w http.ResponseWriter, r *http.Request, now time.Time) (Principal, error) {
	err := ErrUnauthenticated
	for _, name := range []string{sessionCookie, legacyCookie} {
		c, cerr := r.Cookie(name)
		if cerr != nil {
			continue
		}
		var p Principal
		if p, err = s.session(w, r, c.Value, now); !errors.Is(err, ErrUnauthenticated) {
			return p, err
		}
	}
	return Principal{}, err
}

func (s *Service) setCookie(w http.ResponseWriter, r *http.Request, value string, maxAge int) {
	if w == nil {
		return
	}
	http.SetCookie(w, &http.Cookie{
		Name:     sessionCookie,
		Value:    value,
		Path:     "/",
		MaxAge:   maxAge,
		HttpOnly: true,
		Secure:   r.TLS != nil || strings.EqualFold(r.Header.Get("X-Forwarded-Proto"), "https"),
		SameSite: http.SameSiteLaxMode,
	})
	if _, err := r.Cookie(legacyCookie); err == nil {
		http.SetCookie(w, &http.Cookie{Name: legacyCookie, Path: "/", MaxAge: -1, HttpOnly: true, Secure: true, SameSite: http.SameSiteLaxMode})
	}
}

// OnRevoke calls fn for every revocation until cancel is called.
func (s *Service) OnRevoke(fn func(Revocation)) (cancel func()) {
	s.subsMu.Lock()
	defer s.subsMu.Unlock()
	id := s.nextID
	s.nextID++
	s.subs[id] = fn
	return func() {
		s.subsMu.Lock()
		delete(s.subs, id)
		s.subsMu.Unlock()
	}
}

// OnMemberChange calls fn after every committed change to a member's role, overrides or membership, until cancel is called.
// A roomID of 0 means every room.
func (s *Service) OnMemberChange(fn func(roomID int64, userID string)) (cancel func()) {
	s.subsMu.Lock()
	defer s.subsMu.Unlock()
	id := s.nextID
	s.nextID++
	s.memberSubs[id] = fn
	return func() {
		s.subsMu.Lock()
		delete(s.memberSubs, id)
		s.subsMu.Unlock()
	}
}

func (s *Service) memberChanged(roomID int64, userID string) {
	s.subsMu.Lock()
	fns := make([]func(int64, string), 0, len(s.memberSubs))
	for _, fn := range s.memberSubs {
		fns = append(fns, fn)
	}
	s.subsMu.Unlock()
	for _, fn := range fns {
		fn(roomID, userID)
	}
}

func (s *Service) publish(r Revocation) {
	s.subsMu.Lock()
	fns := make([]func(Revocation), 0, len(s.subs))
	for _, fn := range s.subs {
		fns = append(fns, fn)
	}
	s.subsMu.Unlock()
	for _, fn := range fns {
		fn(r)
	}
	s.endStreams(func(c *streamConn) bool { return c.key == nil && r.Ends(c.deviceID, c.userID, c.roomID, "") })
}

// DeviceActive reports whether a device session is still valid.
func (s *Service) DeviceActive(id string) bool {
	n, err := s.st.DeviceActive(context.Background(), db.DeviceActiveParams{ID: id, Now: s.now().UnixMilli()})
	return err == nil && n > 0
}

// Authenticate identifies the request's device session, sliding its expiry and refreshing the cookie on w.
func (s *Service) Authenticate(w http.ResponseWriter, r *http.Request) (Principal, error) {
	if !hasSessionCookie(r) {
		return s.devName(r)
	}
	ip := ClientIP(r, s.cfg.TrustedProxies)
	now := s.now()
	if s.failures.blocked(ip, now) {
		return Principal{}, ErrRateLimited
	}
	p, err := s.cookieSession(w, r, now)
	if errors.Is(err, ErrUnauthenticated) && !errors.Is(err, errDisplayLapsed) {
		s.failures.allow(ip, now)
	}
	return p, err
}

func (s *Service) session(w http.ResponseWriter, r *http.Request, raw string, now time.Time) (Principal, error) {
	ctx := r.Context()
	hash, ok := hashToken(raw)
	if !ok {
		return Principal{}, ErrUnauthenticated
	}
	row, err := s.st.DeviceByToken(ctx, db.DeviceByTokenParams{TokenHash: hash, Now: now.UnixMilli()})
	if errors.Is(err, sql.ErrNoRows) {
		return Principal{}, ErrUnauthenticated
	}
	if err != nil {
		return Principal{}, err
	}
	if row.Dev == 1 && !s.cfg.DevAuth {
		return Principal{}, ErrUnauthenticated
	}
	p := Principal{UserID: row.UserID, Name: row.Name, DeviceID: row.ID, ServerOwner: row.ServerOwner == 1, Display: row.DisplayRoomID.Int64}
	if p.Display != 0 && !s.access.ForRoom(p.Display).Allows(p.UserID, rules.Join) {
		if err := s.revokeDisplay(ctx, p); err != nil {
			return Principal{}, err
		}
		return Principal{}, errDisplayLapsed
	}
	if p.Display != 0 {
		ok, err := s.issuerStillMay(ctx, s.st.Queries, p.Display, row.PairedBy.String, rules.RoleListener)
		if err != nil {
			return Principal{}, err
		}
		if !ok {
			return Principal{}, errDisplayLapsed
		}
	}
	if c, err := r.Cookie(sessionCookie); err != nil || c.Value != raw || now.Sub(time.UnixMilli(row.LastSeenAt)) >= slideEvery {
		n, err := s.st.TouchDevice(ctx, db.TouchDeviceParams{Now: now.UnixMilli(), ExpiresAt: now.Add(sessionTTL).UnixMilli(), ID: row.ID})
		if err != nil {
			return Principal{}, err
		}
		if n == 0 {
			return Principal{}, ErrUnauthenticated
		}
		s.setCookie(w, r, raw, int(sessionTTL.Seconds()))
	}
	return p, nil
}

func (s *Service) devName(r *http.Request) (Principal, error) {
	if !s.cfg.DevAuth || r.Header.Get("Origin") != "" {
		return Principal{}, ErrUnauthenticated
	}
	name, ok := validName(r.URL.Query().Get("dev_name"))
	if !ok {
		return Principal{}, ErrUnauthenticated
	}
	p := Principal{UserID: devPrefix + strings.ToLower(name), Name: name}
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.st.UpsertUser(r.Context(), db.UpsertUserParams{ID: p.UserID, Name: name, CreatedAt: s.now().UnixMilli()}); err != nil {
		return Principal{}, err
	}
	s.access.setUser(p.UserID, name, false)
	return p, nil
}

func (s *Service) audit(ctx context.Context, q *db.Queries, kind, actor, target string, room int64, data map[string]any) error {
	return appendAudit(ctx, q, s.now(), kind, actor, target, room, data)
}

func appendAudit(ctx context.Context, q *db.Queries, at time.Time, kind, actor, target string, room int64, data map[string]any) error {
	var raw sql.NullString
	if data != nil {
		b, _ := json.Marshal(data)
		raw = sql.NullString{String: string(b), Valid: true}
	}
	return q.AppendAuthEvent(ctx, db.AppendAuthEventParams{
		Kind: kind, ActorID: nullString(actor), TargetID: nullString(target),
		RoomID: sql.NullInt64{Int64: room, Valid: room != 0}, At: at.UnixMilli(), Data: raw,
	})
}

func flag(b bool) int64 {
	if b {
		return 1
	}
	return 0
}

func (s *Service) newDevice(ctx context.Context, q *db.Queries, userID, label string, dev bool) (id, raw string, err error) {
	return s.insertDevice(ctx, q, db.InsertDeviceParams{UserID: userID, Label: label, Dev: flag(dev)})
}

func (s *Service) insertDevice(ctx context.Context, q *db.Queries, p db.InsertDeviceParams) (id, raw string, err error) {
	raw, p.TokenHash = newToken()
	p.ID = newID("d_")
	now := s.now()
	p.CreatedAt, p.ExpiresAt = now.UnixMilli(), now.Add(sessionTTL).UnixMilli()
	return p.ID, raw, q.InsertDevice(ctx, p)
}

// Sweep publishes devices that expired since the last sweep, every hour until ctx ends.
func (s *Service) Sweep(ctx context.Context) {
	since := s.now().UnixMilli()
	t := time.NewTicker(sweepInterval)
	defer t.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-t.C:
		}
		now := s.now().UnixMilli()
		ids, err := s.st.ExpiredDevices(ctx, db.ExpiredDevicesParams{Now: now, Since: since})
		if err != nil {
			s.cfg.Logger.Warn("device sweep failed", "err", err)
			continue
		}
		since = now
		for _, id := range ids {
			s.publish(Revocation{DeviceID: id})
		}
		if err := s.cleanup(ctx); err != nil {
			s.cfg.Logger.Warn("auth cleanup failed", "err", err)
		}
	}
}

func (s *Service) cleanup(ctx context.Context) error {
	now := s.now()
	return s.st.InTx(ctx, func(q *db.Queries) error {
		return errors.Join(
			q.DeleteStaleDisplayInvites(ctx, now.Add(-staleInviteAge).UnixMilli()),
			q.DeleteStaleHandoffs(ctx, now.UnixMilli()),
			q.DeleteStalePairings(ctx, now.UnixMilli()),
			q.ExpireJoinRequests(ctx, db.ExpireJoinRequestsParams{Now: s.nowNull(), Since: now.Add(-joinRequestTTL).UnixMilli()}),
		)
	})
}

func (s *Service) banned(ctx context.Context, roomID int64, userID string) (bool, error) {
	n, err := s.st.ActiveUserBan(ctx, db.ActiveUserBanParams{RoomID: roomID, UserID: nullString(userID), Now: s.nowNull()})
	return n > 0, err
}

func (s *Service) authorize(ctx context.Context, actor Principal, roomID int64, p rules.Permission) error {
	if set, _ := s.access.effective(roomID, actor.UserID); !set.Has(p) {
		return ErrForbidden
	}
	banned, err := s.banned(ctx, roomID, actor.UserID)
	if err != nil {
		return err
	}
	if banned {
		return ErrForbidden
	}
	return nil
}
