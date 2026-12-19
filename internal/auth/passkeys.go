package auth

import (
	"context"
	"database/sql"
	"errors"
	"net"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"

	"github.com/go-webauthn/webauthn/protocol"
	"github.com/go-webauthn/webauthn/webauthn"

	"github.com/jpmarr/kookbox/internal/store/db"
)

const (
	ceremonyTTL        = 5 * time.Minute
	maxCeremonies      = 1024
	maxPasskeysPerUser = 20
)

// ErrPasskeyInvalid reports a passkey response that did not verify, or a ceremony that expired or was used.
var ErrPasskeyInvalid = errors.New("auth: passkey not recognised")

// Passkey is a registered passkey as its owner sees it.
type Passkey struct {
	ID         string     `json:"id"`
	Name       string     `json:"name"`
	CreatedAt  time.Time  `json:"createdAt"`
	LastUsedAt *time.Time `json:"lastUsedAt"`
	BackedUp   bool       `json:"backedUp"`
	// OtherAddress is the host the passkey was made for, when it can't sign in here.
	OtherAddress string `json:"otherAddress,omitempty"`
}

// PasskeyCeremony carries WebAuthn options for the browser; Ceremony goes back with the browser's response.
type PasskeyCeremony struct {
	Ceremony  string    `json:"ceremony"`
	Options   any       `json:"options"`
	ExpiresAt time.Time `json:"expiresAt"`
	ServerNow time.Time `json:"serverNow"`
}

type ceremony struct {
	userID  string
	data    webauthn.SessionData
	expires time.Time
}

type passkeys struct {
	wa     *webauthn.WebAuthn
	scheme string
	host   string

	mu      sync.Mutex
	pending map[string]ceremony
}

// newPasskeys returns nil when publicURL is not a secure context WebAuthn accepts: https, or http on localhost.
func newPasskeys(publicURL string) (*passkeys, error) {
	u, err := url.Parse(publicURL)
	if err != nil || u.Hostname() == "" {
		return nil, nil
	}
	host := strings.ToLower(u.Hostname())
	secure := u.Scheme == "https" || (u.Scheme == "http" && host == "localhost")
	if !secure || net.ParseIP(host) != nil {
		return nil, nil
	}
	wa, err := webauthn.New(&webauthn.Config{
		RPID:          host,
		RPDisplayName: "kookbox",
		RPOrigins:     []string{u.Scheme + "://" + u.Host},
		Timeouts: webauthn.TimeoutsConfig{
			Login:        webauthn.TimeoutConfig{Enforce: true, Timeout: ceremonyTTL, TimeoutUVD: ceremonyTTL},
			Registration: webauthn.TimeoutConfig{Enforce: true, Timeout: ceremonyTTL, TimeoutUVD: ceremonyTTL},
		},
	})
	if err != nil {
		return nil, err
	}
	return &passkeys{wa: wa, scheme: u.Scheme, host: u.Host, pending: map[string]ceremony{}}, nil
}

func (p *passkeys) start(userID string, data *webauthn.SessionData, now time.Time) (string, time.Time) {
	id, _ := newToken()
	exp := now.Add(ceremonyTTL)
	p.mu.Lock()
	defer p.mu.Unlock()
	for k, c := range p.pending {
		if !now.Before(c.expires) {
			delete(p.pending, k)
		}
	}
	for len(p.pending) >= maxCeremonies {
		var oldest string
		for k, c := range p.pending {
			if oldest == "" || c.expires.Before(p.pending[oldest].expires) {
				oldest = k
			}
		}
		delete(p.pending, oldest)
	}
	p.pending[id] = ceremony{userID: userID, data: *data, expires: exp}
	return id, exp
}

// take removes and returns a live ceremony begun for userID ("" for sign-in).
func (p *passkeys) take(id, userID string, now time.Time) (webauthn.SessionData, bool) {
	p.mu.Lock()
	defer p.mu.Unlock()
	c, ok := p.pending[id]
	delete(p.pending, id)
	if !ok || c.userID != userID || !now.Before(c.expires) {
		return webauthn.SessionData{}, false
	}
	return c.data, true
}

type passkeyUser struct {
	id, name string
	creds    []webauthn.Credential
}

func (u passkeyUser) WebAuthnID() []byte                         { return []byte(u.id) }
func (u passkeyUser) WebAuthnName() string                       { return u.name }
func (u passkeyUser) WebAuthnDisplayName() string                { return u.name }
func (u passkeyUser) WebAuthnCredentials() []webauthn.Credential { return u.creds }

