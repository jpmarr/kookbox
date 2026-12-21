package auth

import (
	"context"
	"database/sql"
	"errors"
	"strings"
	"time"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

// Invite is an outstanding invite link; Token is only set when it is created.
type Invite struct {
	ID        string    `json:"id"`
	Role      string    `json:"role"`
	MaxUses   *int64    `json:"maxUses,omitempty"`
	Uses      int64     `json:"uses"`
	ExpiresAt time.Time `json:"expiresAt"`
	CreatedBy string    `json:"createdBy,omitempty"`
	Token     string    `json:"token,omitempty"`
}

// Joined is the result of redeeming an invite. Pending means the room must approve the join first.
type Joined struct {
	Principal Principal
	RoomID    int64
	Token     string
	Pending   bool
}

// Bootstrap issues a single-use owner link for roomID, revoking earlier ones. Unless forced, it issues
// nothing once a server owner exists.
func (s *Service) Bootstrap(ctx context.Context, roomID int64, force bool) (token string, ok bool, err error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return IssueBootstrap(ctx, s.st, roomID, force, s.now())
}

// IssueBootstrap is Bootstrap on a store with no Service, for the admin command. A forced link signs in as the
// first server owner, or makes one if there is none.
func IssueBootstrap(ctx context.Context, st *store.Store, roomID int64, force bool, now time.Time) (token string, ok bool, err error) {
	err = st.InTx(ctx, func(q *db.Queries) error {
		if !force {
			n, err := q.CountServerOwners(ctx)
			if err != nil || n > 0 {
				return err
			}
		}
		if err := q.RevokeBootstrapInvites(ctx, sql.NullInt64{Int64: now.UnixMilli(), Valid: true}); err != nil {
			return err
		}
		raw, hash := newToken()
		if err := q.InsertInvite(ctx, db.InsertInviteParams{
			ID: newID("i_"), TokenHash: hash, RoomID: roomID, Role: rules.RoleOwner.String(), Bootstrap: 1, Forced: flag(force),
			MaxUses: sql.NullInt64{Int64: 1, Valid: true}, ExpiresAt: now.Add(bootstrapTTL).UnixMilli(), CreatedAt: now.UnixMilli(),
		}); err != nil {
			return err
		}
		token, ok = raw, true
		return appendAudit(ctx, q, now, "bootstrap_issued", "", "", roomID, map[string]any{"forced": force})
	})
	return token, ok, err
}

// CreateInvite issues an invite link to roomID with a role no higher than the actor may grant.
func (s *Service) CreateInvite(ctx context.Context, actor Principal, roomID int64, role rules.Role, ttl time.Duration, maxUses *int64) (Invite, error) {
	if role < rules.RoleListener || role > rules.RoleOwner || ttl < minInviteTTL || ttl > maxInviteTTL ||
		(maxUses != nil && (*maxUses < 1 || *maxUses > maxInviteUses)) {
		return Invite{}, ErrInvalid
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.authorize(ctx, actor, roomID, rules.Invite); err != nil {
		return Invite{}, err
	}
	if capRole, _ := s.access.grantCap(roomID, actor.UserID); role > capRole {
		return Invite{}, ErrForbidden
	}
	raw, hash := newToken()
	now := s.now()
	inv := Invite{ID: newID("i_"), Role: role.String(), MaxUses: maxUses, ExpiresAt: now.Add(ttl).Truncate(time.Millisecond), CreatedBy: actor.UserID, Token: raw}
	uses := sql.NullInt64{}
	if maxUses != nil {
		uses = sql.NullInt64{Int64: *maxUses, Valid: true}
	}
	err := s.st.InTx(ctx, func(q *db.Queries) error {
		if err := q.InsertInvite(ctx, db.InsertInviteParams{
			ID: inv.ID, TokenHash: hash, RoomID: roomID, Role: inv.Role, MaxUses: uses,
			ExpiresAt: inv.ExpiresAt.UnixMilli(), CreatedBy: nullString(actor.UserID), CreatedAt: now.UnixMilli(),
		}); err != nil {
			return err
		}
		return s.audit(ctx, q, "invite_created", actor.UserID, "", roomID, map[string]any{"invite": inv.ID, "role": inv.Role})
	})
	if err != nil {
		return Invite{}, err
	}
	return inv, nil
}

// ListInvites lists a room's outstanding invites.
func (s *Service) ListInvites(ctx context.Context, actor Principal, roomID int64) ([]Invite, error) {
	if err := s.authorize(ctx, actor, roomID, rules.Invite); err != nil {
		return nil, err
	}
	rows, err := s.st.ListInvites(ctx, db.ListInvitesParams{RoomID: roomID, Now: s.now().UnixMilli()})
	if err != nil {
		return nil, err
	}
	out := make([]Invite, 0, len(rows))
	for _, r := range rows {
		inv := Invite{ID: r.ID, Role: r.Role, Uses: r.Uses, ExpiresAt: time.UnixMilli(r.ExpiresAt), CreatedBy: r.CreatedBy.String}
		if r.MaxUses.Valid {
			inv.MaxUses = &r.MaxUses.Int64
		}
		out = append(out, inv)
	}
	return out, nil
}

// RevokeInvite revokes an invite the actor created, or one at a role they may grant.
func (s *Service) RevokeInvite(ctx context.Context, actor Principal, roomID int64, id string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.authorize(ctx, actor, roomID, rules.Invite); err != nil {
		return err
	}
	inv, err := s.st.GetInvite(ctx, id)
	if errors.Is(err, sql.ErrNoRows) || (err == nil && (inv.RoomID != roomID || inv.Bootstrap == 1 || inv.Display == 1)) {
		return ErrNotFound
	}
	if err != nil {
		return err
	}
	role, _ := rules.ParseRole(inv.Role)
	if capRole, _ := s.access.grantCap(roomID, actor.UserID); inv.CreatedBy.String != actor.UserID && role > capRole {
		return ErrForbidden
	}
	return s.st.InTx(ctx, func(q *db.Queries) error {
		n, err := q.RevokeInvite(ctx, db.RevokeInviteParams{Now: s.nowNull(), ID: id, RoomID: roomID})
		if err != nil {
			return err
		}
		if n == 0 {
			return ErrNotFound
		}
		return s.audit(ctx, q, "invite_revoked", actor.UserID, "", roomID, map[string]any{"invite": id})
	})
}

// Redemption is one use of an invite link. Existing, if set, is the signed-in caller.
type Redemption struct {
	Token    string
	Name     string
	Label    string
	Avatar   string
	Existing *Principal
}

// PreviewInvite names the owner a live forced owner link signs in as, without using it. It returns nil for
// any other link, including a forced link on a server with no owner yet.
func (s *Service) PreviewInvite(ctx context.Context, raw string) (*HandoffPreview, error) {
	hash, ok := hashToken(raw)
	if !ok {
		return nil, nil
	}
	n, err := s.st.LiveForcedInvite(ctx, db.LiveForcedInviteParams{TokenHash: hash, Now: s.now().UnixMilli()})
	if err != nil || n == 0 {
		return nil, err
	}
	u, err := s.st.FirstServerOwner(ctx)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	pv := &HandoffPreview{UserID: u.ID, Name: u.Name}
	if a := iconAvatar(s.access.Avatar(u.ID)); a != "" {
		pv.Avatar = &a
	}
	return pv, nil
}

type redeemed struct {
	Joined
	inviteID string
	stale    bool
	owner    bool
	name     string
	avatar   string
	mem      member
}

// Redeem spends one use of an invite. A signed-in caller gains the membership on their current identity;
// anyone else becomes a new user on a new device. A display invite to a room that needs approval leaves
// the user pending instead.
func (s *Service) Redeem(ctx context.Context, r Redemption) (Joined, error) {
	hash, ok := hashToken(r.Token)
	if !ok {
		return Joined{}, ErrInviteInvalid
	}
	if r.Existing != nil && r.Existing.Display != 0 {
		return Joined{}, ErrForbidden
	}
	if r.Existing == nil {
		var valid bool
		if r.Name, valid = validName(r.Name); !valid {
			return Joined{}, ErrInvalid
		}
	}
	if r.Avatar != "" && !validAvatar(r.Avatar) {
		return Joined{}, ErrInvalid
	}
	if r.Label, ok = validName(r.Label); !ok {
		r.Label = "Browser"
	}
	s.mu.Lock()
	defer s.mu.Unlock()

	var out redeemed
	err := s.st.InTx(ctx, func(q *db.Queries) error { return s.redeemTx(ctx, q, hash, r, &out) })
	if out.stale {
		_ = s.st.InTx(ctx, func(q *db.Queries) error {
			_, err := q.RevokeInvite(ctx, db.RevokeInviteParams{Now: s.nowNull(), ID: out.inviteID, RoomID: out.RoomID})
			return err
		})
	}
	if err != nil {
		return Joined{}, err
	}
	s.access.setUser(out.Principal.UserID, out.name, out.owner)
	if out.avatar != "" && out.avatar != s.access.Avatar(out.Principal.UserID) {
		s.access.setAvatar(out.Principal.UserID, out.avatar)
		if r.Existing != nil {
			s.profileChanged(out.Principal.UserID)
		}
	}
	if out.Pending {
		s.cfg.Logger.Info("join requested", "invite", out.inviteID, "user", out.Principal.UserID, "room", out.RoomID)
		return out.Joined, nil
	}
	s.access.setMember(out.RoomID, out.Principal.UserID, out.mem)
	changed := out.RoomID
	if out.owner {
		changed = 0
	}
	s.memberChanged(changed, out.Principal.UserID)
	s.cfg.Logger.Info("invite redeemed", "invite", out.inviteID, "user", out.Principal.UserID, "room", out.RoomID, "role", out.mem.role.String())
	return out.Joined, nil
}

func (s *Service) redeemTx(ctx context.Context, q *db.Queries, hash []byte, r Redemption, out *redeemed) error {
	inv, err := q.ClaimInvite(ctx, db.ClaimInviteParams{TokenHash: hash, Now: s.now().UnixMilli()})
	if errors.Is(err, sql.ErrNoRows) {
		return ErrInviteInvalid
	}
	if err != nil {
		return err
	}
	out.inviteID, out.RoomID = inv.ID, inv.RoomID
	role, _ := rules.ParseRole(inv.Role)
	out.owner = inv.Bootstrap == 1
	if err := s.checkInvite(ctx, q, inv, role, out); err != nil {
		return err
	}
	now := s.now().UnixMilli()
	who, name, avatar := r.Existing, r.Name, r.Avatar
	if out.owner && who != nil && strings.HasPrefix(who.UserID, devPrefix) {
		name, who = who.Name, nil
	}
	if inv.Forced == 1 {
		u, err := q.FirstServerOwner(ctx)
		if err != nil && !errors.Is(err, sql.ErrNoRows) {
			return err
		}
		if err == nil {
			who, avatar = &Principal{UserID: u.ID, Name: u.Name}, ""
		}
	}
	if who != nil {
		out.Principal = *who
		name = who.Name
	} else {
		out.Principal = Principal{UserID: newID("u_"), Name: name}
	}
	out.name = name
	out.Principal.ServerOwner = out.Principal.ServerOwner || out.owner
	out.avatar = avatar
	if who != nil && out.avatar != "" {
		u, err := q.GetUser(ctx, who.UserID)
		if err != nil && !errors.Is(err, sql.ErrNoRows) {
			return err
		}
		if hash, _, ok := splitPicture(u.Avatar.String); ok {
			out.avatar = pictureAvatar(hash, out.avatar)
		}
	}
	if err := q.UpsertUser(ctx, db.UpsertUserParams{ID: out.Principal.UserID, Name: name, ServerOwner: flag(out.owner), Avatar: nullString(out.avatar), CreatedAt: now}); err != nil {
		return err
	}
	if out.Pending {
		out.Pending, err = s.needsApproval(ctx, q, inv.RoomID, out.Principal.UserID)
		if err != nil {
			return err
		}
	}
	if !out.Pending {
		if out.mem, err = s.joinedMember(ctx, q, inv.RoomID, out.Principal.UserID, role); err != nil {
			return err
		}
		if err := q.UpsertMembership(ctx, db.UpsertMembershipParams{RoomID: inv.RoomID, UserID: out.Principal.UserID, Role: out.mem.role.String(), CreatedAt: now}); err != nil {
			return err
		}
		if err := q.ResolveJoinRequest(ctx, db.ResolveJoinRequestParams{Now: s.nowNull(), DecidedBy: inv.CreatedBy, RoomID: inv.RoomID, UserID: out.Principal.UserID}); err != nil {
			return err
		}
	} else if err := q.UpsertJoinRequest(ctx, db.UpsertJoinRequestParams{RoomID: inv.RoomID, UserID: out.Principal.UserID, ID: newID("r_"), CreatedAt: now}); err != nil {
		return err
	}
	if who == nil || who.DeviceID == "" {
		if out.Principal.DeviceID, out.Token, err = s.newDevice(ctx, q, out.Principal.UserID, r.Label, false); err != nil {
			return err
		}
	}
	if out.Pending {
		return s.audit(ctx, q, "join_requested", out.Principal.UserID, "", inv.RoomID, map[string]any{"invite": inv.ID})
	}
	return s.audit(ctx, q, "invite_redeemed", out.Principal.UserID, "", inv.RoomID, map[string]any{"invite": inv.ID, "role": out.mem.role.String()})
}

// checkInvite rechecks a claimed invite against server owners, its issuer and, for a display invite, the
// room's join settings, marking out pending when the room needs approval.
func (s *Service) checkInvite(ctx context.Context, q *db.Queries, inv db.ClaimInviteRow, role rules.Role, out *redeemed) error {
	if out.owner {
		if inv.Forced == 1 {
			return nil
		}
		n, err := q.CountServerOwners(ctx)
		if err != nil {
			return err
		}
		if n > 0 {
			return ErrInviteInvalid
		}
		return nil
	}
	if ok, err := s.issuerStillMay(ctx, q, inv.RoomID, inv.CreatedBy.String, role); err != nil || !ok {
		out.stale = err == nil
		return errors.Join(err, ErrInviteInvalid)
	}
	if inv.Display == 0 {
		return nil
	}
	set, err := joinSettings(ctx, q, inv.RoomID)
	if err != nil {
		return err
	}
	if set.Mode == ModeHidden {
		out.stale = true
		return ErrInviteInvalid
	}
	out.Pending = set.Approval
	return nil
}

func (s *Service) needsApproval(ctx context.Context, q *db.Queries, roomID int64, userID string) (bool, error) {
	if set, _ := s.access.effective(roomID, userID); set.Has(rules.Join) {
		return false, nil
	}
	_, err := q.GetMembership(ctx, db.GetMembershipParams{RoomID: roomID, UserID: userID})
	if errors.Is(err, sql.ErrNoRows) {
		return true, nil
	}
	return false, err
}

// joinedMember is the membership after joining with role: an existing higher role and its overrides stay.
func (s *Service) joinedMember(ctx context.Context, q *db.Queries, roomID int64, userID string, role rules.Role) (member, error) {
	cur, err := q.GetMembership(ctx, db.GetMembershipParams{RoomID: roomID, UserID: userID})
	if errors.Is(err, sql.ErrNoRows) {
		return member{role: role}, nil
	}
	if err != nil {
		return member{}, err
	}
	m, _ := s.access.member(roomID, userID)
	if curRole, _ := rules.ParseRole(cur.Role); curRole >= role {
		m.role = curRole
		return m, nil
	}
	m.role = role
	return m, nil
}

func (s *Service) issuerStillMay(ctx context.Context, q *db.Queries, roomID int64, issuer string, role rules.Role) (bool, error) {
	if issuer == "" {
		return false, nil
	}
	if set, _ := s.access.effective(roomID, issuer); !set.Has(rules.Invite) {
		return false, nil
	}
	if capRole, _ := s.access.grantCap(roomID, issuer); role > capRole {
		return false, nil
	}
	n, err := q.ActiveUserBan(ctx, db.ActiveUserBanParams{RoomID: roomID, UserID: nullString(issuer), Now: s.nowNull()})
	return n == 0, err
}
