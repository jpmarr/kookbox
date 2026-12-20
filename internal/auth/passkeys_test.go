package auth

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"strings"
	"testing"

	"github.com/go-webauthn/webauthn/protocol/webauthncbor"

	"github.com/jpmarr/kookbox/internal/rules"
)

const (
	testRP     = "kookbox.test"
	testOrigin = "https://kookbox.test"

	flagUP = 0x01
	flagUV = 0x04
	flagBE = 0x08
	flagBS = 0x10
	flagAT = 0x40
)

var b64 = base64.RawURLEncoding

// authenticator is a software passkey: one ES256 credential, discoverable, with a signature counter.
type authenticator struct {
	t          *testing.T
	key        *ecdsa.PrivateKey
	id         []byte
	userHandle []byte
	counter    uint32
	flags      byte
	rpID       string
	origin     string
	rk         bool
}

func newAuthenticator(t *testing.T) *authenticator {
	t.Helper()
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	id := make([]byte, 16)
	_, _ = rand.Read(id)
	return &authenticator{t: t, key: key, id: id, flags: flagUP | flagUV | flagBE | flagBS, rpID: testRP, origin: testOrigin, rk: true}
}

func optionsOf(t *testing.T, c PasskeyCeremony) map[string]any {
	t.Helper()
	raw, err := json.Marshal(c.Options)
	if err != nil {
		t.Fatal(err)
	}
	var m map[string]any
	if err := json.Unmarshal(raw, &m); err != nil {
		t.Fatal(err)
	}
	return m
}

func (a *authenticator) clientData(typ string, opts map[string]any) []byte {
	b, _ := json.Marshal(map[string]any{"type": typ, "challenge": opts["challenge"], "origin": a.origin, "crossOrigin": false})
	return b
}

func (a *authenticator) authData(extra []byte) []byte {
	rp := sha256.Sum256([]byte(a.rpID))
	out := append([]byte{}, rp[:]...)
	flags := a.flags
	if extra != nil {
		flags |= flagAT
	}
	out = append(out, flags)
	out = binary.BigEndian.AppendUint32(out, a.counter)
	return append(out, extra...)
}

func (a *authenticator) create(c PasskeyCeremony) []byte {
	a.t.Helper()
	opts := optionsOf(a.t, c)
	user, _ := opts["user"].(map[string]any)
	handle, err := b64.DecodeString(user["id"].(string))
	if err != nil {
		a.t.Fatal(err)
	}
	a.userHandle = handle
	x, y := make([]byte, 32), make([]byte, 32)
	a.key.X.FillBytes(x)
	a.key.Y.FillBytes(y)
	cose, err := webauthncbor.Marshal(map[int]any{1: 2, 3: -7, -1: 1, -2: x, -3: y})
	if err != nil {
		a.t.Fatal(err)
	}
	attested := make([]byte, 16)
	attested = binary.BigEndian.AppendUint16(attested, uint16(len(a.id)))
	attested = append(append(attested, a.id...), cose...)
	att, err := webauthncbor.Marshal(map[string]any{"fmt": "none", "attStmt": map[string]any{}, "authData": a.authData(attested)})
	if err != nil {
		a.t.Fatal(err)
	}
	out, _ := json.Marshal(map[string]any{
		"id": b64.EncodeToString(a.id), "rawId": b64.EncodeToString(a.id), "type": "public-key", "authenticatorAttachment": "platform",
		"response": map[string]any{
			"clientDataJSON":    b64.EncodeToString(a.clientData("webauthn.create", opts)),
			"attestationObject": b64.EncodeToString(att),
			"transports":        []string{"internal", "hybrid"},
		},
		"clientExtensionResults": map[string]any{"credProps": map[string]any{"rk": a.rk}},
	})
	return out
}

func (a *authenticator) get(c PasskeyCeremony) []byte {
	a.t.Helper()
	opts := optionsOf(a.t, c)
	a.counter++
	ad := a.authData(nil)
	cd := a.clientData("webauthn.get", opts)
	h := sha256.Sum256(cd)
	digest := sha256.Sum256(append(append([]byte{}, ad...), h[:]...))
	sig, err := ecdsa.SignASN1(rand.Reader, a.key, digest[:])
	if err != nil {
		a.t.Fatal(err)
	}
	out, _ := json.Marshal(map[string]any{
		"id": b64.EncodeToString(a.id), "rawId": b64.EncodeToString(a.id), "type": "public-key", "authenticatorAttachment": "platform",
		"response": map[string]any{
			"clientDataJSON":    b64.EncodeToString(cd),
			"authenticatorData": b64.EncodeToString(ad),
			"signature":         b64.EncodeToString(sig),
			"userHandle":        b64.EncodeToString(a.userHandle),
		},
		"clientExtensionResults": map[string]any{},
	})
	return out
}