func credentialOf(row db.Passkey) webauthn.Credential {
	var transports []protocol.AuthenticatorTransport
	for t := range strings.SplitSeq(row.Transports, ",") {
		if t != "" {
			transports = append(transports, protocol.AuthenticatorTransport(t))
		}
	}
	return webauthn.Credential{
		ID: row.CredentialID, PublicKey: row.PublicKey,
		AttestationType: row.AttestationType, AttestationFormat: row.AttestationFormat,
		Transport: transports, Flags: webauthn.CredentialFlagsFromMsgpByte(byte(row.Flags)),
		Authenticator: webauthn.Authenticator{AAGUID: row.Aaguid, SignCount: uint32(row.SignCount)},
	}
}

func passkeyOf(row db.Passkey, rpID string) Passkey {
	pk := Passkey{ID: row.ID, Name: row.Name, CreatedAt: time.UnixMilli(row.CreatedAt), BackedUp: credentialOf(row).Flags.BackupState}
	if row.RpID.Valid && row.RpID.String != rpID {
		pk.OtherAddress = row.RpID.String
	}
	if row.LastUsedAt.Valid {
		t := time.UnixMilli(row.LastUsedAt.Int64)
		pk.LastUsedAt = &t
	}
	return pk
}

func (s *Service) passkeyUser(ctx context.Context, q *db.Queries, userID string) (passkeyUser, []db.Passkey, error) {
	u, err := q.GetUser(ctx, userID)
	if err != nil {
		return passkeyUser{}, nil, err
	}
	rows, err := q.ListUserPasskeys(ctx, userID)
	if err != nil {
		return passkeyUser{}, nil, err
	}
	pu := passkeyUser{id: u.ID, name: u.Name}
	for _, r := range rows {
		pu.creds = append(pu.creds, credentialOf(r))
	}
	return pu, rows, nil
}

// PasskeysEnabled reports whether the public URL lets browsers use passkeys here.
func (s *Service) PasskeysEnabled() bool { return s.passkeys != nil }

func (s *Service) rpID() string {
	if s.passkeys == nil {
		return ""
	}
	return s.passkeys.wa.Config.RPID
}

func (s *Service) countConfirmedPasskeys(ctx context.Context, q *db.Queries, userID string) (int64, error) {
	return q.CountConfirmedPasskeys(ctx, db.CountConfirmedPasskeysParams{UserID: userID, RpID: sql.NullString{String: s.rpID(), Valid: true}})
}

func (s *Service) passkeysAt(r *http.Request) bool {
	if s.passkeys == nil {
		return false
	}
	p := s.passkeys
	return strings.EqualFold(withPort(r.Host, p.scheme), withPort(p.host, p.scheme))
}

func withPort(host, scheme string) string {
	if _, _, err := net.SplitHostPort(host); err == nil {
		return host
	}
	if scheme == "https" {
		return host + ":443"
	}
	return host + ":80"
}

func (s *Service) passkeyActor(ctx context.Context, q *db.Queries, actor Principal) error {
	if s.passkeys == nil {
		return ErrNotFound
	}
	if actor.Display != 0 || actor.DeviceID == "" {
		return ErrForbidden
	}
	d, err := q.GetDevice(ctx, actor.DeviceID)
	if err != nil {
		return err
	}
	if d.RevokedAt.Valid || d.ExpiresAt <= s.now().UnixMilli() {
		return ErrUnauthenticated
	}
	if d.Dev == 1 || d.DisplayRoomID.Valid || d.UserID != actor.UserID {
		return ErrForbidden
	}
	return nil
}

// BeginPasskeyRegistration starts adding a passkey for the actor. Display and dev sessions may not.
func (s *Service) BeginPasskeyRegistration(ctx context.Context, actor Principal) (PasskeyCeremony, error) {
	if err := s.passkeyActor(ctx, s.st.Queries, actor); err != nil {
		return PasskeyCeremony{}, err
	}
	user, _, err := s.passkeyUser(ctx, s.st.Queries, actor.UserID)
	if err != nil {
		return PasskeyCeremony{}, err
	}
	if len(user.creds) >= maxPasskeysPerUser {
		return PasskeyCeremony{}, ErrConflict
	}
	creation, data, err := s.passkeys.wa.BeginRegistration(user,
		webauthn.WithAuthenticatorSelection(protocol.AuthenticatorSelection{
			ResidentKey:        protocol.ResidentKeyRequirementRequired,
			RequireResidentKey: protocol.ResidentKeyRequired(),
			UserVerification:   protocol.VerificationPreferred,
		}),
		webauthn.WithConveyancePreference(protocol.PreferNoAttestation),
		webauthn.WithExclusions(webauthn.Credentials(user.creds).CredentialDescriptors()),
		webauthn.WithExtensions(webauthn.WithExtensionCredProps()),
	)
	if err != nil {
		return PasskeyCeremony{}, err
	}
	now := s.now()
	id, exp := s.passkeys.start(actor.UserID, data, now)
	return PasskeyCeremony{Ceremony: id, Options: creation.Response, ExpiresAt: exp, ServerNow: now}, nil
}

