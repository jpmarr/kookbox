package rules

import "fmt"

var permissionNames = [...]string{
	RequestTrack:                   "request_track",
	RequestAlbum:                   "request_album",
	RequestLocked:                  "request_locked",
	RequestConsecutiveArtistTracks: "request_consecutive_artist_tracks",
	Skip:                           "skip",
	Vote:                           "vote",
	Transport:                      "transport",
	Volume:                         "volume",
	BanUser:                        "ban_user",
	BanTrack:                       "ban_track",
	Join:                           "join",
	Invite:                         "invite",
	ManageMembers:                  "manage_members",
	ManageRoom:                     "manage_room",
	ModerateDedications:            "moderate_dedications",
}

// Valid reports whether p names a known permission.
func (p Permission) Valid() bool { return p >= 1 && p <= lastPermission }

// String returns the permission's stable name.
func (p Permission) String() string {
	if !p.Valid() {
		return fmt.Sprintf("permission(%d)", int(p))
	}
	return permissionNames[p]
}

// ParsePermission parses a stable permission name.
func ParsePermission(s string) (Permission, bool) {
	for p := Permission(1); p <= lastPermission; p++ {
		if permissionNames[p] == s {
			return p, true
		}
	}
	return 0, false
}

// AllPermissions lists every permission in order.
func AllPermissions() []Permission {
	out := make([]Permission, 0, lastPermission)
	for p := Permission(1); p <= lastPermission; p++ {
		out = append(out, p)
	}
	return out
}

// Set is a set of permissions.
type Set uint64

// SetOf returns the set holding ps.
func SetOf(ps ...Permission) Set {
	var s Set
	for _, p := range ps {
		s |= 1 << p
	}
	return s
}

// Has reports whether p is in s.
func (s Set) Has(p Permission) bool { return p >= 1 && p <= lastPermission && s&(1<<p) != 0 }

// With returns s plus p.
func (s Set) With(p Permission) Set { return s | SetOf(p) }

// Without returns s minus p.
func (s Set) Without(p Permission) Set { return s &^ SetOf(p) }

// List returns the permissions in s in order.
func (s Set) List() []Permission {
	var out []Permission
	for _, p := range AllPermissions() {
		if s.Has(p) {
			out = append(out, p)
		}
	}
	return out
}

// Role is a member's rank in a room.
type Role int

// Roles, lowest rank first.
const (
	RoleListener Role = iota + 1
	RoleDJ
	RoleModerator
	RoleOwner
)

var roleNames = [...]string{RoleListener: "listener", RoleDJ: "dj", RoleModerator: "moderator", RoleOwner: "owner"}

// String returns the role's stable name.
func (r Role) String() string {
	if r < RoleListener || r > RoleOwner {
		return fmt.Sprintf("role(%d)", int(r))
	}
	return roleNames[r]
}

// ParseRole parses a stable role name.
func ParseRole(s string) (Role, bool) {
	for r := RoleListener; r <= RoleOwner; r++ {
		if roleNames[r] == s {
			return r, true
		}
	}
	return 0, false
}

var (
	listenerSet  = SetOf(Join, RequestTrack, RequestAlbum, Vote)
	djSet        = listenerSet | SetOf(Skip, RequestLocked, RequestConsecutiveArtistTracks, Transport, Volume)
	moderatorSet = djSet | SetOf(BanUser, BanTrack, Invite, ManageMembers, ModerateDedications)
	ownerSet     = moderatorSet | SetOf(ManageRoom)
)

// Permissions returns the role's default permissions.
func (r Role) Permissions() Set {
	switch r {
	case RoleListener:
		return listenerSet
	case RoleDJ:
		return djSet
	case RoleModerator:
		return moderatorSet
	case RoleOwner:
		return ownerSet
	}
	return 0
}

// GrantCap is the highest role r may grant, and the permissions it may grant through overrides.
func (r Role) GrantCap() (Role, Set) {
	switch r {
	case RoleModerator:
		return RoleDJ, djSet
	case RoleOwner:
		return RoleOwner, ownerSet
	}
	return 0, 0
}

// Effective applies allow and deny overrides to a role's permissions; deny wins.
func Effective(r Role, allow, deny Set) Set {
	return (r.Permissions() | allow) &^ deny
}
