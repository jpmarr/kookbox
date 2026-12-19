package auth

import (
	"cmp"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"database/sql"
	"errors"
	"fmt"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store/db"
)

// Join code modes.
const (
	ModeRotating = "rotating"
	ModeFrozen   = "frozen"
	ModeHidden   = "hidden"
)

const (
	rotateEvery  = 2 * time.Minute
	rotateGrace  = 60 * time.Second
	rotatingUses = 20
	frozenTTL    = 10 * time.Minute
	frozenUses   = 200
	frozenCap    = 24 * time.Hour
	codeLen      = 8
	codeAlphabet = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
)

// JoinSettings is how a room's display join code behaves.
type JoinSettings struct {
	Mode     string `json:"mode"`
	Approval bool   `json:"approval"`
}

// JoinCode is the join link a display shows; URL is empty while hidden.
type JoinCode struct {
	Mode      string     `json:"mode"`
	Approval  bool       `json:"approval"`
	ServerNow time.Time  `json:"serverNow"`
	URL       string     `json:"url,omitempty"`
	ExpiresAt *time.Time `json:"expiresAt,omitempty"`
	RotatesAt *time.Time `json:"rotatesAt,omitempty"`
}

// Pairing is a display's request to be paired with a room.
type Pairing struct {
	Code      string    `json:"code"`
	PollToken string    `json:"pollToken"`
	ExpiresAt time.Time `json:"expiresAt"`
	URL       string    `json:"url"`
}

type joinCode struct {
	mode        string
	issuer      string
	raw         string
	inviteID    string
	issuedAt    time.Time
	firstIssued time.Time
	expiresAt   time.Time
}

func joinSettings(ctx context.Context, q *db.Queries, roomID int64) (JoinSettings, error) {
	row, err := q.GetJoinSettings(ctx, roomID)
	if errors.Is(err, sql.ErrNoRows) {
		return JoinSettings{Mode: ModeRotating}, nil
	}
	return JoinSettings{Mode: row.Mode, Approval: row.Approval == 1}, err
}

// GetJoinSettings returns a room's join code settings to those who may invite or manage the room.
func (s *Service) GetJoinSettings(ctx context.Context, actor Principal, roomID int64) (JoinSettings, error) {
	need := rules.Invite
	if set, _ := s.access.effective(roomID, actor.UserID); !set.Has(need) {
		need = rules.ManageRoom
	}
	if err := s.authorize(ctx, actor, roomID, need); err != nil {
		return JoinSettings{}, err
	}
	return joinSettings(ctx, s.st.Queries, roomID)
}

// JoinSettingsPatch changes the fields it sets.
type JoinSettingsPatch struct {
	Mode     *string `json:"mode"`
	Approval *bool   `json:"approval"`
}

// SetJoinSettings replaces a room's join code settings.
func (s *Service) SetJoinSettings(ctx context.Context, actor Principal, roomID int64, set JoinSettings) error {
	return s.UpdateJoinSettings(ctx, actor, roomID, JoinSettingsPatch{Mode: &set.Mode, Approval: &set.Approval})
}