func newPasskeyFixture(t *testing.T) *fixture {
	return newFixture(t, func(c *Config) { c.PublicURL = testOrigin })
}

func (f *fixture) register(p Principal, a *authenticator, name string) Passkey {
	f.t.Helper()
	c, err := f.svc.BeginPasskeyRegistration(f.t.Context(), p, f.host)
	if err != nil {
		f.t.Fatalf("begin registration: %v", err)
	}
	pk, err := f.svc.FinishPasskeyRegistration(f.t.Context(), p, c.Ceremony, a.create(c), name)
	if err != nil {
		f.t.Fatalf("finish registration: %v", err)
	}
	return pk
}

func (f *fixture) passkeySignIn(a *authenticator, existing *Principal, replace bool) (Joined, error) {
	f.t.Helper()
	c, err := f.svc.BeginPasskeySignIn(f.host)
	if err != nil {
		f.t.Fatalf("begin sign-in: %v", err)
	}
	return f.svc.PasskeySignIn(f.t.Context(), c.Ceremony, a.get(c), "Phone", replace, existing)
}

func TestPasskeyRegisterAndSignIn(t *testing.T) {
	f := newPasskeyFixture(t)
	owner, _ := f.owner()
	lis, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	a := newAuthenticator(t)
	pk := f.register(lis, a, "Lee's phone")
	if pk.Name != "Lee's phone" || !pk.BackedUp || pk.LastUsedAt != nil {
		t.Fatalf("registered %+v", pk)
	}
	j, err := f.passkeySignIn(a, nil, false)
	if err != nil || j.Principal.UserID != lis.UserID || j.Token == "" || j.Principal.DeviceID == lis.DeviceID {
		t.Fatalf("sign-in %+v %v", j, err)
	}
	if p, err := f.authenticate(j.Token); err != nil || p.UserID != lis.UserID {
		t.Fatalf("new device %+v %v", p, err)
	}
	var linked string
	if err := f.st.DB.QueryRowContext(t.Context(), `SELECT passkey_id FROM devices WHERE id = ?`, j.Principal.DeviceID).Scan(&linked); err != nil || linked != pk.ID {
		t.Errorf("device passkey %q %v", linked, err)
	}
	pks, err := f.svc.ListPasskeys(t.Context(), lis, f.host)
	if err != nil || len(pks) != 1 || pks[0].LastUsedAt == nil {
		t.Fatalf("list %+v %v", pks, err)
	}
	var count int64
	if err := f.st.DB.QueryRowContext(t.Context(), `SELECT sign_count FROM passkeys`).Scan(&count); err != nil || count != 1 {
		t.Errorf("sign count %d %v", count, err)
	}
	if again, err := f.passkeySignIn(a, nil, false); err != nil || again.Principal.UserID != lis.UserID {
		t.Errorf("second sign-in %+v %v", again, err)
	}
	if kinds := strings.Join(auditKinds(t, f), ","); !strings.Contains(kinds, "passkey_added,passkey_signin,passkey_signin") {
		t.Errorf("audit %v", kinds)
	}
}

