package auth

import (
	"context"
	"database/sql"
	"errors"
	"slices"
	"strings"
	"time"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store/db"
)

// Member is one user's membership of a room.
type Member struct {
	UserID        string  `json:"userId"`
	Name          string  `json:"name"`
	Avatar        *string `json:"avatar"`
	Description   string  `json:"description,omitempty"`
	Display       bool    `json:"display,omitempty"`
	PublicRatings bool    `json:"publicRatings,omitempty"`
	// Former is a user with no membership who is still banned from the room.
	Former      bool            `json:"former,omitempty"`
	Role        string          `json:"role"`
	Overrides   map[string]bool `json:"overrides,omitempty"`
	Permissions []string        `json:"permissions"`
	Devices     []Device        `json:"devices,omitempty"`
	Manage      *Manage         `json:"manage,omitempty"`
}

// Manage is what the caller may do to one member.
type Manage struct {
	Ban       bool     `json:"ban,omitempty"`
	Edit      bool     `json:"edit,omitempty"`
	Roles     []string `json:"roles,omitempty"`
	Grantable []string `json:"grantable,omitempty"`
}

// Device is one signed-in device of a user.
type Device struct {
	ID         string    `json:"id"`
	Label      string    `json:"label"`
	CreatedAt  time.Time `json:"createdAt"`
	LastSeenAt time.Time `json:"lastSeenAt"`
	Current    bool      `json:"current,omitempty"`
}

// MemberChange is a role and override update. A nil override value clears it.
type MemberChange struct {
	Role      *rules.Role
	Overrides map[rules.Permission]*bool
}

func permissionNames(set rules.Set) []string {
	ps := set.List()
	out := make([]string, len(ps))
	for i, p := range ps {
		out[i] = p.String()
	}
	return out
}

// ListMembers lists a room's members; server owners also see each member's devices.
func (s *Service) ListMembers(ctx context.Context, actor Principal, roomID int64) ([]Member, error) {
	if err := s.authorize(ctx, actor, roomID, rules.Join); err != nil {
		return nil, err
	}
	rows, err := s.st.ListMemberships(ctx)
	if err != nil {
		return nil, err
	}
	users, err := s.st.ListUsers(ctx)
	if err != nil {
		return nil, err
	}
	byID := make(map[string]db.User, len(users))
	for _, u := range users {
		byID[u.ID] = u
	}
	withDevices := s.access.serverOwner(actor.UserID)
	manage := s.manageFor(actor, roomID)
	var out []Member
	listed := map[string]bool{}
	for _, r := range rows {
		if r.RoomID != roomID {
			continue
		}
		listed[r.UserID] = true
		u := byID[r.UserID]
		mem := Member{UserID: r.UserID, Name: s.access.Name(r.UserID), Avatar: avatarJSON(u.Avatar)}
		if actor.Display != 0 {
			out = append(out, mem)
			continue
		}
		m, _ := s.access.member(roomID, r.UserID)
		set, _ := s.access.effective(roomID, r.UserID)
		mem.Description, mem.Display, mem.PublicRatings = u.Description, s.access.displayRoom(r.UserID) != 0, u.PublicRatings == 1
		mem.Role, mem.Permissions, mem.Manage = m.role.String(), permissionNames(set), manage(r.UserID)
		for _, p := range m.allow.List() {
			mem.Overrides = setOverride(mem.Overrides, p, true)
		}
		for _, p := range m.deny.List() {
			mem.Overrides = setOverride(mem.Overrides, p, false)
		}
		if withDevices {
			if mem.Devices, err = s.devices(ctx, r.UserID, ""); err != nil {
				return nil, err
			}
		}
		out = append(out, mem)
	}
	if actor.Display != 0 {
		return out, nil
	}
	bans, err := s.st.ListBans(ctx, roomID)
	if err != nil {
		return nil, err
	}
	now := s.now().UnixMilli()
	for _, b := range bans {
		id := b.UserID.String
		u, known := byID[id]
		if !b.UserID.Valid || listed[id] || !known || (b.Until.Valid && b.Until.Int64 <= now) {
			continue
		}
		listed[id] = true
		out = append(out, Member{UserID: id, Name: u.Name, Avatar: avatarJSON(u.Avatar), Description: u.Description,
			Former: true, Permissions: []string{}, Manage: manage(id).banOnly()})
	}
	return out, nil
}

