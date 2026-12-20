package main

import (
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestServiceRejectsBadAuthAndPublicIPs(t *testing.T) {
	s := &service{zone: "example.test", stateFile: filepath.Join(t.TempDir(), "s.json"),
		installs: map[string]*install{}, regs: map[string][]time.Time{}}
	mux := http.NewServeMux()
	mux.HandleFunc("POST /v1/register", s.register)
	mux.HandleFunc("PUT /v1/a", s.auth(s.setA))

	reg := httptest.NewRecorder()
	mux.ServeHTTP(reg, httptest.NewRequest(http.MethodPost, "/v1/register", nil))
	if reg.Code != http.StatusOK {
		t.Fatalf("register: %d", reg.Code)
	}
	var label string
	for l := range s.installs {
		label = l
	}
	secret := strings.Split(strings.Split(reg.Body.String(), `"secret":"`)[1], `"`)[0]

	cases := []struct {
		auth, body string
		want       int
	}{
		{label + ":wrong", `{"ip":"192.168.1.20"}`, http.StatusUnauthorized},
		{"other:" + secret, `{"ip":"192.168.1.20"}`, http.StatusUnauthorized},
		{label + ":" + secret, `{"ip":"8.8.8.8"}`, http.StatusBadRequest},
		{label + ":" + secret, `{"ip":"127.0.0.1"}`, http.StatusBadRequest},
		{label + ":" + secret, `{"ip":"fd00::1"}`, http.StatusBadRequest},
	}
	for _, c := range cases {
		req := httptest.NewRequest(http.MethodPut, "/v1/a", strings.NewReader(c.body))
		req.Header.Set("Authorization", "Bearer "+c.auth)
		rec := httptest.NewRecorder()
		mux.ServeHTTP(rec, req)
		if rec.Code != c.want {
			t.Errorf("%s %s: got %d, want %d", c.auth[:4], c.body, rec.Code, c.want)
		}
	}

	for range regsPerIPPerDay - 1 {
		mux.ServeHTTP(httptest.NewRecorder(), httptest.NewRequest(http.MethodPost, "/v1/register", nil))
	}
	over := httptest.NewRecorder()
	mux.ServeHTTP(over, httptest.NewRequest(http.MethodPost, "/v1/register", nil))
	if over.Code != http.StatusTooManyRequests {
		t.Errorf("registration over the limit: got %d", over.Code)
	}
}