// FinishPasskeyRegistration verifies the browser's attestation and stores the passkey.
func (s *Service) FinishPasskeyRegistration(ctx context.Context, actor Principal, ceremonyID string, response []byte, name string) (Passkey, error) {
	if err := s.passkeyActor(ctx, s.st.Queries, actor); err != nil {
		return Passkey{}, err
	}
	data, ok := s.passkeys.take(ceremonyID, actor.UserID, s.now())
	if !ok {
		return Passkey{}, ErrPasskeyInvalid
	}
	parsed, err := protocol.ParseCredentialCreationResponseBytes(response)
	if err != nil {
		return Passkey{}, ErrPasskeyInvalid
	}
	if name, ok = validName(name); !ok {
		name = "Passkey"
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	var row db.Passkey
	err = s.st.InTx(ctx, func(q *db.Queries) error {
		if err := s.passkeyActor(ctx, q, actor); err != nil {
			return err
		}
		user, _, err := s.passkeyUser(ctx, q, actor.UserID)
		if err != nil {
			return err
		}
		if len(user.creds) >= maxPasskeysPerUser {
			return ErrConflict
		}
		cred, err := s.passkeys.wa.CreateCredential(user, data, parsed)
		if err != nil {
			s.cfg.Logger.Info("passkey registration refused", "user", actor.UserID, "err", err)
			return ErrPasskeyInvalid
		}
		if rk := cred.Extensions.RK; rk != nil && !*rk {
			return ErrPasskeyInvalid
		}
		transports := make([]string, 0, len(cred.Transport))
		for _, t := range cred.Transport {
			transports = append(transports, string(t))
		}
		row = db.Passkey{
			ID: newID("pk_"), UserID: actor.UserID, CredentialID: cred.ID, PublicKey: cred.PublicKey,
			AttestationType: cred.AttestationType, AttestationFormat: cred.AttestationFormat, Aaguid: cred.Authenticator.AAGUID,
			SignCount: int64(cred.Authenticator.SignCount), Flags: int64(cred.Flags.MsgpByte()), Transports: strings.Join(transports, ","),
			Name: name, CreatedAt: s.now().UnixMilli(), RpID: sql.NullString{String: s.rpID(), Valid: true},
		}
		if err := q.InsertPasskey(ctx, db.InsertPasskeyParams{
			ID: row.ID, UserID: row.UserID, CredentialID: row.CredentialID, PublicKey: row.PublicKey,
			AttestationType: row.AttestationType, AttestationFormat: row.AttestationFormat, Aaguid: row.Aaguid,
			SignCount: row.SignCount, Flags: row.Flags, Transports: row.Transports, Name: row.Name, CreatedAt: row.CreatedAt, RpID: row.RpID,
		}); err != nil {
			if strings.Contains(err.Error(), "UNIQUE constraint failed: passkeys.credential_id") {
				return ErrPasskeyInvalid
			}
			return err
		}
		return s.audit(ctx, q, "passkey_added", actor.UserID, "", 0, map[string]any{"passkey": row.ID, "device": actor.DeviceID})
	})
	if err != nil {
		return Passkey{}, err
	}
	return passkeyOf(row, s.rpID()), nil
}

// ListPasskeys lists the actor's passkeys.
func (s *Service) ListPasskeys(ctx context.Context, actor Principal) ([]Passkey, error) {
	if s.passkeys == nil {
		return nil, ErrNotFound
	}
	if actor.Display != 0 {
		return nil, ErrForbidden
	}
	rows, err := s.st.ListUserPasskeys(ctx, actor.UserID)
	if err != nil {
		return nil, err
	}
	out := make([]Passkey, 0, len(rows))
	for _, r := range rows {
		out = append(out, passkeyOf(r, s.rpID()))
	}
	return out, nil
}

// RenamePasskey renames one of the actor's passkeys.
func (s *Service) RenamePasskey(ctx context.Context, actor Principal, id, name string) error {
	name, ok := validName(name)
	if !ok {
		return ErrInvalid
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.st.InTx(ctx, func(q *db.Queries) error {
		if err := s.passkeyActor(ctx, q, actor); err != nil {
			return err
		}
		n, err := q.RenamePasskey(ctx, db.RenamePasskeyParams{Name: name, ID: id, UserID: actor.UserID})
		if err != nil {
			return err
		}
		if n == 0 {
			return ErrNotFound
		}
		return s.audit(ctx, q, "passkey_renamed", actor.UserID, "", 0, map[string]any{"passkey": id})
	})
}

// RemovePasskey deletes one of the actor's passkeys. Devices signed in with it stay signed in.
func (s *Service) RemovePasskey(ctx context.Context, actor Principal, id string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.st.InTx(ctx, func(q *db.Queries) error {
		if err := s.passkeyActor(ctx, q, actor); err != nil {
			return err
		}
		n, err := q.DeletePasskey(ctx, db.DeletePasskeyParams{ID: id, UserID: actor.UserID})
		if err != nil {
			return err
		}
		if n == 0 {
			return ErrNotFound
		}
		return s.audit(ctx, q, "passkey_removed", actor.UserID, "", 0, map[string]any{"passkey": id})
	})
}

// BeginPasskeySignIn starts a usernameless sign-in.
func (s *Service) BeginPasskeySignIn() (PasskeyCeremony, error) {
	if s.passkeys == nil {
		return PasskeyCeremony{}, ErrNotFound
	}
	assertion, data, err := s.passkeys.wa.BeginDiscoverableLogin(webauthn.WithUserVerification(protocol.VerificationPreferred))
	if err != nil {
		return PasskeyCeremony{}, err
	}
	now := s.now()
	id, exp := s.passkeys.start("", data, now)
	return PasskeyCeremony{Ceremony: id, Options: assertion.Response, ExpiresAt: exp, ServerNow: now}, nil
}

// PasskeySignIn verifies the browser's assertion and signs this device in as the passkey's user.
// existing follows RedeemHandoff: the same user is a no-op, another user is ErrConflict unless replace is set.
func (s *Service) PasskeySignIn(ctx context.Context, ceremonyID string, response []byte, label string, replace bool, existing *Principal) (Joined, error) {
	if s.passkeys == nil {
		return Joined{}, ErrNotFound
	}
	if existing != nil && existing.Display != 0 {
		return Joined{}, ErrForbidden
	}
	data, ok := s.passkeys.take(ceremonyID, "", s.now())
	if !ok {
		return Joined{}, ErrPasskeyInvalid
	}
	parsed, err := protocol.ParseCredentialRequestResponseBytes(response)
	if err != nil {
		return Joined{}, ErrPasskeyInvalid
	}
	if label, ok = validName(label); !ok {
		label = "Browser"
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	var (
		out      Joined
		replaced string
	)
	err = s.st.InTx(ctx, func(q *db.Queries) error {
		var u db.User
		handler := func(_, userHandle []byte) (webauthn.User, error) {
			pu, _, err := s.passkeyUser(ctx, q, string(userHandle))
			if err != nil {
				return nil, err
			}
			u, err = q.GetUser(ctx, pu.id)
			return pu, err
		}
		cred, err := s.passkeys.wa.ValidateDiscoverableLogin(handler, data, parsed)
		if err != nil {
			s.cfg.Logger.Info("passkey sign-in refused", "err", err)
			return ErrPasskeyInvalid
		}
		if cred.Authenticator.CloneWarning {
			s.cfg.Logger.Warn("passkey signature counter went backwards; it may be cloned", "user", u.ID)
		}
		if existing != nil && existing.UserID != u.ID && !replace {
			return ErrConflict
		}
		pkID, err := q.UsePasskey(ctx, db.UsePasskeyParams{
			SignCount: int64(cred.Authenticator.SignCount), Flags: int64(cred.Flags.MsgpByte()), Now: s.nowNull(),
			CredentialID: cred.ID, UserID: u.ID, RpID: sql.NullString{String: s.rpID(), Valid: true},
		})
		if errors.Is(err, sql.ErrNoRows) {
			return ErrPasskeyInvalid
		}
		if err != nil {
			return err
		}
		out.Principal = Principal{UserID: u.ID, Name: u.Name, ServerOwner: u.ServerOwner == 1}
		if existing != nil && existing.UserID == u.ID {
			out.Principal.DeviceID = existing.DeviceID
			return nil
		}
		if existing != nil && existing.DeviceID != "" {
			if _, err := q.RevokeDevice(ctx, db.RevokeDeviceParams{Now: s.nowNull(), ID: existing.DeviceID}); err != nil {
				return err
			}
			replaced = existing.DeviceID
		}
		if out.Principal.DeviceID, out.Token, err = s.newDevice(ctx, q, u.ID, label, false); err != nil {
			return err
		}
		if err := q.SetDevicePasskey(ctx, db.SetDevicePasskeyParams{PasskeyID: nullString(pkID), ID: out.Principal.DeviceID}); err != nil {
			return err
		}
		return s.audit(ctx, q, "passkey_signin", u.ID, "", 0, map[string]any{"passkey": pkID, "device": out.Principal.DeviceID, "replaced": replaced != ""})
	})
	if err != nil {
		return Joined{}, err
	}
	if replaced != "" {
		s.publish(Revocation{DeviceID: replaced, UserID: existing.UserID})
	}
	return out, nil
}
