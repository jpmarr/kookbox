package auth

import (
	"strings"
	"sync"

	"github.com/jpmarr/kookbox/internal/rules"
)

const devPrefix = "dev:"

const (
	rankNone        = 0
	rankServerOwner = int(rules.RoleOwner) + 1
)

type member struct {
	role        rules.Role
	allow, deny rules.Set
}

type user struct {
	name        string
	avatar      string
	serverOwner bool
	display     int64
}

// Access is the in-memory view of users, memberships and overrides that permission checks read.
// Only the Service writes to it, after each commit.
type Access struct {
	devMode bool

	mu      sync.RWMutex
	users   map[string]user
	members map[int64]map[string]member
}

func newAccess(devMode bool) *Access {
	return &Access{devMode: devMode, users: map[string]user{}, members: map[int64]map[string]member{}}
}

// ForRoom returns the permissions of every user in one room.
func (a *Access) ForRoom(roomID int64) rules.Permissions { return roomAccess{a: a, room: roomID} }

// Name returns a user's display name, or "" if unknown.
func (a *Access) Name(userID string) string {
	a.mu.RLock()
	defer a.mu.RUnlock()
	return a.users[userID].name
}

// Avatar returns a user's avatar key, or "" if unset.
func (a *Access) Avatar(userID string) string {
	a.mu.RLock()
	defer a.mu.RUnlock()
	return a.users[userID].avatar
}

func (a *Access) setAvatar(id, avatar string) {
	a.mu.Lock()
	defer a.mu.Unlock()
	u := a.users[id]
	u.avatar = avatar
	a.users[id] = u
}

func (a *Access) isDev(userID string) bool { return a.devMode && strings.HasPrefix(userID, devPrefix) }

func (a *Access) serverOwner(userID string) bool {
	a.mu.RLock()
	defer a.mu.RUnlock()
	return a.users[userID].serverOwner
}

func (a *Access) effective(roomID int64, userID string) (rules.Set, int) {
	a.mu.RLock()
	defer a.mu.RUnlock()
	u := a.users[userID]
	switch {
	case u.serverOwner:
		return rules.RoleOwner.Permissions(), rankServerOwner
	case u.display != 0:
		m, ok := a.members[roomID][userID]
		if set := rules.SetOf(rules.Join) &^ m.deny; ok && roomID == u.display && set != 0 {
			return set, int(rules.RoleListener)
		}
		return 0, rankNone
	case a.isDev(userID):
		return rules.RoleOwner.Permissions(), int(rules.RoleOwner)
	}
	m, ok := a.members[roomID][userID]
	if !ok {
		return 0, rankNone
	}
	return rules.Effective(m.role, m.allow, m.deny), int(m.role)
}

// CanSearch reports whether a user may search the library: a member of some room that is not a display.
func (a *Access) CanSearch(userID string) bool {
	a.mu.RLock()
	defer a.mu.RUnlock()
	u := a.users[userID]
	switch {
	case u.display != 0:
		return false
	case u.serverOwner || a.isDev(userID):
		return true
	}
	for _, ms := range a.members {
		if _, ok := ms[userID]; ok {
			return true
		}
	}
	return false
}

func (a *Access) member(roomID int64, userID string) (member, bool) {
	a.mu.RLock()
	defer a.mu.RUnlock()
	m, ok := a.members[roomID][userID]
	return m, ok
}

func (a *Access) grantCap(roomID int64, userID string) (rules.Role, rules.Set) {
	set, rank := a.effective(roomID, userID)
	switch rank {
	case rankServerOwner:
		return rules.RoleOwner.GrantCap()
	case rankNone:
		return 0, 0
	}
	role, perms := rules.Role(rank).GrantCap()
	return role, perms & set
}

func (a *Access) setUser(id, name string, serverOwner bool) {
	a.mu.Lock()
	defer a.mu.Unlock()
	u := a.users[id]
	u.name = name
	u.serverOwner = u.serverOwner || serverOwner
	a.users[id] = u
}

func (a *Access) displayRoom(userID string) int64 {
	a.mu.RLock()
	defer a.mu.RUnlock()
	return a.users[userID].display
}

func (a *Access) setDisplay(userID string, roomID int64) {
	a.mu.Lock()
	defer a.mu.Unlock()
	u := a.users[userID]
	u.display = roomID
	a.users[userID] = u
}

func (a *Access) setMember(roomID int64, userID string, m member) {
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.members[roomID] == nil {
		a.members[roomID] = map[string]member{}
	}
	a.members[roomID][userID] = m
}

func (a *Access) removeMember(roomID int64, userID string) {
	a.mu.Lock()
	defer a.mu.Unlock()
	delete(a.members[roomID], userID)
}

type roomAccess struct {
	a    *Access
	room int64
}

func (r roomAccess) Allows(userID string, p rules.Permission) bool {
	set, _ := r.a.effective(r.room, userID)
	return set.Has(p)
}

func (r roomAccess) Role(userID string) (rules.Role, bool) {
	_, rank := r.a.effective(r.room, userID)
	switch rank {
	case rankNone:
		return 0, false
	case rankServerOwner:
		return rules.RoleOwner, true
	}
	return rules.Role(rank), true
}

func (r roomAccess) Spectator(userID string) bool { return r.a.displayRoom(userID) != 0 }

func (r roomAccess) Outranks(actorID, targetID string) bool {
	if actorID == targetID {
		return false
	}
	_, ra := r.a.effective(r.room, actorID)
	_, rt := r.a.effective(r.room, targetID)
	return ra > rt
}

// InAnyRoom reports whether a user, display or not, may currently join some room.
func (a *Access) InAnyRoom(userID string) bool {
	a.mu.RLock()
	var rooms []int64
	for id, ms := range a.members {
		if _, ok := ms[userID]; ok {
			rooms = append(rooms, id)
		}
	}
	a.mu.RUnlock()
	if a.serverOwner(userID) || a.isDev(userID) {
		return true
	}
	for _, id := range rooms {
		if set, _ := a.effective(id, userID); set.Has(rules.Join) {
			return true
		}
	}
	return false
}
