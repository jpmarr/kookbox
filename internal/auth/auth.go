// Package auth identifies users by device session and decides what they may do in each room.
package auth

import (
	"errors"
	"net/http"
	"strings"
	"unicode"
	"unicode/utf8"
)

// Principal is an authenticated user on one device. DeviceID is empty for dev_name identities.
type Principal struct {
	UserID      string
	Name        string
	DeviceID    string
	ServerOwner bool
}

// Errors returned by the service.
var (
	ErrUnauthenticated = errors.New("auth: unauthenticated")
	ErrRateLimited     = errors.New("auth: rate limited")
	ErrForbidden       = errors.New("auth: forbidden")
	ErrNotFound        = errors.New("auth: not found")
	ErrInvalid         = errors.New("auth: invalid request")
	ErrInviteInvalid   = errors.New("auth: invite expired, used up or revoked")
)

// Deny rejects every request.
type Deny struct{}

// Authenticate always fails.
func (Deny) Authenticate(http.ResponseWriter, *http.Request) (Principal, error) {
	return Principal{}, ErrUnauthenticated
}

// Revocation ends live connections: every socket of DeviceID, or, with no DeviceID, every socket of UserID.
type Revocation struct {
	DeviceID string
	UserID   string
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