func (s *Service) manageFor(actor Principal, roomID int64) func(target string) *Manage {
	ra := s.access.ForRoom(roomID)
	canBan, canEdit := ra.Allows(actor.UserID, rules.BanUser), ra.Allows(actor.UserID, rules.ManageMembers)
	capRole, capSet := s.access.grantCap(roomID, actor.UserID)
	canEdit = canEdit && capRole >= rules.RoleListener
	var roles []string
	for r := rules.RoleListener; r <= capRole; r++ {
		roles = append(roles, r.String())
	}
	grantable := permissionNames(capSet)
	return func(target string) *Manage {
		if !ra.Outranks(actor.UserID, target) {
			return nil
		}
		m := &Manage{Ban: canBan, Edit: canEdit}
		if canEdit {
			m.Roles, m.Grantable = roles, grantable
		}
		if !m.Ban && !m.Edit {
			return nil
		}
		return m
	}
}

func (m *Manage) banOnly() *Manage {
	if m == nil || !m.Ban {
		return nil
	}
	return &Manage{Ban: true}
}

func grantsWithin(old, next member, capSet rules.Set) bool {
	before := rules.Effective(old.role, old.allow, old.deny)
	for _, p := range rules.Effective(next.role, next.allow, next.deny).List() {
		if !before.Has(p) && !capSet.Has(p) {
			return false
		}
	}
	return true
}

func setOverride(m map[string]bool, p rules.Permission, v bool) map[string]bool {
	if m == nil {
		m = map[string]bool{}
	}
	m[p.String()] = v
	return m
}

// SetMember changes a member's role and overrides, or adds a known user to the room.
func (s *Service) SetMember(ctx context.Context, actor Principal, roomID int64, userID string, ch MemberChange) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.manage(ctx, actor, roomID, userID); err != nil {
		return err
	}
	lost, err := s.lostAccess(ctx, userID, roomID)
	if err != nil {
		return err
	}
	if _, err := s.st.GetUser(ctx, userID); errors.Is(err, sql.ErrNoRows) {
		return ErrNotFound
	} else if err != nil {
		return err
	}
	capRole, capSet := s.access.grantCap(roomID, actor.UserID)
	old, existed := s.access.member(roomID, userID)
	next := old
	if ch.Role != nil {
		if *ch.Role < rules.RoleListener || *ch.Role > rules.RoleOwner {
			return ErrInvalid
		}
		next.role = *ch.Role
	}
	if !existed && ch.Role == nil {
		next.role = rules.RoleListener
	}
	if next.role > capRole {
		return ErrForbidden
	}
	demoted := existed && next.role < old.role
	if demoted {
		next.allow, next.deny = 0, 0
	}
	for p, v := range ch.Overrides {
		if p < 1 || p > rules.ManageRoom {
			return ErrInvalid
		}
		granting := (v != nil && *v) || (v == nil && next.deny.Has(p))
		if granting && !capSet.Has(p) {
			return ErrForbidden
		}
		next.allow, next.deny = next.allow.Without(p), next.deny.Without(p)
		if v != nil && *v {
			next.allow = next.allow.With(p)
		} else if v != nil {
			next.deny = next.deny.With(p)
		}
	}
	if demoted && !grantsWithin(old, next, capSet) {
		return ErrForbidden
	}
	var revoked []string
	err = s.st.InTx(ctx, func(q *db.Queries) error {
		var err error
		if revoked, err = s.displaysLost(ctx, q, roomID, userID, &next); err != nil {
			return err
		}
		if err := q.UpsertMembership(ctx, db.UpsertMembershipParams{RoomID: roomID, UserID: userID, Role: next.role.String(), CreatedAt: s.now().UnixMilli()}); err != nil {
			return err
		}
		if err := q.ClearOverrides(ctx, db.ClearOverridesParams{RoomID: roomID, UserID: userID}); err != nil {
			return err
		}
		for _, p := range next.allow.List() {
			if err := q.SetOverride(ctx, db.SetOverrideParams{RoomID: roomID, UserID: userID, Permission: p.String(), Allow: 1}); err != nil {
				return err
			}
		}
		for _, p := range next.deny.List() {
			if err := q.SetOverride(ctx, db.SetOverrideParams{RoomID: roomID, UserID: userID, Permission: p.String(), Allow: 0}); err != nil {
				return err
			}
		}
		if err := s.revokeInvitesAbove(ctx, q, roomID, userID, next); err != nil {
			return err
		}
		return s.audit(ctx, q, "role_changed", actor.UserID, userID, roomID, map[string]any{"role": next.role.String(), "allow": permissionNames(next.allow), "deny": permissionNames(next.deny)})
	})
	if err != nil {
		return err
	}
	s.access.setMember(roomID, userID, next)
	s.memberChanged(roomID, userID)
	if old.role != 0 && !rules.Effective(next.role, next.allow, next.deny).Has(rules.Join) {
		s.publish(lost)
	}
	s.afterDisplaysLost(ctx, roomID, userID, revoked)
	return nil
}

