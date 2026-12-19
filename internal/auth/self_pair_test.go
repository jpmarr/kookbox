package auth

import (
	"database/sql"
	"encoding/json"
	"errors"
	"net/http"
	"slices"
	"testing"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func (f *fixture) secondDevice(p Principal) {
	f.t.Helper()
	if _, err := f.svc.RedeemHandoff(f.t.Context(), f.handoff(p), "Phone", false, nil); err != nil {
		f.t.Fatal(err)
	}
}

func TestSelfPairDisplay(t *testing.T) {
	f := newFixture(t)
	owner, ownerCookie := f.owner()
	f.secondDevice(owner)
	var ended []Revocation
	defer f.svc.OnRevoke(func(r Revocation) { ended = append(ended, r) })()
	j, err := f.svc.SelfPairDisplay(t.Context(), owner, f.room, owner.UserID, false)
	if err != nil || j.Token == "" {
		t.Fatalf("self pair: %+v %v", j, err)
	}
	d, err := f.authenticate(j.Token)
	if err != nil || d.Display != f.room || d.Name != "Display · Main" || d.UserID == owner.UserID {
		t.Fatalf("display %+v %v", d, err)
	}
	dev, err := f.st.GetDevice(t.Context(), d.DeviceID)
	if err != nil || dev.PairedBy.String != owner.UserID {
		t.Fatalf("paired by %+v %v", dev, err)
	}
	if _, err := f.authenticate(ownerCookie); !errors.Is(err, ErrUnauthenticated) {
		t.Errorf("owner session survived: %v", err)
	}
	if !slices.ContainsFunc(ended, func(r Revocation) bool { return r.DeviceID == owner.DeviceID }) {
		t.Errorf("no revocation of the owner device: %+v", ended)
	}
	acc := f.svc.Access()
	for _, p := range rules.AllPermissions() {
		if p != rules.Join && acc.ForRoom(f.room).Allows(d.UserID, p) {
			t.Errorf("display may %v", p)
		}
	}
	evs, _ := f.st.ListAuthEvents(t.Context())
	var paired, revoked bool
	for _, e := range evs {
		paired = paired || (e.Kind == "display_paired" && e.ActorID.String == owner.UserID && e.TargetID.String == d.UserID)
		revoked = revoked || (e.Kind == "device_revoked" && e.TargetID.String == owner.UserID)
	}
	if !paired || !revoked {
		t.Errorf("audit paired=%v revoked=%v", paired, revoked)
	}
	if _, err := f.svc.SelfPairDisplay(t.Context(), owner, f.room, owner.UserID, true); !errors.Is(err, ErrUnauthenticated) {
		t.Errorf("revoked session paired again: %v", err)
	}
}

func TestSelfPairDisplayRefusals(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	f.secondDevice(owner)
	dj, _ := f.join(f.invite(owner, f.room, rules.RoleDJ), "Di")
	lis, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	allow := true
	if err := f.svc.SetMember(t.Context(), owner, f.room, lis.UserID, MemberChange{Overrides: map[rules.Permission]*bool{rules.Invite: &allow}}); err != nil {
		t.Fatal(err)
	}
	bannedMod, _ := f.join(f.invite(owner, f.room, rules.RoleModerator), "Banned")
	if err := f.st.UpsertUserBan(t.Context(), db.UpsertUserBanParams{RoomID: f.room, UserID: nullString(bannedMod.UserID), ByUserID: owner.UserID, CreatedAt: 1}); err != nil {
		t.Fatal(err)
	}
	d, _ := f.display(owner, f.room)
	devName := owner
	devName.DeviceID = ""
	for _, c := range []struct {
		name string
		p    Principal
		want error
	}{
		{"dj", dj, ErrForbidden},
		{"listener with invite", lis, ErrForbidden},
		{"banned moderator", bannedMod, ErrForbidden},
		{"display", d, ErrForbidden},
		{"dev name", devName, ErrForbidden},
	} {
		if _, err := f.svc.SelfPairDisplay(t.Context(), c.p, f.room, c.p.UserID, true); !errors.Is(err, c.want) {
			t.Errorf("%s: %v", c.name, err)
		}
	}
	if _, err := f.svc.SelfPairDisplay(t.Context(), owner, f.room, "u_someone_else", true); !errors.Is(err, errSignedInChanged) {
		t.Errorf("as mismatch: %v", err)
	}
	stale := owner
	if _, err := f.st.RevokeDevice(t.Context(), db.RevokeDeviceParams{Now: f.svc.nowNull(), ID: owner.DeviceID}); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.SelfPairDisplay(t.Context(), stale, f.room, stale.UserID, true); !errors.Is(err, ErrUnauthenticated) {
		t.Errorf("revoked device: %v", err)
	}
	if n, err := f.st.ListDisplayDevicesPairedBy(t.Context(), db.ListDisplayDevicesPairedByParams{
		RoomID: sql.NullInt64{Int64: f.room, Valid: true}, UserID: nullString(owner.UserID), Now: f.clk.Now().UnixMilli(),
	}); err != nil || len(n) != 1 {
		t.Errorf("displays after refusals: %v %v", n, err)
	}
}

func TestSelfPairDisplayGuardsLastSignIn(t *testing.T) {
	f := newFixture(t)
	owner, cookie := f.owner()
	if _, err := f.svc.SelfPairDisplay(t.Context(), owner, f.room, owner.UserID, false); !errors.Is(err, errLastSignIn) {
		t.Fatalf("last sign-in: %v", err)
	}
	if _, err := f.authenticate(cookie); err != nil {
		t.Fatalf("refusal signed the owner out: %v", err)
	}
	rec := f.do(http.MethodPost, "/api/display/pair/self", cookie, `{"room":"main","as":"`+owner.UserID+`"}`)
	var body map[string]any
	if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil || rec.Code != http.StatusConflict || body["lastSignIn"] != true {
		t.Fatalf("http last sign-in: %d %s", rec.Code, rec.Body)
	}
	rec = f.do(http.MethodPost, "/api/display/pair/self", cookie, `{"room":"main","as":"`+owner.UserID+`","force":true}`)
	if rec.Code != http.StatusOK {
		t.Fatalf("forced: %d %s", rec.Code, rec.Body)
	}
	var display string
	for _, c := range rec.Result().Cookies() {
		if c.Name == insecureCookie {
			display = c.Value
		}
	}
	if d, err := f.authenticate(display); err != nil || d.Display != f.room {
		t.Fatalf("display cookie: %+v %v", d, err)
	}
}

func TestSelfPairDisplayOverHTTP(t *testing.T) {
	f := newFixture(t)
	owner, cookie := f.owner()
	f.secondDevice(owner)
	lis, lisCookie := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	if rec := f.do(http.MethodPost, "/api/display/pair/self", lisCookie, `{"room":"main","as":"`+lis.UserID+`"}`); rec.Code != http.StatusForbidden {
		t.Errorf("listener: %d %s", rec.Code, rec.Body)
	}
	if rec := f.do(http.MethodPost, "/api/display/pair/self", cookie, `{"room":"nope","as":"`+owner.UserID+`"}`); rec.Code != http.StatusNotFound {
		t.Errorf("unknown room: %d %s", rec.Code, rec.Body)
	}
	if rec := f.do(http.MethodPost, "/api/display/pair/self", cookie, `{"room":"main","as":"u_other"}`); rec.Code != http.StatusConflict {
		t.Errorf("as mismatch: %d %s", rec.Code, rec.Body)
	}
	rec := f.do(http.MethodPost, "/api/display/pair/self", cookie, `{"room":"main","as":"`+owner.UserID+`"}`)
	if rec.Code != http.StatusOK || rec.Body.String() != "{\"room\":\"main\"}\n" {
		t.Fatalf("self pair: %d %s", rec.Code, rec.Body)
	}
	var display string
	for _, c := range rec.Result().Cookies() {
		if c.Name == insecureCookie {
			display = c.Value
		}
	}
	rec = f.do(http.MethodGet, "/api/me", display, "")
	var me Me
	if err := json.Unmarshal(rec.Body.Bytes(), &me); err != nil || me.Display == nil || me.Display.Room != "main" {
		t.Fatalf("me %d %s", rec.Code, rec.Body)
	}
	if rec := f.do(http.MethodGet, "/api/me/devices", cookie, ""); rec.Code != http.StatusUnauthorized {
		t.Errorf("old session: %d", rec.Code)
	}
	if rec := f.do(http.MethodPost, "/api/display/pair/self", display, `{"room":"main","as":"`+me.UserID+`"}`); rec.Code != http.StatusForbidden {
		t.Errorf("display self-paired: %d", rec.Code)
	}
}

func TestSelfPairedDisplayLapsesWithItsPairer(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	mod, _ := f.join(f.invite(owner, f.room, rules.RoleModerator), "Mo")
	j, err := f.svc.SelfPairDisplay(t.Context(), mod, f.room, mod.UserID, true)
	if err != nil {
		t.Fatal(err)
	}
	listener := rules.RoleListener
	if err := f.svc.SetMember(t.Context(), owner, f.room, mod.UserID, MemberChange{Role: &listener}); err != nil {
		t.Fatal(err)
	}
	if _, err := f.authenticate(j.Token); !errors.Is(err, ErrUnauthenticated) {
		t.Fatalf("display of a demoted pairer: %v", err)
	}
}