func TestPasskeyCeremoniesAreSingleUseAndBound(t *testing.T) {
	f := newPasskeyFixture(t)
	owner, _ := f.owner()
	lis, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	a := newAuthenticator(t)

	c, err := f.svc.BeginPasskeyRegistration(t.Context(), lis, f.host)
	if err != nil {
		t.Fatal(err)
	}
	resp := a.create(c)
	if _, err := f.svc.FinishPasskeyRegistration(t.Context(), owner, c.Ceremony, resp, ""); !errors.Is(err, ErrPasskeyInvalid) {
		t.Errorf("another user's ceremony: %v", err)
	}
	if _, err := f.svc.FinishPasskeyRegistration(t.Context(), lis, c.Ceremony, resp, ""); !errors.Is(err, ErrPasskeyInvalid) {
		t.Errorf("ceremony reused after a failed attempt: %v", err)
	}
	f.register(lis, a, "")

	in, err := f.svc.BeginPasskeySignIn(f.host)
	if err != nil {
		t.Fatal(err)
	}
	assertion := a.get(in)
	if _, err := f.svc.PasskeySignIn(t.Context(), in.Ceremony, assertion, "", false, nil); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.PasskeySignIn(t.Context(), in.Ceremony, assertion, "", false, nil); !errors.Is(err, ErrPasskeyInvalid) {
		t.Errorf("replayed sign-in: %v", err)
	}

	late, err := f.svc.BeginPasskeySignIn(f.host)
	if err != nil {
		t.Fatal(err)
	}
	f.clk.Add(ceremonyTTL)
	if _, err := f.svc.PasskeySignIn(t.Context(), late.Ceremony, a.get(late), "", false, nil); !errors.Is(err, ErrPasskeyInvalid) {
		t.Errorf("expired ceremony: %v", err)
	}

	reg, err := f.svc.BeginPasskeyRegistration(t.Context(), lis, f.host)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.PasskeySignIn(t.Context(), reg.Ceremony, a.get(reg), "", false, nil); !errors.Is(err, ErrPasskeyInvalid) {
		t.Errorf("registration ceremony used to sign in: %v", err)
	}
}

func TestPasskeyRefusesForeignResponses(t *testing.T) {
	f := newPasskeyFixture(t)
	owner, _ := f.owner()
	a := newAuthenticator(t)
	f.register(owner, a, "")

	for name, mutate := range map[string]func(*authenticator){
		"wrong origin":    func(x *authenticator) { x.origin = "https://evil.test" },
		"wrong rp":        func(x *authenticator) { x.rpID = "evil.test" },
		"unknown key":     func(x *authenticator) { x.key, _ = ecdsa.GenerateKey(elliptic.P256(), rand.Reader) },
		"unknown cred":    func(x *authenticator) { x.id = []byte("not-registered--") },
		"unknown user":    func(x *authenticator) { x.userHandle = []byte("u_nobody") },
		"no user present": func(x *authenticator) { x.flags &^= flagUP },
		"backup flip":     func(x *authenticator) { x.flags &^= flagBE | flagBS },
	} {
		forged := *a
		mutate(&forged)
		if _, err := f.passkeySignIn(&forged, nil, false); !errors.Is(err, ErrPasskeyInvalid) {
			t.Errorf("%s: %v", name, err)
		}
	}
	if _, err := f.passkeySignIn(a, nil, false); err != nil {
		t.Errorf("genuine sign-in after forgeries: %v", err)
	}
}

func TestPasskeyRegistrationGuards(t *testing.T) {
	f := newFixture(t, func(c *Config) { c.PublicURL = testOrigin; c.DevAuth = true })
	dev, _, err := f.svc.DevSignIn(t.Context(), "Dee")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.BeginPasskeyRegistration(t.Context(), dev, f.host); !errors.Is(err, ErrForbidden) {
		t.Errorf("dev device: %v", err)
	}
	if _, err := f.svc.BeginPasskeyRegistration(t.Context(), Principal{UserID: "dev:x", Name: "x"}, f.host); !errors.Is(err, ErrForbidden) {
		t.Errorf("dev_name: %v", err)
	}
	owner, _ := f.owner()
	d, _ := f.display(owner, f.room)
	if _, err := f.svc.BeginPasskeyRegistration(t.Context(), d, f.host); !errors.Is(err, ErrForbidden) {
		t.Errorf("display: %v", err)
	}
	a := newAuthenticator(t)
	f.register(owner, a, "")
	if _, err := f.passkeySignIn(a, &d, true); !errors.Is(err, ErrForbidden) {
		t.Errorf("display signed in with a passkey: %v", err)
	}

	c, err := f.svc.BeginPasskeyRegistration(t.Context(), owner, f.host)
	if err != nil {
		t.Fatal(err)
	}
	if ex, _ := optionsOf(t, c)["excludeCredentials"].([]any); len(ex) != 1 {
		t.Errorf("excludeCredentials %v", ex)
	}
	for i := range maxPasskeysPerUser - 1 {
		f.register(owner, newAuthenticator(t), fmt.Sprint("key ", i))
	}
	if _, err := f.svc.BeginPasskeyRegistration(t.Context(), owner, f.host); !errors.Is(err, ErrConflict) {
		t.Errorf("over the cap: %v", err)
	}
}

