// Package auth identifies the user behind an HTTP request.
package auth

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"mime"
	"net/http"
	"strings"
	"unicode"
	"unicode/utf8"
)

// Principal is an authenticated user.
type Principal struct {
	UserID string
	Name   string
}

// ErrUnauthenticated means the request carries no valid identity.
var ErrUnauthenticated = errors.New("auth: unauthenticated")

// Deny rejects every request.
type Deny struct{}

// Authenticate always fails.
func (Deny) Authenticate(*http.Request) (Principal, error) {
	return Principal{}, ErrUnauthenticated
}

const (
	// DevCookie holds the signed display name for dev sessions.
	DevCookie = "kookbox_dev"
	// DevNameParam lets scripted clients without cookies or an Origin name themselves.
	DevNameParam = "dev_name"
	maxNameRunes = 40
)

// Dev is a name-only identity for development, signed with a per-process key.
type Dev struct {
	key           []byte
	secureCookies bool
}

// NewDev returns a Dev authenticator with a fresh random signing key.
func NewDev(secureCookies bool) *Dev {
	key := make([]byte, 32)
	_, _ = rand.Read(key)
	return &Dev{key: key, secureCookies: secureCookies}
}

// Authenticate accepts a valid dev cookie, or the dev_name query parameter
// on requests that carry neither a cookie nor an Origin header.
func (d *Dev) Authenticate(r *http.Request) (Principal, error) {
	if c, err := r.Cookie(DevCookie); err == nil {
		name, ok := d.verify(c.Value)
		if !ok {
			return Principal{}, ErrUnauthenticated
		}
		return devPrincipal(name), nil
	}
	if r.Header.Get("Origin") != "" {
		return Principal{}, ErrUnauthenticated
	}
	name, ok := ValidName(r.URL.Query().Get(DevNameParam))
	if !ok {
		return Principal{}, ErrUnauthenticated
	}
	return devPrincipal(name), nil
}

// Handler serves POST (sign in) and DELETE (sign out) for dev sessions.
func (d *Dev) Handler() http.Handler {
	return http.NewCrossOriginProtection().Handler(http.HandlerFunc(d.serveSession))
}

func (d *Dev) serveSession(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store")
	switch r.Method {
	case http.MethodPost:
		name, ok := ValidName(requestName(w, r))
		if !ok {
			http.Error(w, "name must be 1-40 printable characters", http.StatusBadRequest)
			return
		}
		http.SetCookie(w, d.cookie(r, d.sign(name), 0))
		w.Header().Set("Content-Type", "application/json")
		p := devPrincipal(name)
		_ = json.NewEncoder(w).Encode(map[string]string{"userId": p.UserID, "name": p.Name})
	case http.MethodDelete:
		http.SetCookie(w, d.cookie(r, "", -1))
		w.WriteHeader(http.StatusNoContent)
	default:
		w.Header().Set("Allow", "POST, DELETE")
		http.Error(w, http.StatusText(http.StatusMethodNotAllowed), http.StatusMethodNotAllowed)
	}
}

func requestName(w http.ResponseWriter, r *http.Request) string {
	r.Body = http.MaxBytesReader(w, r.Body, 1<<10)
	if mt, _, _ := mime.ParseMediaType(r.Header.Get("Content-Type")); mt == "application/json" {
		var body struct {
			Name string `json:"name"`
		}
		if json.NewDecoder(r.Body).Decode(&body) != nil {
			return ""
		}
		return body.Name
	}
	return r.PostFormValue("name")
}

func (d *Dev) cookie(r *http.Request, value string, maxAge int) *http.Cookie {
	return &http.Cookie{
		Name:     DevCookie,
		Value:    value,
		Path:     "/",
		MaxAge:   maxAge,
		HttpOnly: true,
		Secure:   d.secureCookies || r.TLS != nil,
		SameSite: http.SameSiteLaxMode,
	}
}

func (d *Dev) mac(name string) []byte {
	m := hmac.New(sha256.New, d.key)
	m.Write([]byte(name))
	return m.Sum(nil)
}

func (d *Dev) sign(name string) string {
	enc := base64.RawURLEncoding
	return enc.EncodeToString([]byte(name)) + "." + enc.EncodeToString(d.mac(name))
}

func (d *Dev) verify(value string) (string, bool) {
	encName, encTag, ok := strings.Cut(value, ".")
	if !ok {
		return "", false
	}
	enc := base64.RawURLEncoding
	name, err := enc.DecodeString(encName)
	if err != nil {
		return "", false
	}
	tag, err := enc.DecodeString(encTag)
	if err != nil || !hmac.Equal(tag, d.mac(string(name))) {
		return "", false
	}
	return ValidName(string(name))
}

// ValidName trims s and reports whether it is a usable display name.
func ValidName(s string) (string, bool) {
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

func devPrincipal(name string) Principal {
	return Principal{UserID: "dev:" + strings.ToLower(name), Name: name}
}
