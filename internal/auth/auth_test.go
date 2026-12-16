package auth

import (
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func signIn(t *testing.T, d *Dev, contentType, body string) *http.Cookie {
	t.Helper()
	req := httptest.NewRequest(http.MethodPost, "/api/dev/session", strings.NewReader(body))
	req.Header.Set("Content-Type", contentType)
	rec := httptest.NewRecorder()
	d.Handler().ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("sign in: status %d: %s", rec.Code, rec.Body.String())
	}
	cookies := rec.Result().Cookies()
	if len(cookies) != 1 || cookies[0].Name != DevCookie || !cookies[0].HttpOnly || cookies[0].SameSite != http.SameSiteLaxMode {
		t.Fatalf("cookies = %+v", cookies)
	}
	return cookies[0]
}

func withCookie(c *http.Cookie) *http.Request {
	req := httptest.NewRequest(http.MethodGet, "/ws", nil)
	req.AddCookie(c)
	return req
}

func TestDevCookieRoundTrip(t *testing.T) {
	d := NewDev(false)
	for _, tc := range []struct{ contentType, body, name string }{
		{"application/json", `{"name":"  Zoë Ünïcode "}`, "Zoë Ünïcode"},
		{"application/x-www-form-urlencoded", "name=Jim", "Jim"},
	} {
		c := signIn(t, d, tc.contentType, tc.body)
		p, err := d.Authenticate(withCookie(c))
		if err != nil {
			t.Fatalf("%s: %v", tc.name, err)
		}
		if p.Name != tc.name || p.UserID != "dev:"+strings.ToLower(tc.name) {
			t.Errorf("principal = %+v", p)
		}
	}
}

func TestDevCookieTamperingRejected(t *testing.T) {
	d := NewDev(false)
	c := signIn(t, d, "application/json", `{"name":"alice"}`)
	_, tag, _ := strings.Cut(c.Value, ".")
	forged := &http.Cookie{Name: DevCookie, Value: "Ym9i." + tag}
	if _, err := d.Authenticate(withCookie(forged)); !errors.Is(err, ErrUnauthenticated) {
		t.Errorf("forged name accepted: %v", err)
	}
	if _, err := NewDev(false).Authenticate(withCookie(c)); err == nil {
		t.Error("cookie from another key accepted")
	}
	if _, err := d.Authenticate(withCookie(&http.Cookie{Name: DevCookie, Value: "garbage"})); err == nil {
		t.Error("garbage cookie accepted")
	}
}

func TestDevNameParam(t *testing.T) {
	d := NewDev(false)
	p, err := d.Authenticate(httptest.NewRequest(http.MethodGet, "/ws?dev_name=bot1", nil))
	if err != nil || p.Name != "bot1" {
		t.Fatalf("scripted: %+v %v", p, err)
	}

	browser := httptest.NewRequest(http.MethodGet, "/ws?dev_name=bot1", nil)
	browser.Header.Set("Origin", "http://example.com")
	if _, err := d.Authenticate(browser); err == nil {
		t.Error("dev_name accepted with an Origin header")
	}

	withBad := httptest.NewRequest(http.MethodGet, "/ws?dev_name=bot1", nil)
	withBad.AddCookie(&http.Cookie{Name: DevCookie, Value: "bad"})
	if _, err := d.Authenticate(withBad); err == nil {
		t.Error("dev_name used to bypass an invalid cookie")
	}

	if _, err := d.Authenticate(httptest.NewRequest(http.MethodGet, "/ws", nil)); err == nil {
		t.Error("no identity accepted")
	}
}

func TestValidName(t *testing.T) {
	for in, want := range map[string]bool{
		"a":                     true,
		"  padded  ":            true,
		"":                      false,
		"   ":                   false,
		strings.Repeat("x", 40): true,
		strings.Repeat("x", 41): false,
		"tab\there":             false,
		"bad\xffutf8":           false,
	} {
		if _, ok := ValidName(in); ok != want {
			t.Errorf("ValidName(%q) = %v, want %v", in, ok, want)
		}
	}
}

func TestDevSessionEndpoint(t *testing.T) {
	d := NewDev(true)
	h := d.Handler()

	bad := httptest.NewRecorder()
	h.ServeHTTP(bad, httptest.NewRequest(http.MethodPost, "/api/dev/session", strings.NewReader("name=")))
	if bad.Code != http.StatusBadRequest {
		t.Errorf("empty name: %d", bad.Code)
	}

	cross := httptest.NewRequest(http.MethodPost, "/api/dev/session", strings.NewReader("name=evil"))
	cross.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	cross.Header.Set("Sec-Fetch-Site", "cross-site")
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, cross)
	if rec.Code != http.StatusForbidden {
		t.Errorf("cross-site POST: %d", rec.Code)
	}

	c := signIn(t, d, "application/json", `{"name":"sec"}`)
	if !c.Secure {
		t.Error("secure cookies not marked Secure")
	}

	del := httptest.NewRecorder()
	h.ServeHTTP(del, httptest.NewRequest(http.MethodDelete, "/api/dev/session", nil))
	if del.Code != http.StatusNoContent || del.Result().Cookies()[0].MaxAge >= 0 {
		t.Errorf("delete: %d %+v", del.Code, del.Result().Cookies())
	}

	get := httptest.NewRecorder()
	h.ServeHTTP(get, httptest.NewRequest(http.MethodGet, "/api/dev/session", nil))
	if get.Code != http.StatusMethodNotAllowed {
		t.Errorf("GET: %d", get.Code)
	}
}

func TestDeny(t *testing.T) {
	if _, err := (Deny{}).Authenticate(httptest.NewRequest(http.MethodGet, "/ws", nil)); !errors.Is(err, ErrUnauthenticated) {
		t.Errorf("Deny: %v", err)
	}
}
