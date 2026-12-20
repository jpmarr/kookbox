package auth

import (
	"cmp"
	"encoding/json"
	"errors"
	"net/http"
	"strings"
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
	g.svc, err = New(f.t.Context(), Config{Store: f.st, Now: f.clk.Now, Logger: discard(), PublicURL: publicURL})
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
	pks, err := f.svc.ListPasskeys(t.Context(), owner, f.host)
	if err != nil || len(pks) != 1 || pks[0].OtherAddress != "elsewhere.test" {
		t.Fatalf("list %+v %v", pks, err)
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
	if got := moved.svc.passkeys.at(moved.host).id(); got != "kook.example" {
		t.Fatalf("rp id %q", got)
	}
	if n := count(moved); n != 0 {
		t.Errorf("count after switch %d", n)
	}
	pks, err := moved.svc.ListPasskeys(t.Context(), owner, moved.host)
	if err != nil || len(pks) != 1 || pks[0].ID != pk.ID || pks[0].OtherAddress != testRP {
		t.Errorf("list after switch %+v %v", pks, err)
	}

	back := f.at(testOrigin)
	if n := count(back); n != 1 {
		t.Errorf("count after switching back %d", n)
	}
	if pks, err := back.svc.ListPasskeys(t.Context(), owner, back.host); err != nil || len(pks) != 1 || pks[0].OtherAddress != "" {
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

func TestPasskeysOnTheHTTPSName(t *testing.T) {
	name, joinURL := "", ""
	f := newFixture(t, func(c *Config) {
		c.PublicURL = "http://localhost:8080"
		c.HTTPSName = func() string { return name }
		c.JoinURL = func() string { return cmp.Or(joinURL, name, "http://192.168.1.5:8080") }
	})
	owner, cookie := f.owner()
	const https = "abc.kookbox.direct:8443"
	me := func(host string) (int, map[string]any) {
		t.Helper()
		f.host = host
		rec := f.do(http.MethodGet, "/api/me", cookie, "")
		var body map[string]any
		if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil {
			t.Fatal(err)
		}
		return rec.Code, body
	}

	f.host = https
	if rec := f.do(http.MethodPost, "/api/passkey/begin", "", "{}"); rec.Code != http.StatusNotFound {
		t.Fatalf("begin before the name works: %d", rec.Code)
	}
	if rec := f.do(http.MethodGet, "/api/me", "", ""); strings.Contains(rec.Body.String(), `"https"`) {
		t.Fatalf("signed-out me before the name works: %s", rec.Body)
	}

	name = "https://" + https
	if rec := f.do(http.MethodGet, "/api/me", "", ""); !strings.Contains(rec.Body.String(), `"https":"`+name+`"`) {
		t.Fatalf("signed-out me: %s", rec.Body)
	}
	joinURL = "http://kook.lan:8080"
	if rec := f.do(http.MethodGet, "/api/me", "", ""); strings.Contains(rec.Body.String(), `"https"`) {
		t.Fatalf("signed-out me with another join URL: %s", rec.Body)
	}
	joinURL = ""
	if _, body := me(https); body["passkeys"] != true || body["passkeyCount"] != 0.0 {
		t.Fatalf("me on the https name: %v", body)
	}
	phone := newAuthenticator(t)
	phone.rpID, phone.origin = "abc.kookbox.direct", name
	onName := f.register(owner, phone, "Phone")
	if rp := f.rpIDs()[onName.ID]; rp == nil || *rp != "abc.kookbox.direct" {
		t.Fatalf("rp_id %v", rp)
	}
	if _, body := me(https); body["passkeyCount"] != 1.0 {
		t.Fatalf("count on the https name: %v", body)
	}
	if j, err := f.passkeySignIn(phone, nil, false); err != nil || j.Principal.UserID != owner.UserID {
		t.Fatalf("sign in on the https name: %+v %v", j, err)
	}

	f.host = "localhost:8080"
	laptop := newAuthenticator(t)
	laptop.rpID, laptop.origin = "localhost", "http://localhost:8080"
	onLocal := f.register(owner, laptop, "Laptop")
	if _, err := f.passkeySignIn(laptop, nil, false); err != nil {
		t.Fatalf("localhost sign-in: %v", err)
	}
	if _, err := f.passkeySignIn(phone, nil, false); !errors.Is(err, ErrPasskeyInvalid) {
		t.Fatalf("https-name passkey on localhost: %v", err)
	}
	other := map[string]map[string]string{
		"localhost:8080":   {onName.ID: "abc.kookbox.direct", onLocal.ID: ""},
		https:              {onName.ID: "", onLocal.ID: "localhost"},
		"192.168.1.5:8080": {onName.ID: "abc.kookbox.direct", onLocal.ID: "localhost"},
	}
	for host, want := range other {
		pks, err := f.svc.ListPasskeys(t.Context(), owner, host)
		if err != nil || len(pks) != 2 {
			t.Fatalf("list on %s: %+v %v", host, pks, err)
		}
		for _, pk := range pks {
			if pk.OtherAddress != want[pk.ID] {
				t.Errorf("list on %s: %s other address %q", host, pk.Name, pk.OtherAddress)
			}
		}
	}

	f.host = https
	if _, err := f.passkeySignIn(laptop, nil, false); !errors.Is(err, ErrPasskeyInvalid) {
		t.Fatalf("localhost passkey on the https name: %v", err)
	}

	f.host = "192.168.1.5:8080"
	if rec := f.do(http.MethodPost, "/api/passkey/begin", "", "{}"); rec.Code != http.StatusNotFound {
		t.Errorf("sign-in begin on the LAN IP: %d", rec.Code)
	}
	if rec := f.do(http.MethodPost, "/api/me/passkeys/register/begin", cookie, "{}"); rec.Code != http.StatusNotFound {
		t.Errorf("register begin on the LAN IP: %d", rec.Code)
	}
	if _, body := me("192.168.1.5:8080"); body["passkeys"] != false || body["passkeyCount"] != 0.0 {
		t.Errorf("me on the LAN IP: %v", body)
	}

	name = "https://xyz.kookbox.direct:8443"
	if _, err := f.svc.BeginPasskeySignIn(https); !errors.Is(err, ErrNotFound) {
		t.Errorf("begin on the old name: %v", err)
	}
	if _, body := me("xyz.kookbox.direct:8443"); body["passkeys"] != true || body["passkeyCount"] != 0.0 {
		t.Errorf("me on the new name: %v", body)
	}
}
