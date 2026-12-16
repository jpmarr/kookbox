// Package auth identifies users by device session and decides what they may do in each room.
package auth

import (
	"errors"
	"fmt"
	"net/http"
	"strings"
	"unicode"
	"unicode/utf8"
)

// Principal is an authenticated user on one device. DeviceID is empty for dev_name identities.
// Display is the room of a paired display device, which may only watch that room.
type Principal struct {
	UserID      string
	Name        string
	DeviceID    string
	ServerOwner bool
	Display     int64
}

// Errors returned by the service.
var (
	ErrUnauthenticated = errors.New("auth: unauthenticated")
	ErrRateLimited     = errors.New("auth: rate limited")
	ErrForbidden       = errors.New("auth: forbidden")
	ErrNotFound        = errors.New("auth: not found")
	ErrInvalid         = errors.New("auth: invalid request")
	ErrInviteInvalid   = errors.New("auth: invite expired, used up or revoked")
	ErrConflict        = errors.New("auth: conflicting state")
)

var errDisplayLapsed = fmt.Errorf("%w: the display's pairer may no longer invite", ErrUnauthenticated)

// Deny rejects every request.
type Deny struct{}

// Authenticate always fails.
func (Deny) Authenticate(http.ResponseWriter, *http.Request) (Principal, error) {
	return Principal{}, ErrUnauthenticated
}

// Revocation ends live connections: every connection of DeviceID, or, with no DeviceID, UserID's
// connections to the room RoomID (slug Room).
type Revocation struct {
	DeviceID string
	UserID   string
	RoomID   int64
	Room     string
}

// Ends reports whether the revocation ends a connection by userID on deviceID to roomID (slug room).
func (r Revocation) Ends(deviceID, userID string, roomID int64, room string) bool {
	if r.DeviceID != "" {
		return deviceID == r.DeviceID
	}
	return userID == r.UserID && ((r.RoomID != 0 && roomID == r.RoomID) || (r.Room != "" && room == r.Room))
}

const maxNameRunes = 40

func validName(s string) (string, bool) {
	s = strings.TrimSpace(s)
	n := utf8.RuneCountInString(s)
	if n == 0 || n > maxNameRunes || !utf8.ValidString(s) {
		return "", false
	}
	for _, r := range s {
		if unicode.IsControl(r) {
			return "", false
		}
	}
	return s, true
}