// UpdateJoinSettings changes the fields of a room's join code settings that patch sets. Hiding or leaving
// frozen revokes every display invite of the room.
func (s *Service) UpdateJoinSettings(ctx context.Context, actor Principal, roomID int64, patch JoinSettingsPatch) error {
	if (patch.Mode == nil && patch.Approval == nil) ||
		(patch.Mode != nil && *patch.Mode != ModeRotating && *patch.Mode != ModeFrozen && *patch.Mode != ModeHidden) {
		return ErrInvalid
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.authorize(ctx, actor, roomID, rules.ManageRoom); err != nil {
		return err
	}
	var prev, set JoinSettings
	err := s.st.InTx(ctx, func(q *db.Queries) error {
		var err error
		if prev, err = joinSettings(ctx, q, roomID); err != nil {
			return err
		}
		set = prev
		if patch.Mode != nil {
			set.Mode = *patch.Mode
		}
		if patch.Approval != nil {
			set.Approval = *patch.Approval
		}
		if err := q.UpsertJoinSettings(ctx, db.UpsertJoinSettingsParams{
			RoomID: roomID, Mode: set.Mode, Approval: flag(set.Approval), UpdatedBy: nullString(actor.UserID), UpdatedAt: s.now().UnixMilli(),
		}); err != nil {
			return err
		}
		if set.Mode == ModeHidden || (prev.Mode == ModeFrozen && set.Mode != ModeFrozen) {
			if err := q.RevokeDisplayInvites(ctx, db.RevokeDisplayInvitesParams{Now: s.nowNull(), RoomID: roomID}); err != nil {
				return err
			}
		}
		return s.audit(ctx, q, "join_settings_changed", actor.UserID, "", roomID, map[string]any{"mode": set.Mode, "approval": set.Approval})
	})
	if err != nil {
		return err
	}
	if c := s.joinCodes[roomID]; prev.Mode != set.Mode || (c != nil && c.mode != set.Mode) {
		delete(s.joinCodes, roomID)
	}
	return nil
}

// JoinCode returns the join link the display actor shows for its room, minting a new one when due.
func (s *Service) JoinCode(ctx context.Context, actor Principal, roomID int64) (JoinCode, error) {
	if actor.Display == 0 || actor.Display != roomID {
		return JoinCode{}, ErrForbidden
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	d, err := s.liveDisplayDevice(ctx, actor, roomID)
	if err != nil {
		return JoinCode{}, err
	}
	if err := s.authorize(ctx, actor, roomID, rules.Join); err != nil {
		return JoinCode{}, err
	}
	set, err := joinSettings(ctx, s.st.Queries, roomID)
	if err != nil {
		return JoinCode{}, err
	}
	out := JoinCode{Mode: set.Mode, Approval: set.Approval, ServerNow: s.now().Truncate(time.Millisecond)}
	if set.Mode == ModeHidden {
		delete(s.joinCodes, roomID)
		return out, s.st.RevokeDisplayInvites(ctx, db.RevokeDisplayInvitesParams{Now: s.nowNull(), RoomID: roomID})
	}
	if c := s.joinCodes[roomID]; c != nil {
		if err := s.dropJoinCodeIfLapsed(ctx, roomID, c.issuer); err != nil {
			return JoinCode{}, err
		}
	}
	var c *joinCode
	if set.Mode == ModeFrozen {
		c, err = s.frozenCode(ctx, roomID, d.PairedBy.String)
	} else {
		c, err = s.rotatingCode(ctx, roomID, d.PairedBy.String)
	}
	if err != nil {
		return JoinCode{}, err
	}
	if c.mode == ModeRotating {
		rotates := c.issuedAt.Add(rotateEvery)
		out.RotatesAt = &rotates
	}
	s.joinCodes[roomID] = c
	exp := c.expiresAt
	out.URL, out.ExpiresAt = s.absURL(JoinPath(c.raw)), &exp
	return out, nil
}

func (s *Service) liveDisplayDevice(ctx context.Context, actor Principal, roomID int64) (db.GetDeviceRow, error) {
	d, err := s.st.GetDevice(ctx, actor.DeviceID)
	if errors.Is(err, sql.ErrNoRows) {
		return d, ErrUnauthenticated
	}
	if err != nil {
		return d, err
	}
	if d.RevokedAt.Valid || d.ExpiresAt <= s.now().UnixMilli() || d.UserID != actor.UserID || d.DisplayRoomID.Int64 != roomID {
		return d, ErrUnauthenticated
	}
	ok, err := s.issuerStillMay(ctx, s.st.Queries, roomID, d.PairedBy.String, rules.RoleListener)
	if err == nil && !ok {
		err = ErrUnauthenticated
	}
	return d, err
}

func (s *Service) rotatingCode(ctx context.Context, roomID int64, issuer string) (*joinCode, error) {
	now := s.now()
	c := s.joinCodes[roomID]
	if c != nil && c.mode == ModeRotating && now.Before(c.issuedAt.Add(rotateEvery)) {
		_, err := s.st.LiveInviteExpiry(ctx, db.LiveInviteExpiryParams{ID: c.inviteID, Now: now.UnixMilli()})
		if err == nil {
			return c, nil
		}
		if !errors.Is(err, sql.ErrNoRows) {
			return nil, err
		}
	}
	return s.mintJoinCode(ctx, roomID, issuer, ModeRotating, now, now.Add(rotateEvery+rotateGrace), rotatingUses)
}

func (s *Service) frozenCode(ctx context.Context, roomID int64, issuer string) (*joinCode, error) {
	now := s.now()
	if c := s.joinCodes[roomID]; c != nil && c.mode == ModeFrozen {
		hardCap := c.firstIssued.Add(frozenCap)
		exp := now.Add(frozenTTL)
		if exp.After(hardCap) {
			exp = hardCap
		}
		exp = exp.Truncate(time.Millisecond)
		if now.Before(hardCap) {
			n, err := s.st.SlideLiveInvite(ctx, db.SlideLiveInviteParams{ExpiresAt: exp.UnixMilli(), ID: c.inviteID, Now: now.UnixMilli()})
			if err != nil {
				return nil, err
			}
			if n == 1 {
				c.expiresAt = exp
				return c, nil
			}
		}
	}
	return s.mintJoinCode(ctx, roomID, issuer, ModeFrozen, now, now.Add(frozenTTL), frozenUses)
}

func (s *Service) mintJoinCode(ctx context.Context, roomID int64, issuer, mode string, now, expires time.Time, uses int64) (*joinCode, error) {
	raw, hash := newToken()
	c := &joinCode{mode: mode, issuer: issuer, raw: raw, inviteID: newID("i_"), issuedAt: now, firstIssued: now, expiresAt: expires.Truncate(time.Millisecond)}
	err := s.st.InsertInvite(ctx, db.InsertInviteParams{
		ID: c.inviteID, TokenHash: hash, RoomID: roomID, Role: rules.RoleListener.String(), Display: 1,
		MaxUses: sql.NullInt64{Int64: uses, Valid: true}, ExpiresAt: c.expiresAt.UnixMilli(), CreatedBy: nullString(issuer), CreatedAt: now.UnixMilli(),
	})
	return c, err
}

func newPairingCode() string {
	b := make([]byte, codeLen)
	_, _ = rand.Read(b)
	for i := range b {
		b[i] = codeAlphabet[int(b[i])%len(codeAlphabet)]
	}
	return string(b)
}

func hashPairingCode(code string) ([]byte, bool) {
	code = strings.Map(func(r rune) rune {
		switch r {
		case '-', ' ':
			return -1
		case 'O', 'o':
			return '0'
		case 'I', 'i', 'L', 'l':
			return '1'
		}
		return r
	}, strings.ToUpper(code))
	if len(code) != codeLen || strings.Trim(code, codeAlphabet) != "" {
		return nil, false
	}
	sum := sha256.Sum256([]byte(code))
	return sum[:], true
}

// StartPairing begins pairing a display: it shows the code and polls ClaimPairing with the poll token.
func (s *Service) StartPairing(ctx context.Context) (Pairing, error) {
	code := newPairingCode()
	codeHash, _ := hashPairingCode(code)
	poll, pollHash := newToken()
	now := s.now()
	p := Pairing{Code: code, PollToken: poll, ExpiresAt: now.Add(pairingTTL).Truncate(time.Millisecond), URL: s.absURL("/pair#c=" + code)}
	err := s.st.InsertPairing(ctx, db.InsertPairingParams{
		ID: newID("p_"), CodeHash: codeHash, PollHash: pollHash, CreatedAt: now.UnixMilli(), ExpiresAt: p.ExpiresAt.UnixMilli(),
	})
	return p, err
}

// PreviewPairing returns when a live, unapproved pairing code expires.
func (s *Service) PreviewPairing(ctx context.Context, actor Principal, code string) (time.Time, error) {
	if actor.Display != 0 {
		return time.Time{}, ErrForbidden
	}
	hash, ok := hashPairingCode(code)
	if !ok {
		return time.Time{}, ErrInviteInvalid
	}
	row, err := s.st.LivePairingByCode(ctx, db.LivePairingByCodeParams{CodeHash: hash, Now: s.now().UnixMilli()})
	if errors.Is(err, sql.ErrNoRows) {
		return time.Time{}, ErrInviteInvalid
	}
	return time.UnixMilli(row.ExpiresAt), err
}

// ApprovePairing makes the display showing code a display of roomID, paired by the actor.
func (s *Service) ApprovePairing(ctx context.Context, actor Principal, code string, roomID int64) error {
	if actor.Display != 0 {
		return ErrForbidden
	}
	hash, ok := hashPairingCode(code)
	if !ok {
		return ErrInviteInvalid
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.authorize(ctx, actor, roomID, rules.Invite); err != nil {
		return err
	}
	if ok, err := s.issuerStillMay(ctx, s.st.Queries, roomID, actor.UserID, rules.RoleListener); err != nil || !ok {
		return errors.Join(err, ErrForbidden)
	}
	now := s.now()
	n, err := s.st.ApprovePairing(ctx, db.ApprovePairingParams{
		RoomID: sql.NullInt64{Int64: roomID, Valid: true}, ApprovedBy: nullString(actor.UserID),
		MinExpiresAt: now.Add(claimGrace).UnixMilli(), CodeHash: hash, Now: now.UnixMilli(),
	})
	if err != nil {
		return err
	}
	if n == 0 {
		return ErrInviteInvalid
	}
	return nil
}

// Claim is a display's poll for its pairing. Existing is the session the device already holds; As is the
// user the client saw signed in, "" for none.
type Claim struct {
	PollToken string
	Replace   bool
	As        string
	Existing  *Principal
}

var errSignedInChanged = fmt.Errorf("%w: signed in as someone else now", ErrConflict)

// ClaimPairing returns waiting until the pairing is approved, then creates the display user and device once.
// A personal session on the device is replaced only with Replace set and As naming it; a display session
// always is. On a conflict j.RoomID names the room.
func (s *Service) ClaimPairing(ctx context.Context, c Claim) (j Joined, waiting bool, err error) {
	existing := c.Existing
	hash, ok := hashToken(c.PollToken)
	if !ok {
		return Joined{}, false, ErrInviteInvalid
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	now := s.now()
	row, err := s.st.PairingByPoll(ctx, hash)
	switch {
	case errors.Is(err, sql.ErrNoRows):
		return Joined{}, false, ErrInviteInvalid
	case err != nil:
		return Joined{}, false, err
	case row.ClaimedAt.Valid || row.ExpiresAt <= now.UnixMilli():
		return Joined{}, false, ErrInviteInvalid
	case !row.ApprovedBy.Valid:
		return Joined{}, true, nil
	case c.Replace && signedInAs(existing) != c.As:
		return Joined{RoomID: row.RoomID.Int64}, false, errSignedInChanged
	case existing != nil && existing.Display == 0 && !c.Replace:
		return Joined{RoomID: row.RoomID.Int64}, false, ErrConflict
	}
	j.RoomID = row.RoomID.Int64
	var name string
	err = s.st.InTx(ctx, func(q *db.Queries) error {
		var err error
		if name, err = s.claimPairingTx(ctx, q, row, &j); err != nil || existing == nil || existing.DeviceID == "" {
			return err
		}
		_, err = q.RevokeDevice(ctx, db.RevokeDeviceParams{Now: s.nowNull(), ID: existing.DeviceID})
		return err
	})
	if err != nil {
		return Joined{}, false, err
	}
	if existing != nil && existing.DeviceID != "" {
		s.publish(Revocation{DeviceID: existing.DeviceID, UserID: existing.UserID})
	}
	s.displayJoined(j, name)
	return j, false, nil
}

func (s *Service) displayJoined(j Joined, name string) {
	s.access.setUser(j.Principal.UserID, name, false)
	s.access.setDisplay(j.Principal.UserID, j.RoomID)
	s.access.setMember(j.RoomID, j.Principal.UserID, member{role: rules.RoleListener})
	s.memberChanged(j.RoomID, j.Principal.UserID)
}

func (s *Service) claimPairingTx(ctx context.Context, q *db.Queries, row db.PairingByPollRow, j *Joined) (string, error) {
	n, err := q.ClaimPairing(ctx, db.ClaimPairingParams{Now: s.nowNull(), ID: row.ID})
	if err != nil {
		return "", err
	}
	if n == 0 {
		return "", ErrInviteInvalid
	}
	if ok, err := s.issuerStillMay(ctx, q, j.RoomID, row.ApprovedBy.String, rules.RoleListener); err != nil || !ok {
		return "", errors.Join(err, ErrInviteInvalid)
	}
	return s.createDisplayTx(ctx, q, row.ApprovedBy.String, j, nil)
}

func (s *Service) createDisplayTx(ctx context.Context, q *db.Queries, pairedBy string, j *Joined, detail map[string]any) (string, error) {
	room, err := q.GetRoomByID(ctx, j.RoomID)
	if err != nil {
		return "", err
	}
	name := displayName(room.Name)
	now := s.now().UnixMilli()
	j.Principal = Principal{UserID: newID("u_"), Name: name, Display: j.RoomID}
	if err := q.UpsertUser(ctx, db.UpsertUserParams{ID: j.Principal.UserID, Name: name, CreatedAt: now}); err != nil {
		return "", err
	}
	if err := q.UpsertMembership(ctx, db.UpsertMembershipParams{RoomID: j.RoomID, UserID: j.Principal.UserID, Role: rules.RoleListener.String(), CreatedAt: now}); err != nil {
		return "", err
	}
	j.Principal.DeviceID, j.Token, err = s.insertDevice(ctx, q, db.InsertDeviceParams{
		UserID: j.Principal.UserID, Label: "Display", DisplayRoomID: sql.NullInt64{Int64: j.RoomID, Valid: true}, PairedBy: nullString(pairedBy),
	})
	if err != nil {
		return "", err
	}
	if detail == nil {
		detail = map[string]any{}
	}
	detail["device"] = j.Principal.DeviceID
	return name, s.audit(ctx, q, "display_paired", pairedBy, j.Principal.UserID, j.RoomID, detail)
}

var (
	errLastSignIn            = fmt.Errorf("%w: this is the last way to sign in to the account", ErrConflict)
	errLastSignInUnconfirmed = fmt.Errorf("%w; the account's passkeys have not signed in at this address yet", errLastSignIn)
)

// SelfPairDisplay swaps the actor's own session for a display of roomID that the actor paired.
func (s *Service) SelfPairDisplay(ctx context.Context, actor Principal, roomID int64, as string, force bool) (Joined, error) {
	if actor.Display != 0 || actor.DeviceID == "" {
		return Joined{}, ErrForbidden
	}
	if as != actor.UserID {
		return Joined{}, errSignedInChanged
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.authorize(ctx, actor, roomID, rules.Invite); err != nil {
		return Joined{}, err
	}
	j := Joined{RoomID: roomID}
	var name string
	err := s.st.InTx(ctx, func(q *db.Queries) error {
		if err := s.ownLiveDevice(ctx, q, actor); err != nil {
			return err
		}
		if ok, err := s.issuerStillMay(ctx, q, roomID, actor.UserID, rules.RoleListener); err != nil || !ok {
			return errors.Join(err, ErrForbidden)
		}
		if !force {
			if err := s.keepsAWayIn(ctx, q, actor.UserID); err != nil {
				return err
			}
		}
		var err error
		if name, err = s.createDisplayTx(ctx, q, actor.UserID, &j, map[string]any{"self": true}); err != nil {
			return err
		}
		n, err := q.RevokeDevice(ctx, db.RevokeDeviceParams{Now: s.nowNull(), ID: actor.DeviceID})
		if err != nil {
			return err
		}
		if n == 0 {
			return ErrUnauthenticated
		}
		return s.audit(ctx, q, "device_revoked", actor.UserID, actor.UserID, roomID, map[string]any{"device": actor.DeviceID, "reason": "turned into a display"})
	})
	if err != nil {
		return Joined{}, err
	}
	s.publish(Revocation{DeviceID: actor.DeviceID, UserID: actor.UserID})
	s.displayJoined(j, name)
	return j, nil
}

func (s *Service) ownLiveDevice(ctx context.Context, q *db.Queries, actor Principal) error {
	d, err := q.GetDevice(ctx, actor.DeviceID)
	if errors.Is(err, sql.ErrNoRows) {
		return ErrUnauthenticated
	}
	if err != nil {
		return err
	}
	if d.UserID != actor.UserID || d.DisplayRoomID.Valid || d.RevokedAt.Valid || d.ExpiresAt <= s.now().UnixMilli() {
		return ErrUnauthenticated
	}
	return nil
}

func (s *Service) keepsAWayIn(ctx context.Context, q *db.Queries, userID string) error {
	devices, err := q.ListUserDevices(ctx, db.ListUserDevicesParams{UserID: userID, Now: s.now().UnixMilli()})
	if err != nil || len(devices) > 1 {
		return err
	}
	if s.PasskeysEnabled() {
		n, err := s.countConfirmedPasskeys(ctx, q, userID)
		if err != nil || n > 0 {
			return err
		}
		if n, err = q.CountUnconfirmedPasskeys(ctx, userID); err != nil || n > 0 {
			return cmp.Or(err, errLastSignInUnconfirmed)
		}
	}
	return errLastSignIn
}

func displayName(room string) string {
	name := "Display · " + room
	for utf8.RuneCountInString(name) > maxNameRunes {
		_, size := utf8.DecodeLastRuneInString(name)
		name = name[:len(name)-size]
	}
	return strings.TrimSpace(name)
}

func (s *Service) revokeDisplay(ctx context.Context, p Principal) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	err := s.st.InTx(ctx, func(q *db.Queries) error {
		if _, err := q.RevokeDevice(ctx, db.RevokeDeviceParams{Now: s.nowNull(), ID: p.DeviceID}); err != nil {
			return err
		}
		return s.audit(ctx, q, "device_revoked", "", p.UserID, p.Display, map[string]any{"device": p.DeviceID, "reason": "display lost its room"})
	})
	if err != nil {
		return err
	}
	s.publish(Revocation{DeviceID: p.DeviceID, UserID: p.UserID})
	return nil
}

// UserBanned ends the live sessions of displays a newly banned user paired in roomID.
func (s *Service) UserBanned(roomID int64, userID string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	ctx := context.Background()
	if err := s.revokeLapsedDisplays(ctx, roomID, userID); err != nil {
		s.endLapsedDisplays(ctx, roomID, userID)
	}
}

// dropJoinCodeIfLapsed forgets and revokes the room's cached join code when issuer may no longer invite.
func (s *Service) dropJoinCodeIfLapsed(ctx context.Context, roomID int64, issuer string) error {
	c := s.joinCodes[roomID]
	if c == nil || c.issuer != issuer {
		return nil
	}
	if ok, err := s.issuerStillMay(ctx, s.st.Queries, roomID, issuer, rules.RoleListener); err != nil || ok {
		return err
	}
	delete(s.joinCodes, roomID)
	return s.st.RevokeInviteByID(ctx, db.RevokeInviteByIDParams{Now: s.nowNull(), ID: c.inviteID})
}

func (s *Service) endLapsedDisplays(ctx context.Context, roomID int64, pairer string) {
	if err := s.revokeLapsedDisplays(ctx, roomID, pairer); err != nil {
		s.cfg.Logger.Warn("ending lapsed displays failed", "room", roomID, "pairer", pairer, "err", err)
	}
}

func (s *Service) revokeLapsedDisplays(ctx context.Context, roomID int64, pairer string) error {
	if err := s.dropJoinCodeIfLapsed(ctx, roomID, pairer); err != nil {
		return err
	}
	if ok, err := s.issuerStillMay(ctx, s.st.Queries, roomID, pairer, rules.RoleListener); err != nil || ok {
		return err
	}
	var ids []string
	err := s.st.InTx(ctx, func(q *db.Queries) error {
		var err error
		ids, err = s.revokePairedDisplays(ctx, q, roomID, pairer)
		return err
	})
	if err != nil {
		return err
	}
	s.publishDevices(ids)
	return nil
}

func (s *Service) revokePairedDisplays(ctx context.Context, q *db.Queries, roomID int64, pairer string) ([]string, error) {
	ids, err := q.ListDisplayDevicesPairedBy(ctx, db.ListDisplayDevicesPairedByParams{
		RoomID: sql.NullInt64{Int64: roomID, Valid: true}, UserID: nullString(pairer), Now: s.now().UnixMilli(),
	})
	if err != nil {
		return nil, err
	}
	for _, id := range ids {
		if _, err := q.RevokeDevice(ctx, db.RevokeDeviceParams{Now: s.nowNull(), ID: id}); err != nil {
			return nil, err
		}
	}
	return ids, s.auditRevoked(ctx, q, roomID, "", ids, "pairer may no longer invite")
}

func (s *Service) auditRevoked(ctx context.Context, q *db.Queries, roomID int64, userID string, ids []string, reason string) error {
	for _, id := range ids {
		if err := s.audit(ctx, q, "device_revoked", "", userID, roomID, map[string]any{"device": id, "reason": reason}); err != nil {
			return err
		}
	}
	return nil
}

func (s *Service) publishDevices(ids []string) {
	for _, id := range ids {
		s.publish(Revocation{DeviceID: id})
	}
}

func pairs(m member) bool {
	capRole, _ := m.role.GrantCap()
	return rules.Effective(m.role, m.allow, m.deny).Has(rules.Invite) && capRole >= rules.RoleListener
}

// displaysLost revokes, with a membership change, the display devices it cuts off: userID's own when it
// is a display losing Join, and those userID paired when they may no longer invite. A nil next is a removal.
func (s *Service) displaysLost(ctx context.Context, q *db.Queries, roomID int64, userID string, next *member) ([]string, error) {
	var ids []string
	if s.access.displayRoom(userID) == roomID && (next == nil || next.deny.Has(rules.Join)) {
		own, err := q.RevokeUserDevices(ctx, db.RevokeUserDevicesParams{Now: s.nowNull(), UserID: userID})
		if err != nil {
			return nil, err
		}
		if err := s.auditRevoked(ctx, q, roomID, userID, own, "display lost its room"); err != nil {
			return nil, err
		}
		ids = own
	}
	if s.access.serverOwner(userID) || s.access.isDev(userID) {
		return ids, nil
	}
	banned, err := q.ActiveUserBan(ctx, db.ActiveUserBanParams{RoomID: roomID, UserID: nullString(userID), Now: s.nowNull()})
	if err != nil || (next != nil && pairs(*next) && banned == 0) {
		return ids, err
	}
	paired, err := s.revokePairedDisplays(ctx, q, roomID, userID)
	return append(ids, paired...), err
}
