package auth

import (
	"encoding/json"
	"errors"
	"net/http"
	"testing"
)

func (f *fixture) rpIDs() map[string]*string {
	f.t.Helper()
	rows, err := f.st.DB.QueryContext(f.t.Context(), `SELECT id, rp_id FROM passkeys`)
	if err != nil {
		f.t.Fatal(err)
	}
	defer rows.Close()
	out := map[string]*string{}
	for rows.Next() {
		var id string
		var rp *string
		if err := rows.Scan(&id, &rp); err != nil {
			f.t.Fatal(err)
		}
		out[id] = rp
	}
	return out
}

func (f *fixture) setRPID(id string, rp any) {
	f.t.Helper()
	if _, err := f.st.DB.ExecContext(f.t.Context(), `UPDATE passkeys SET rp_id = ? WHERE id = ?`, rp, id); err != nil {
		f.t.Fatal(err)
	}
}

func (f *fixture) at(publicURL string) *fixture {
	f.t.Helper()
	g := *f
	var err error
	g.svc, err = New(f.t.Context(), Config{Store: f.st, InsecureCookies: true, Now: f.clk.Now, Logger: discard(), PublicURL: publicURL})
	if err != nil {
		f.t.Fatal(err)
	}
	g.h = g.svc.Handler()
	return &g
}

func TestPasskeyRecordsItsRelyingParty(t *testing.T) {
	f := newPasskeyFixture(t)
	owner, _ := f.owner()
	a := newAuthenticator(t)
	pk := f.register(owner, a, "Laptop")
	if rp := f.rpIDs()[pk.ID]; rp == nil || *rp != testRP {
		t.Fatalf("registered rp_id %v", rp)
	}

	f.setRPID(pk.ID, nil)
	a.rpID = "elsewhere.test"
	if _, err := f.passkeySignIn(a, nil, false); !errors.Is(err, ErrPasskeyInvalid) {
		t.Fatalf("foreign assertion: %v", err)
	}
	if rp := f.rpIDs()[pk.ID]; rp != nil {
		t.Fatalf("failed sign-in set rp_id %q", *rp)
	}
	a.rpID = testRP
	if _, err := f.passkeySignIn(a, nil, false); err != nil {
		t.Fatal(err)
	}
	if rp := f.rpIDs()[pk.ID]; rp == nil || *rp != testRP {
		t.Fatalf("sign-in did not learn rp_id: %v", rp)
	}

	f.setRPID(pk.ID, "elsewhere.test")
	if _, err := f.passkeySignIn(a, nil, false); !errors.Is(err, ErrPasskeyInvalid) {
		t.Fatalf("sign-in with a passkey recorded for another host: %v", err)
	}
	if rp := f.rpIDs()[pk.ID]; rp == nil || *rp != "elsewhere.test" {
		t.Fatalf("foreign rp_id reassigned: %v", rp)
	}
	pks, err := f.svc.ListPasskeys(t.Context(), owner)
	if err != nil || len(pks) != 1 || pks[0].OtherAddress != "elsewhere.test" {
		t.Fatalf("list %+v %v", pks, err)
	}
}

func TestLastSignInCountsOnlyConfirmedPasskeys(t *testing.T) {
	f := newPasskeyFixture(t)
	owner, cookie := f.owner()
	pk := f.register(owner, newAuthenticator(t), "Laptop")
	for _, c := range []struct {
		name        string
		rp          any
		want        error
		unconfirmed bool
	}{
		{"confirmed", testRP, nil, false},
		{"unknown", nil, errLastSignInUnconfirmed, true},
		{"other host", "elsewhere.test", errLastSignIn, false},
	} {
		f.setRPID(pk.ID, c.rp)
		err := f.svc.keepsAWayIn(t.Context(), f.st.Queries, owner.UserID)
		if !errors.Is(err, c.want) || errors.Is(err, errLastSignInUnconfirmed) != c.unconfirmed {
			t.Errorf("%s: %v", c.name, err)
		}
		if c.want == nil {
			continue
		}
		rec := f.do(http.MethodPost, "/api/display/pair/self", cookie, `{"room":"main","as":"`+owner.UserID+`"}`)
		var body map[string]any
		if json.Unmarshal(rec.Body.Bytes(), &body) != nil || rec.Code != http.StatusConflict || body["lastSignIn"] != true || body["unconfirmedPasskeys"] != c.unconfirmed {
			t.Errorf("%s over http: %d %s", c.name, rec.Code, rec.Body)
		}
	}
	f.register(owner, newAuthenticator(t), "Phone")
	if err := f.svc.keepsAWayIn(t.Context(), f.st.Queries, owner.UserID); err != nil {
		t.Errorf("mixed set: %v", err)
	}
}

func TestPasskeysAfterAHostSwitch(t *testing.T) {
	f := newPasskeyFixture(t)
	owner, cookie := f.owner()
	pk := f.register(owner, newAuthenticator(t), "Laptop")
	count := func(g *fixture) int64 {
		t.Helper()
		var me Me
		if rec := g.do(http.MethodGet, "/api/me", cookie, ""); rec.Code != http.StatusOK || json.Unmarshal(rec.Body.Bytes(), &me) != nil {
			t.Fatalf("me %d %s", rec.Code, rec.Body)
		}
		return me.PasskeyCount
	}
	if n := count(f); n != 1 {
		t.Fatalf("count before switch %d", n)
	}

	moved := f.at("https://Kook.Example:8443")
	moved.host = "kook.example:8443"
	if got := moved.svc.rpID(); got != "kook.example" {
		t.Fatalf("rp id %q", got)
	}
	if n := count(moved); n != 0 {
		t.Errorf("count after switch %d", n)
	}
	if _, err := moved.svc.SelfPairDisplay(t.Context(), owner, f.room, owner.UserID, false); !errors.Is(err, errLastSignIn) {
		t.Errorf("orphaned passkey kept a way in: %v", err)
	}
	pks, err := moved.svc.ListPasskeys(t.Context(), owner)
	if err != nil || len(pks) != 1 || pks[0].ID != pk.ID || pks[0].OtherAddress != testRP {
		t.Errorf("list after switch %+v %v", pks, err)
	}

	back := f.at(testOrigin)
	if n := count(back); n != 1 {
		t.Errorf("count after switching back %d", n)
	}
	if pks, err := back.svc.ListPasskeys(t.Context(), owner); err != nil || len(pks) != 1 || pks[0].OtherAddress != "" {
		t.Errorf("list after switching back %+v %v", pks, err)
	}

	off := f.at("http://192.168.1.5:8080")
	off.host = "192.168.1.5:8080"
	if n := count(off); n != 0 {
		t.Errorf("count with passkeys off %d", n)
	}
	f.host = "join.example"
	if n := count(f); n != 0 {
		t.Errorf("count on another host %d", n)
	}
}