func TestPasskeySignInOverExistingSession(t *testing.T) {
	f := newPasskeyFixture(t)
	owner, _ := f.owner()
	lis, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	a := newAuthenticator(t)
	f.register(lis, a, "")

	same, err := f.passkeySignIn(a, &lis, false)
	if err != nil || same.Token != "" || same.Principal.DeviceID != lis.DeviceID {
		t.Errorf("same user: %+v %v", same, err)
	}
	if _, err := f.passkeySignIn(a, &owner, false); !errors.Is(err, ErrConflict) {
		t.Errorf("other user without replace: %v", err)
	}
	revoked := make(chan Revocation, 1)
	defer f.svc.OnRevoke(func(r Revocation) { revoked <- r })()
	j, err := f.passkeySignIn(a, &owner, true)
	if err != nil || j.Principal.UserID != lis.UserID || j.Token == "" {
		t.Fatalf("replace: %+v %v", j, err)
	}
	if r := <-revoked; r.DeviceID != owner.DeviceID {
		t.Errorf("revocation %+v", r)
	}
	if f.svc.DeviceActive(owner.DeviceID) {
		t.Error("replaced device still active")
	}
}

func TestPasskeyRenameAndRemove(t *testing.T) {
	f := newPasskeyFixture(t)
	owner, _ := f.owner()
	lis, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	a := newAuthenticator(t)
	pk := f.register(lis, a, "")
	if pk.Name != "Passkey" {
		t.Errorf("default name %q", pk.Name)
	}
	signedIn, err := f.passkeySignIn(a, nil, false)
	if err != nil {
		t.Fatal(err)
	}
	if err := f.svc.RenamePasskey(t.Context(), owner, pk.ID, "Mine"); !errors.Is(err, ErrNotFound) {
		t.Errorf("rename by another user: %v", err)
	}
	if err := f.svc.RenamePasskey(t.Context(), lis, pk.ID, " "); !errors.Is(err, ErrInvalid) {
		t.Errorf("blank name: %v", err)
	}
	if err := f.svc.RenamePasskey(t.Context(), lis, pk.ID, "iPhone"); err != nil {
		t.Fatal(err)
	}
	if err := f.svc.RemovePasskey(t.Context(), owner, pk.ID); !errors.Is(err, ErrNotFound) {
		t.Errorf("remove by another user: %v", err)
	}
	if err := f.svc.RemovePasskey(t.Context(), lis, pk.ID); err != nil {
		t.Fatal(err)
	}
	if _, err := f.passkeySignIn(a, nil, false); !errors.Is(err, ErrPasskeyInvalid) {
		t.Errorf("sign-in with a removed passkey: %v", err)
	}
	if !f.svc.DeviceActive(signedIn.Principal.DeviceID) {
		t.Error("removing a passkey signed its device out")
	}
	if kinds := strings.Join(auditKinds(t, f), ","); !strings.Contains(kinds, "passkey_renamed,passkey_removed") {
		t.Errorf("audit %v", kinds)
	}
}

func TestPasskeysEnabledOnlyInASecureContext(t *testing.T) {
	for url, want := range map[string]bool{
		"https://kookbox.example":     true,
		"https://kookbox.ts.net:8443": true,
		"http://localhost:8080":       true,
		"http://kookbox.lan:8080":     false,
		"https://192.168.1.5":         false,
		"http://127.0.0.1:8080":       false,
		"https://kookbox":             false,
		"":                            false,
	} {
		f := newFixture(t, func(c *Config) { c.PublicURL = url })
		if got := f.svc.PasskeysEnabled(); got != want {
			t.Errorf("%q: enabled %v", url, got)
		}
	}
	f := newFixture(t, func(c *Config) { c.PublicURL = testOrigin; c.DisablePasskeys = true })
	if f.svc.PasskeysEnabled() {
		t.Error("KOOKBOX_PASSKEYS=0 ignored")
	}
	if _, err := f.svc.BeginPasskeySignIn(f.host); !errors.Is(err, ErrNotFound) {
		t.Errorf("begin while off: %v", err)
	}
	if rec := f.do(http.MethodPost, "/api/passkey/begin", "", "{}"); rec.Code != http.StatusNotFound {
		t.Errorf("POST begin while off: %d", rec.Code)
	}
}