func (s *Service) revokeInvitesAbove(ctx context.Context, q *db.Queries, roomID int64, userID string, m member) error {
	set := rules.Effective(m.role, m.allow, m.deny)
	capRole, _ := m.role.GrantCap()
	if !set.Has(rules.Invite) {
		capRole = 0
	}
	var above []string
	for r := capRole + 1; r <= rules.RoleOwner; r++ {
		if r >= rules.RoleListener {
			above = append(above, r.String())
		}
	}
	if len(above) == 0 {
		return nil
	}
	return q.RevokeIssuedInvitesAbove(ctx, db.RevokeIssuedInvitesAboveParams{Now: s.nowNull(), RoomID: roomID, UserID: nullString(userID), Roles: above})
}

// RemoveMember removes a user from a room, revokes their invites there and ends their connections.
func (s *Service) RemoveMember(ctx context.Context, actor Principal, roomID int64, userID string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.manage(ctx, actor, roomID, userID); err != nil {
		return err
	}
	lost, err := s.lostAccess(ctx, userID, roomID)
	if err != nil {
		return err
	}
	var revoked []string
	err = s.st.InTx(ctx, func(q *db.Queries) error {
		var err error
		if revoked, err = s.displaysLost(ctx, q, roomID, userID, nil); err != nil {
			return err
		}
		if err := q.CancelJoinRequest(ctx, db.CancelJoinRequestParams{Now: s.nowNull(), DecidedBy: nullString(actor.UserID), RoomID: roomID, UserID: userID}); err != nil {
			return err
		}
		n, err := q.DeleteMembership(ctx, db.DeleteMembershipParams{RoomID: roomID, UserID: userID})
		if err != nil {
			return err
		}
		if n == 0 {
			return ErrNotFound
		}
		if err := q.RevokeAllIssuedInvites(ctx, db.RevokeAllIssuedInvitesParams{Now: s.nowNull(), RoomID: roomID, UserID: nullString(userID)}); err != nil {
			return err
		}
		return s.audit(ctx, q, "member_removed", actor.UserID, userID, roomID, nil)
	})
	if err != nil {
		return err
	}
	s.access.removeMember(roomID, userID)
	s.memberChanged(roomID, userID)
	s.publish(lost)
	s.afterDisplaysLost(ctx, roomID, userID, revoked)
	return nil
}

func (s *Service) afterDisplaysLost(ctx context.Context, roomID int64, userID string, revoked []string) {
	s.publishDevices(revoked)
	if err := s.dropJoinCodeIfLapsed(ctx, roomID, userID); err != nil {
		s.cfg.Logger.Warn("dropping a lapsed join code failed", "room", roomID, "issuer", userID, "err", err)
	}
}

func (s *Service) lostAccess(ctx context.Context, userID string, roomID int64) (Revocation, error) {
	slug, err := s.st.GetRoomSlug(ctx, roomID)
	if errors.Is(err, sql.ErrNoRows) {
		return Revocation{}, ErrNotFound
	}
	return Revocation{UserID: userID, RoomID: roomID, Room: slug}, err
}

