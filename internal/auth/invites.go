package auth

import (
	"context"
	"database/sql"
	"errors"
	"strings"
	"time"

	"github.com/jpmarr/kookbox/internal/rules"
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

// Joined is the result of redeeming an invite.
type Joined struct {
	Principal Principal
	RoomID    int64
	Token     string
}

// Bootstrap issues a single-use owner link for roomID, revoking earlier ones. Unless forced, it issues
// nothing once a server owner exists.
func (s *Service) Bootstrap(ctx context.Context, roomID int64, force bool) (token string, ok bool, err error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	err = s.st.InTx(ctx, func(q *db.Queries) error {
		if !force {
			n, err := q.CountServerOwners(ctx)
			if err != nil || n > 0 {
				return err
			}
		}
		if err := q.RevokeBootstrapInvites(ctx, s.nowNull()); err != nil {
			return err
		}
		raw, hash := newToken()
		now := s.now()
		var forced int64
		if force {
			forced = 1
		}
		if err := q.InsertInvite(ctx, db.InsertInviteParams{
			ID: newID("i_"), TokenHash: hash, RoomID: roomID, Role: rules.RoleOwner.String(), Bootstrap: 1, Forced: forced,
			MaxUses: sql.NullInt64{Int64: 1, Valid: true}, ExpiresAt: now.Add(bootstrapTTL).UnixMilli(), CreatedAt: now.UnixMilli(),
		}); err != nil {
			return err
		}
		token, ok = raw, true
		return s.audit(ctx, q, "bootstrap_issued", "", "", roomID, map[string]any{"forced": force})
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
	if errors.Is(err, sql.ErrNoRows) || (err == nil && (inv.RoomID != roomID || inv.Bootstrap == 1)) {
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

// Redeem spends one use of an invite. A signed-in caller (existing) gains the membership on their
// current identity; anyone else becomes a new user on a new device named label.
func (s *Service) Redeem(ctx context.Context, raw, name, label string, existing *Principal) (Joined, error) {
	hash, ok := hashToken(raw)
	if !ok {
		return Joined{}, ErrInviteInvalid
	}
	if existing == nil {
		var valid bool
		if name, valid = validName(name); !valid {
			return Joined{}, ErrInvalid
		}
	}
	if label, ok = validName(label); !ok {
		label = "Browser"
	}
	s.mu.Lock()
	defer s.mu.Unlock()

	var (
		out      Joined
		inviteID string
		stale    bool
		role     rules.Role
		owner    bool
		newMem   member
	)
	err := s.st.InTx(ctx, func(q *db.Queries) error {
		inv, err := q.ClaimInvite(ctx, db.ClaimInviteParams{TokenHash: hash, Now: s.now().UnixMilli()})
		if errors.Is(err, sql.ErrNoRows) {
			return ErrInviteInvalid
		}
		if err != nil {
			return err
		}
		inviteID, out.RoomID = inv.ID, inv.RoomID
		role, _ = rules.ParseRole(inv.Role)
		owner = inv.Bootstrap == 1
		if owner && inv.Forced == 0 {
			n, err := q.CountServerOwners(ctx)
			if err != nil {
				return err
			}
			if n > 0 {
				return ErrInviteInvalid
			}
		}
		if !owner {
			if ok, err := s.issuerStillMay(ctx, q, inv.RoomID, inv.CreatedBy.String, role); err != nil || !ok {
				stale = err == nil
				return errors.Join(err, ErrInviteInvalid)
			}
		}
		now := s.now().UnixMilli()
		who := existing
		if owner && who != nil && strings.HasPrefix(who.UserID, devPrefix) {
			name, who = who.Name, nil
		}
		if who != nil {
			out.Principal = *who
			name = who.Name
		} else {
			out.Principal = Principal{UserID: newID("u_"), Name: name}
		}
		var ownerFlag int64
		if owner {
			ownerFlag = 1
			out.Principal.ServerOwner = true
		}
		if err := q.UpsertUser(ctx, db.UpsertUserParams{ID: out.Principal.UserID, Name: name, ServerOwner: ownerFlag, CreatedAt: now}); err != nil {
			return err
		}
		newMem, err = s.joinedMember(ctx, q, inv.RoomID, out.Principal.UserID, role)
		if err != nil {
			return err
		}
		if err := q.UpsertMembership(ctx, db.UpsertMembershipParams{RoomID: inv.RoomID, UserID: out.Principal.UserID, Role: newMem.role.String(), CreatedAt: now}); err != nil {
			return err
		}
		if who == nil || who.DeviceID == "" {
			out.Principal.DeviceID, out.Token, err = s.newDevice(ctx, q, out.Principal.UserID, label, false)
			if err != nil {
				return err
			}
		}
		return s.audit(ctx, q, "invite_redeemed", out.Principal.UserID, "", inv.RoomID, map[string]any{"invite": inv.ID, "role": newMem.role.String()})
	})
	if stale {
		_ = s.st.InTx(ctx, func(q *db.Queries) error {
			_, err := q.RevokeInvite(ctx, db.RevokeInviteParams{Now: s.nowNull(), ID: inviteID, RoomID: out.RoomID})
			return err
		})
	}
	if err != nil {
		return Joined{}, err
	}
	s.access.setUser(out.Principal.UserID, name, owner)
	s.access.setMember(out.RoomID, out.Principal.UserID, newMem)
	changed := out.RoomID
	if owner {
		changed = 0
	}
	s.memberChanged(changed, out.Principal.UserID)
	s.cfg.Logger.Info("invite redeemed", "invite", inviteID, "user", out.Principal.UserID, "room", out.RoomID, "role", newMem.role.String())
	return out, nil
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