func TestCeremonyStoreIsBounded(t *testing.T) {
	p, err := newPasskeys(testOrigin, nil)
	if err != nil || p == nil {
		t.Fatal(err)
	}
	clk := &clock{}
	first := ""
	for i := range maxCeremonies + 10 {
		_, data, err := p.primary.wa.BeginDiscoverableLogin()
		if err != nil {
			t.Fatal(err)
		}
		id, _ := p.start("", p.primary, data, clk.Now())
		if i == 0 {
			first = id
		}
		clk.Add(1)
	}
	if len(p.pending) != maxCeremonies {
		t.Errorf("pending %d", len(p.pending))
	}
	if _, ok := p.take(first, "", clk.Now()); ok {
		t.Error("oldest ceremony survived eviction")
	}
}

func TestHTTPPasskeyFlow(t *testing.T) {
	f := newPasskeyFixture(t)
	owner, cookie := f.owner()
	a := newAuthenticator(t)

	rec := f.do(http.MethodGet, "/api/me", cookie, "")
	var me Me
	if err := json.Unmarshal(rec.Body.Bytes(), &me); err != nil || !me.Passkeys || me.PasskeyCount != 0 {
		t.Fatalf("me %s %v", rec.Body, err)
	}
	rec = f.do(http.MethodPost, "/api/me/passkeys/register/begin", cookie, "{}")
	var c PasskeyCeremony
	if err := json.Unmarshal(rec.Body.Bytes(), &c); err != nil || rec.Code != http.StatusOK {
		t.Fatalf("begin %d %s", rec.Code, rec.Body)
	}
	body, _ := json.Marshal(map[string]any{"ceremony": c.Ceremony, "credential": json.RawMessage(a.create(c)), "name": "Laptop"})
	if rec = f.do(http.MethodPost, "/api/me/passkeys/register/finish", cookie, string(body)); rec.Code != http.StatusCreated {
		t.Fatalf("finish %d %s", rec.Code, rec.Body)
	}
	if rec = f.do(http.MethodGet, "/api/me/passkeys", cookie, ""); !strings.Contains(rec.Body.String(), `"name":"Laptop"`) {
		t.Errorf("list %s", rec.Body)
	}

	rec = f.do(http.MethodGet, "/api/me", "", "")
	if rec.Code != http.StatusUnauthorized || !strings.Contains(rec.Body.String(), `"passkeys":true`) {
		t.Errorf("signed-out me %d %s", rec.Code, rec.Body)
	}
	rec = f.do(http.MethodPost, "/api/passkey/begin", "", "{}")
	if err := json.Unmarshal(rec.Body.Bytes(), &c); err != nil || rec.Code != http.StatusOK {
		t.Fatalf("sign-in begin %d %s", rec.Code, rec.Body)
	}
	body, _ = json.Marshal(map[string]any{"ceremony": c.Ceremony, "credential": json.RawMessage(a.get(c)), "label": "Phone"})
	rec = f.do(http.MethodPost, "/api/passkey/finish", "", string(body))
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), owner.UserID) {
		t.Fatalf("sign-in finish %d %s", rec.Code, rec.Body)
	}
	var session string
	for _, ck := range rec.Result().Cookies() {
		if ck.Name == sessionCookie {
			session = ck.Value
		}
	}
	if p, err := f.authenticate(session); err != nil || p.UserID != owner.UserID {
		t.Errorf("cookie %+v %v", p, err)
	}

	rec = f.do(http.MethodPost, "/api/passkey/begin", "", "{}")
	_ = json.Unmarshal(rec.Body.Bytes(), &c)
	body, _ = json.Marshal(map[string]any{"ceremony": c.Ceremony, "credential": json.RawMessage(a.get(c)), "as": "u_someone"})
	if rec = f.do(http.MethodPost, "/api/passkey/finish", "", string(body)); rec.Code != http.StatusConflict {
		t.Errorf("stale as: %d", rec.Code)
	}
	body, _ = json.Marshal(map[string]any{"ceremony": "nope", "credential": json.RawMessage(`{}`)})
	if rec = f.do(http.MethodPost, "/api/passkey/finish", "", string(body)); rec.Code != http.StatusBadRequest {
		t.Errorf("bad ceremony: %d %s", rec.Code, rec.Body)
	}
}

func TestPasskeySignInRateLimited(t *testing.T) {
	f := newPasskeyFixture(t)
	limited := false
	for range 30 {
		if rec := f.do(http.MethodPost, "/api/passkey/begin", "", "{}"); rec.Code == http.StatusTooManyRequests {
			limited = true
			break
		}
	}
	if !limited {
		t.Error("passkey sign-in never rate limited")
	}
}