func (s *Service) manage(ctx context.Context, actor Principal, roomID int64, target string) error {
	if err := s.authorize(ctx, actor, roomID, rules.ManageMembers); err != nil {
		return err
	}
	if !s.access.ForRoom(roomID).Outranks(actor.UserID, target) {
		return ErrForbidden
	}
	return nil
}

func (s *Service) devices(ctx context.Context, userID, current string) ([]Device, error) {
	rows, err := s.st.ListUserDevices(ctx, db.ListUserDevicesParams{UserID: userID, Now: s.now().UnixMilli()})
	if err != nil {
		return nil, err
	}
	out := make([]Device, 0, len(rows))
	for _, r := range rows {
		out = append(out, Device{ID: r.ID, Label: r.Label, CreatedAt: time.UnixMilli(r.CreatedAt), LastSeenAt: time.UnixMilli(r.LastSeenAt), Current: r.ID == current})
	}
	return out, nil
}

// MyDevices lists the actor's active devices.
func (s *Service) MyDevices(ctx context.Context, actor Principal) ([]Device, error) {
	return s.devices(ctx, actor.UserID, actor.DeviceID)
}

// RevokeDevice signs a device out. Only its own user or a server owner may; owner, if set, must own it.
func (s *Service) RevokeDevice(ctx context.Context, actor Principal, owner, deviceID string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	d, err := s.st.GetDevice(ctx, deviceID)
	if errors.Is(err, sql.ErrNoRows) || (err == nil && (d.RevokedAt.Valid || (owner != "" && d.UserID != owner))) {
		return ErrNotFound
	}
	if err != nil {
		return err
	}
	if d.UserID != actor.UserID && !s.access.serverOwner(actor.UserID) {
		return ErrNotFound
	}
	err = s.st.InTx(ctx, func(q *db.Queries) error {
		if _, err := q.RevokeDevice(ctx, db.RevokeDeviceParams{Now: s.nowNull(), ID: deviceID}); err != nil {
			return err
		}
		return s.audit(ctx, q, "device_revoked", actor.UserID, d.UserID, 0, map[string]any{"device": deviceID})
	})
	if err != nil {
		return err
	}
	s.publish(Revocation{DeviceID: deviceID, UserID: d.UserID})
	return nil
}

// Rooms lists the slugs the actor may join with their role and permissions.
func (s *Service) Rooms(ctx context.Context, actor Principal) ([]RoomAccess, error) {
	rows, err := s.st.ListRooms(ctx)
	if err != nil {
		return nil, err
	}
	var out []RoomAccess
	for _, r := range rows {
		set, rank := s.access.effective(r.ID, actor.UserID)
		if !set.Has(rules.Join) {
			continue
		}
		role := rules.Role(min(rank, int(rules.RoleOwner)))
		grant, err := s.canGrantListener(ctx, r.ID, actor.UserID, set)
		if err != nil {
			return nil, err
		}
		out = append(out, RoomAccess{
			Slug: r.Slug, Name: r.Name, Role: role.String(), Permissions: permissionNames(set), CanGrantListener: grant,
		})
	}
	slices.SortFunc(out, func(a, b RoomAccess) int { return strings.Compare(a.Slug, b.Slug) })
	return out, nil
}

func (s *Service) canGrantListener(ctx context.Context, roomID int64, userID string, set rules.Set) (bool, error) {
	if capRole, _ := s.access.grantCap(roomID, userID); !set.Has(rules.Invite) || capRole < rules.RoleListener {
		return false, nil
	}
	banned, err := s.banned(ctx, roomID, userID)
	return !banned, err
}

// RoomAccess is what a user may do in one room.
type RoomAccess struct {
	Slug        string   `json:"slug"`
	Name        string   `json:"name"`
	Role        string   `json:"role"`
	Permissions []string `json:"permissions"`
	// CanGrantListener reports whether the user may invite or admit listeners.
	CanGrantListener bool `json:"canGrantListener"`
}
