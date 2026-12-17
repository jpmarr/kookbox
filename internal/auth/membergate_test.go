package auth

import (
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/jpmarr/kookbox/internal/rules"
)

func TestMemberGate(t *testing.T) {
	f := newFixture(t)
	owner, ownerTok := f.owner()
	lis, lisTok := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	_, displayTok := f.display(owner, f.room)
	gate := f.svc.MemberGate(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(http.StatusOK) }))
	get := func(cookie string) int {
		req := httptest.NewRequest(http.MethodGet, "/art/local/1", nil)
		if cookie != "" {
			req.AddCookie(&http.Cookie{Name: insecureCookie, Value: cookie})
		}
		rec := httptest.NewRecorder()
		gate.ServeHTTP(rec, req)
		return rec.Code
	}
	if c := get(""); c != http.StatusUnauthorized {
		t.Errorf("anonymous: %d", c)
	}
	for name, tok := range map[string]string{"owner": ownerTok, "listener": lisTok, "display": displayTok} {
		if c := get(tok); c != http.StatusOK {
			t.Errorf("%s: %d", name, c)
		}
	}
	if err := f.svc.RemoveMember(t.Context(), owner, f.room, lis.UserID); err != nil {
		t.Fatal(err)
	}
	if c := get(lisTok); c != http.StatusForbidden {
		t.Errorf("removed member: %d", c)
	}
}

func TestMemberGateHonoursJoinDenial(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	lis, lisTok := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	no := false
	if err := f.svc.SetMember(t.Context(), owner, f.room, lis.UserID, MemberChange{Overrides: map[rules.Permission]*bool{rules.Join: &no}}); err != nil {
		t.Fatal(err)
	}
	gate := f.svc.MemberGate(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(http.StatusOK) }))
	req := httptest.NewRequest(http.MethodGet, "/art/local/1", nil)
	req.AddCookie(&http.Cookie{Name: insecureCookie, Value: lisTok})
	rec := httptest.NewRecorder()
	gate.ServeHTTP(rec, req)
	if rec.Code != http.StatusForbidden {
		t.Fatalf("member denied Join: %d", rec.Code)
	}
}