func TestPasskeyRegistrationRefusesNonDiscoverable(t *testing.T) {
	f := newPasskeyFixture(t)
	owner, _ := f.owner()
	a := newAuthenticator(t)
	a.rk = false
	c, err := f.svc.BeginPasskeyRegistration(t.Context(), owner, f.host)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.FinishPasskeyRegistration(t.Context(), owner, c.Ceremony, a.create(c), ""); !errors.Is(err, ErrPasskeyInvalid) {
		t.Errorf("rk=false stored: %v", err)
	}
}

func TestPasskeyRegistrationRefusedAfterRevocation(t *testing.T) {
	f := newPasskeyFixture(t)
	owner, _ := f.owner()
	lis, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	a := newAuthenticator(t)
	c, err := f.svc.BeginPasskeyRegistration(t.Context(), lis, f.host)
	if err != nil {
		t.Fatal(err)
	}
	if err := f.svc.RevokeDevice(t.Context(), owner, lis.UserID, lis.DeviceID); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.FinishPasskeyRegistration(t.Context(), lis, c.Ceremony, a.create(c), ""); !errors.Is(err, ErrUnauthenticated) {
		t.Errorf("revoked device added a passkey: %v", err)
	}
	if pks, _ := f.svc.ListPasskeys(t.Context(), lis, f.host); len(pks) != 0 {
		t.Errorf("passkeys %+v", pks)
	}
}

func TestPasskeyEdgeCases(t *testing.T) {
	f := newPasskeyFixture(t)
	owner, _ := f.owner()
	lis, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	a := newAuthenticator(t)
	pk := f.register(owner, a, "")

	c, err := f.svc.BeginPasskeyRegistration(t.Context(), lis, f.host)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.FinishPasskeyRegistration(t.Context(), lis, c.Ceremony, a.create(c), ""); !errors.Is(err, ErrPasskeyInvalid) {
		t.Errorf("credential id registered twice: %v", err)
	}

	if err := f.svc.RevokeDevice(t.Context(), owner, owner.UserID, owner.DeviceID); err != nil {
		t.Fatal(err)
	}
	if err := f.svc.RenamePasskey(t.Context(), owner, pk.ID, "x"); !errors.Is(err, ErrUnauthenticated) {
		t.Errorf("rename from a revoked device: %v", err)
	}
	if err := f.svc.RemovePasskey(t.Context(), owner, pk.ID); !errors.Is(err, ErrUnauthenticated) {
		t.Errorf("remove from a revoked device: %v", err)
	}
}

func TestJoinURLLinksAndPasskeyHost(t *testing.T) {
	f := newFixture(t, func(c *Config) {
		c.PublicURL = "http://localhost:8080"
		c.JoinURL = func() string { return "https://kook.example.ts.net/" }
	})
	owner, cookie := f.owner()
	if p, err := f.svc.StartPairing(t.Context()); err != nil || p.URL != "https://kook.example.ts.net/pair#c="+p.Code {
		t.Fatalf("pairing %+v %v", p, err)
	}
	if h, err := f.svc.CreateHandoff(t.Context(), owner); err != nil || !strings.HasPrefix(h.URL, "https://kook.example.ts.net/handoff#t=") {
		t.Fatalf("handoff %+v %v", h, err)
	}
	if !f.svc.PasskeysEnabled() {
		t.Fatal("passkeys off for an http://localhost public URL")
	}
	for host, want := range map[string]bool{"localhost:8080": true, "LOCALHOST:8080": true, "kook.example.ts.net": false, "127.0.0.1:8080": false} {
		f.host = host
		var me Me
		if rec := f.do(http.MethodGet, "/api/me", cookie, ""); json.Unmarshal(rec.Body.Bytes(), &me) != nil || me.Passkeys != want {
			t.Errorf("me on %s: %s", host, rec.Body)
		}
		if rec := f.do(http.MethodGet, "/api/me", "", ""); strings.Contains(rec.Body.String(), `"passkeys":true`) != want {
			t.Errorf("signed-out me on %s: %s", host, rec.Body)
		}
		if rec := f.do(http.MethodPost, "/api/passkey/begin", "", "{}"); (rec.Code == http.StatusOK) != want {
			t.Errorf("sign-in begin on %s: %d %s", host, rec.Code, rec.Body)
		}
		if rec := f.do(http.MethodPost, "/api/me/passkeys/register/begin", cookie, "{}"); (rec.Code == http.StatusOK) != want {
			t.Errorf("register begin on %s: %d %s", host, rec.Code, rec.Body)
		}
	}
}
