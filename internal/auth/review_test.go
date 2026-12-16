package auth

import (
	"encoding/json"
	"errors"
	"net/http"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func (f *fixture) approvedPairing(approver Principal) Pairing {
	f.t.Helper()
	p, err := f.svc.StartPairing(f.t.Context())
	if err != nil {
		f.t.Fatal(err)
	}
	if err := f.svc.ApprovePairing(f.t.Context(), approver, p.Code, f.room); err != nil {
		f.t.Fatal(err)
	}
	return p
}

func TestClaimGuardsAPersonalSession(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	lis, lisCookie := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	p := f.approvedPairing(owner)
	if _, _, err := f.svc.ClaimPairing(t.Context(), Claim{PollToken: p.PollToken, As: lis.UserID, Existing: &lis}); !errors.Is(err, ErrConflict) {
		t.Fatalf("claim over a personal session: %v", err)
	}
	var ended []string
	defer f.svc.OnRevoke(func(r Revocation) { ended = append(ended, r.DeviceID) })()
	j, _, err := f.svc.ClaimPairing(t.Context(), Claim{PollToken: p.PollToken, Replace: true, As: lis.UserID, Existing: &lis})
	if err != nil || j.Token == "" {
		t.Fatalf("replacing claim: %+v %v", j, err)
	}
	if _, err := f.authenticate(lisCookie); !errors.Is(err, ErrUnauthenticated) || !slices.Equal(ended, []string{lis.DeviceID}) {
		t.Errorf("replaced session: %v, ended %v", err, ended)
	}
	d, err := f.authenticate(j.Token)
	if err != nil {
		t.Fatal(err)
	}
	again := f.approvedPairing(owner)
	j2, _, err := f.svc.ClaimPairing(t.Context(), Claim{PollToken: again.PollToken, Existing: &d})
	if err != nil || j2.Token == "" {
		t.Fatalf("display over a display: %+v %v", j2, err)
	}
	if _, err := f.authenticate(j.Token); !errors.Is(err, ErrUnauthenticated) {
		t.Errorf("old display session kept: %v", err)
	}
}

func TestClaimGuardOverHTTP(t *testing.T) {
	f := newFixture(t)
	owner, ownerCookie := f.owner()
	p := f.approvedPairing(owner)
	body := `{"pollToken":"` + p.PollToken + `"}`
	if rec := f.do(http.MethodPost, "/api/display/pair/claim", ownerCookie, body); rec.Code != http.StatusConflict ||
		!strings.Contains(rec.Body.String(), `"room":"`) {
		t.Fatalf("claim over owner: %d %s", rec.Code, rec.Body)
	}
	stale := f.do(http.MethodPost, "/api/display/pair/claim", ownerCookie, `{"pollToken":"`+p.PollToken+`","replace":true,"as":"u_someone"}`)
	if stale.Code != http.StatusConflict || stale.Body.String() != `{"error":"you are signed in as someone else now","name":"Olive","room":"main"}`+"\n" {
		t.Fatalf("stale replace: %d %s", stale.Code, stale.Body)
	}
	if rec := f.do(http.MethodPost, "/api/display/pair/claim", ownerCookie, body); !strings.Contains(rec.Body.String(), `"name":"Olive"`) {
		t.Fatalf("no name in the 409: %s", rec.Body)
	}
	rec := f.do(http.MethodPost, "/api/display/pair/claim", ownerCookie, `{"pollToken":"`+p.PollToken+`","replace":true,"as":"`+owner.UserID+`"}`)
	if rec.Code != http.StatusOK || cookieOf(t, rec.Result()) == "" {
		t.Fatalf("replacing claim: %d %s", rec.Code, rec.Body)
	}
	if _, err := f.authenticate(ownerCookie); !errors.Is(err, ErrUnauthenticated) {
		t.Errorf("owner session kept: %v", err)
	}
}

func TestHandoffConsentBoundToIdentity(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	_, lisCookie := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	tok := f.handoff(owner)
	rec := f.do(http.MethodPost, "/api/handoff/preview", "", `{"token":"`+tok+`"}`)
	var pv HandoffPreview
	if err := json.Unmarshal(rec.Body.Bytes(), &pv); err != nil || pv.UserID != owner.UserID || pv.Name != "Olive" {
		t.Fatalf("preview %d %s", rec.Code, rec.Body)
	}
	if rec := f.do(http.MethodPost, "/api/handoff", lisCookie, `{"token":"`+tok+`","as":"","replace":true}`); rec.Code != http.StatusConflict ||
		!strings.Contains(rec.Body.String(), "someone else now") {
		t.Fatalf("stale as: %d %s", rec.Code, rec.Body)
	}
	if rec := f.do(http.MethodPost, "/api/handoff", "", `{"token":"`+tok+`","as":"u_other"}`); rec.Code != http.StatusConflict {
		t.Fatalf("signed out with as: %d", rec.Code)
	}
	if _, err := f.svc.PreviewHandoff(t.Context(), tok); err != nil {
		t.Fatalf("a refused redeem used the handoff: %v", err)
	}
	if rec := f.do(http.MethodPost, "/api/handoff", "", `{"token":"`+tok+`","as":""}`); rec.Code != http.StatusOK {
		t.Fatalf("redeem: %d %s", rec.Code, rec.Body)
	}
}

func TestDisplayJoinDenyOverride(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	d, cookie := f.display(owner, f.room)
	deny := false
	if err := f.svc.SetMember(t.Context(), owner, f.room, d.UserID, MemberChange{Overrides: map[rules.Permission]*bool{rules.Join: &deny}}); err != nil {
		t.Fatal(err)
	}
	if f.svc.DeviceActive(d.DeviceID) {
		t.Fatal("deny did not revoke the display device")
	}
	if f.svc.Access().ForRoom(f.room).Allows(d.UserID, rules.Join) {
		t.Fatal("display kept join despite a deny")
	}
	if _, err := f.authenticate(cookie); !errors.Is(err, ErrUnauthenticated) {
		t.Errorf("denied display still signed in: %v", err)
	}
	if f.svc.DeviceActive(d.DeviceID) {
		t.Error("denied display device not revoked")
	}
}

func TestRemovedDisplayIsSignedOut(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	d, cookie := f.display(owner, f.room)
	var ended []string
	defer f.svc.OnRevoke(func(r Revocation) {
		if r.DeviceID != "" {
			ended = append(ended, r.DeviceID)
		}
	})()
	if err := f.svc.RemoveMember(t.Context(), owner, f.room, d.UserID); err != nil {
		t.Fatal(err)
	}
	if !slices.Equal(ended, []string{d.DeviceID}) || f.svc.DeviceActive(d.DeviceID) {
		t.Fatalf("removal did not revoke the display: ended %v", ended)
	}
	if rec := f.do(http.MethodGet, "/api/me", cookie, ""); rec.Code != http.StatusUnauthorized {
		t.Fatalf("me for a removed display: %d", rec.Code)
	}
	if f.svc.DeviceActive(d.DeviceID) || !slices.Equal(ended, []string{d.DeviceID}) {
		t.Errorf("removed display device: active %v, ended %v", f.svc.DeviceActive(d.DeviceID), ended)
	}
	if !slices.Contains(auditKinds(t, f), "device_revoked") {
		t.Error("revocation not audited")
	}
}

func TestJoinCodeExpiryIsACopy(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	d, _ := f.display(owner, f.room)
	if err := f.svc.SetJoinSettings(t.Context(), owner, f.room, JoinSettings{Mode: ModeFrozen}); err != nil {
		t.Fatal(err)
	}
	first := f.joinCode(d)
	was := *first.ExpiresAt
	f.clk.Add(time.Minute)
	var wg sync.WaitGroup
	for range 4 {
		wg.Go(func() {
			c, err := f.svc.JoinCode(t.Context(), d, f.room)
			if err != nil {
				t.Error(err)
				return
			}
			_, _ = json.Marshal(c)
		})
	}
	wg.Wait()
	if !first.ExpiresAt.Equal(was) {
		t.Errorf("an earlier result changed: %v, was %v", first.ExpiresAt, was)
	}
}

func TestLeavingFrozenRevokesPersistedCodes(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	d, _ := f.display(owner, f.room)
	if err := f.svc.SetJoinSettings(t.Context(), owner, f.room, JoinSettings{Mode: ModeFrozen}); err != nil {
		t.Fatal(err)
	}
	frozen := f.joinCode(d)
	restarted, err := New(t.Context(), Config{Store: f.st, InsecureCookies: true, Now: f.clk.Now, Logger: discard()})
	if err != nil {
		t.Fatal(err)
	}
	if err := restarted.SetJoinSettings(t.Context(), owner, f.room, JoinSettings{Mode: ModeRotating}); err != nil {
		t.Fatal(err)
	}
	if _, err := restarted.Redeem(t.Context(), Redemption{Token: tokenOf(t, frozen.URL), Name: "Late"}); !errors.Is(err, ErrInviteInvalid) {
		t.Errorf("frozen code survived leaving frozen after a restart: %v", err)
	}
}

func TestMeNeverShowsALimboedApproval(t *testing.T) {
	a := newApprovalRoom(t)
	var users []Principal
	for i := range 10 {
		p, _ := a.request("P" + string(rune('a'+i)))
		users = append(users, p)
	}
	var wg sync.WaitGroup
	wg.Go(func() {
		for _, u := range users {
			if err := a.svc.DecideJoinRequest(t.Context(), a.owner, a.room, u.UserID, true); err != nil {
				t.Error(err)
			}
		}
	})
	for _, u := range users {
		for range 20 {
			me, err := a.svc.Me(t.Context(), u)
			if err != nil {
				t.Fatal(err)
			}
			if len(me.Pending) == 0 && len(me.Rooms) == 0 {
				t.Fatalf("%s looks denied mid-approval", u.Name)
			}
		}
	}
	wg.Wait()
}

func TestInviteResolvesAPendingRequest(t *testing.T) {
	a := newApprovalRoom(t)
	p, _ := a.request("Pat")
	mod, _ := a.join(a.invite(a.owner, a.room, rules.RoleModerator), "Mo")
	if _, err := a.svc.Redeem(t.Context(), Redemption{Token: a.invite(mod, a.room, rules.RoleListener), Existing: &p}); err != nil {
		t.Fatal(err)
	}
	var status, by string
	if err := a.st.DB.QueryRowContext(t.Context(), `SELECT status, coalesce(decided_by, '') FROM join_requests WHERE user_id = ?`, p.UserID).Scan(&status, &by); err != nil {
		t.Fatal(err)
	}
	if status != "approved" || by != mod.UserID {
		t.Errorf("request %s by %q", status, by)
	}
	if me, _ := a.svc.Me(t.Context(), p); len(me.Pending) != 0 || len(me.Rooms) != 1 {
		t.Errorf("me %+v", me)
	}
}

func TestBanEndsTheDisplaysOfItsPairer(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	mod, _ := f.join(f.invite(owner, f.room, rules.RoleModerator), "Mo")
	d, cookie := f.display(mod, f.room)
	var ended []string
	defer f.svc.OnRevoke(func(r Revocation) { ended = append(ended, r.DeviceID) })()
	f.svc.UserBanned(f.room, mod.UserID)
	if len(ended) != 0 {
		t.Fatalf("ended displays of an unbanned pairer: %v", ended)
	}
	if err := f.st.UpsertUserBan(t.Context(), db.UpsertUserBanParams{RoomID: f.room, UserID: nullString(mod.UserID), ByUserID: owner.UserID, CreatedAt: 1}); err != nil {
		t.Fatal(err)
	}
	f.svc.UserBanned(f.room, mod.UserID)
	if !slices.Equal(ended, []string{d.DeviceID}) || f.svc.DeviceActive(d.DeviceID) {
		t.Errorf("ended %v, active %v", ended, f.svc.DeviceActive(d.DeviceID))
	}
	if _, err := f.authenticate(cookie); !errors.Is(err, ErrUnauthenticated) {
		t.Errorf("display of a banned pairer: %v", err)
	}
}

func TestJoinSettingsReadableWithManageRoom(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	co, _ := f.join(f.invite(owner, f.room, rules.RoleOwner), "Co")
	deny := false
	if err := f.svc.SetMember(t.Context(), owner, f.room, co.UserID, MemberChange{Overrides: map[rules.Permission]*bool{rules.Invite: &deny}}); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.GetJoinSettings(t.Context(), co, f.room); err != nil {
		t.Errorf("manage_room without invite: %v", err)
	}
}

func TestBannedDisplayGetsNoJoinCode(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	d, cookie := f.display(owner, f.room)
	if err := f.st.UpsertUserBan(t.Context(), db.UpsertUserBanParams{RoomID: f.room, UserID: nullString(d.UserID), ByUserID: owner.UserID, CreatedAt: 1}); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.JoinCode(t.Context(), d, f.room); !errors.Is(err, ErrForbidden) {
		t.Errorf("banned display: %v", err)
	}
	if rec := f.do(http.MethodPost, "/api/rooms/main/join-code", cookie, "{}"); rec.Code != http.StatusForbidden {
		t.Errorf("banned display over HTTP: %d", rec.Code)
	}
}

func TestJoinCodeOfALapsedIssuerIsReplaced(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	mod, _ := f.join(f.invite(owner, f.room, rules.RoleModerator), "Mo")
	modDisplay, _ := f.display(mod, f.room)
	ownerDisplay, _ := f.display(owner, f.room)
	stale := f.joinCode(modDisplay)
	listener := rules.RoleListener
	if err := f.svc.SetMember(t.Context(), owner, f.room, mod.UserID, MemberChange{Role: &listener}); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.Redeem(t.Context(), Redemption{Token: tokenOf(t, stale.URL), Name: "Late"}); !errors.Is(err, ErrInviteInvalid) {
		t.Errorf("code of a demoted issuer: %v", err)
	}
	fresh := f.joinCode(ownerDisplay)
	if fresh.URL == stale.URL {
		t.Fatal("reused the code of a demoted issuer")
	}
	f.join(tokenOf(t, fresh.URL), "Fresh")

	moderator := rules.RoleModerator
	if err := f.svc.SetMember(t.Context(), owner, f.room, mod.UserID, MemberChange{Role: &moderator}); err != nil {
		t.Fatal(err)
	}
	modDisplay, _ = f.display(mod, f.room)
	f.clk.Add(rotateEvery)
	banned := f.joinCode(modDisplay)
	if err := f.st.UpsertUserBan(t.Context(), db.UpsertUserBanParams{RoomID: f.room, UserID: nullString(mod.UserID), ByUserID: owner.UserID, CreatedAt: 1}); err != nil {
		t.Fatal(err)
	}
	again := f.joinCode(ownerDisplay)
	if again.URL == banned.URL {
		t.Fatal("reused the code of a banned issuer")
	}
	f.join(tokenOf(t, again.URL), "Again")
}

func TestJoinCodeCarriesServerTime(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	d, cookie := f.display(owner, f.room)
	f.clk.Add(1500 * time.Millisecond)
	if c := f.joinCode(d); !c.ServerNow.Equal(f.clk.Now()) {
		t.Errorf("serverNow %v, want %v", c.ServerNow, f.clk.Now())
	}
	if err := f.svc.SetJoinSettings(t.Context(), owner, f.room, JoinSettings{Mode: ModeHidden}); err != nil {
		t.Fatal(err)
	}
	rec := f.do(http.MethodPost, "/api/rooms/main/join-code", cookie, "{}")
	if !strings.Contains(rec.Body.String(), `"serverNow":"2026-12-16T12:00:01.5Z"`) {
		t.Errorf("hidden join code %s", rec.Body)
	}
}

func TestUsersWithJoinSkipApproval(t *testing.T) {
	f := newFixture(t, func(c *Config) { c.DevAuth = true })
	owner, _ := f.owner()
	d, _ := f.display(owner, f.other)
	if err := f.svc.SetJoinSettings(t.Context(), owner, f.other, JoinSettings{Mode: ModeRotating, Approval: true}); err != nil {
		t.Fatal(err)
	}
	dev, _, err := f.svc.DevSignIn(t.Context(), "Dee")
	if err != nil {
		t.Fatal(err)
	}
	for _, p := range []Principal{owner, dev} {
		j, err := f.svc.Redeem(t.Context(), Redemption{Token: tokenOf(t, f.joinCode(d).URL), Existing: &p})
		if err != nil || j.Pending {
			t.Errorf("%s: %+v %v", p.Name, j, err)
		}
	}
	if reqs, _ := f.svc.ListJoinRequests(t.Context(), owner, f.other); len(reqs) != 0 {
		t.Errorf("requests %+v", reqs)
	}
}

func TestPairerLossRevokesDisplaysInTheSameCommit(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	for _, remove := range []bool{false, true} {
		mod, _ := f.join(f.invite(owner, f.room, rules.RoleModerator), "Mo")
		d, _ := f.display(mod, f.room)
		var err error
		if remove {
			err = f.svc.RemoveMember(t.Context(), owner, f.room, mod.UserID)
		} else {
			dj := rules.RoleDJ
			err = f.svc.SetMember(t.Context(), owner, f.room, mod.UserID, MemberChange{Role: &dj})
		}
		if err != nil {
			t.Fatal(err)
		}
		if f.svc.DeviceActive(d.DeviceID) {
			t.Fatalf("remove=%v: display of a lapsed pairer still active", remove)
		}
		evs, _ := f.st.ListAuthEvents(t.Context())
		n := len(evs)
		want := "role_changed"
		if remove {
			want = "member_removed"
		}
		if evs[n-2].Kind != "device_revoked" || !strings.Contains(evs[n-2].Data.String, d.DeviceID) || evs[n-1].Kind != want {
			t.Errorf("remove=%v: last events %s, %s", remove, evs[n-2].Kind, evs[n-1].Kind)
		}
	}
}

func TestDenyKeepsASessionWithAnotherPendingRequest(t *testing.T) {
	a := newApprovalRoom(t)
	other, _ := a.fixture.display(a.owner, a.other)
	if err := a.svc.SetJoinSettings(t.Context(), a.owner, a.other, JoinSettings{Mode: ModeRotating, Approval: true}); err != nil {
		t.Fatal(err)
	}
	p, cookie := a.request("Pat")
	if j, err := a.svc.Redeem(t.Context(), Redemption{Token: tokenOf(t, a.joinCode(other).URL), Existing: &p}); err != nil || !j.Pending {
		t.Fatalf("second request: %+v %v", j, err)
	}
	if err := a.svc.DecideJoinRequest(t.Context(), a.owner, a.room, p.UserID, false); err != nil {
		t.Fatal(err)
	}
	if _, err := a.authenticate(cookie); err != nil {
		t.Fatalf("revoked with a request still pending: %v", err)
	}
	if me, _ := a.svc.Me(t.Context(), p); !slices.Equal(me.Pending, []string{"other"}) {
		t.Errorf("pending %v", me.Pending)
	}
	if err := a.svc.DecideJoinRequest(t.Context(), a.owner, a.other, p.UserID, false); err != nil {
		t.Fatal(err)
	}
	if _, err := a.authenticate(cookie); !errors.Is(err, ErrUnauthenticated) {
		t.Errorf("kept with nothing left: %v", err)
	}
}

func TestHandoffCarriesServerTime(t *testing.T) {
	f := newFixture(t)
	_, cookie := f.owner()
	f.clk.Add(250 * time.Millisecond)
	rec := f.do(http.MethodPost, "/api/me/handoff", cookie, "{}")
	var h Handoff
	if err := json.Unmarshal(rec.Body.Bytes(), &h); err != nil || !h.ServerNow.Equal(f.clk.Now()) || !h.ExpiresAt.Equal(f.clk.Now().Add(handoffTTL)) {
		t.Fatalf("handoff %d %s", rec.Code, rec.Body)
	}
	if !strings.Contains(rec.Body.String(), `"serverNow":"2026-12-16T12:00:00.25Z"`) {
		t.Errorf("format %s", rec.Body)
	}
}

func TestMeCanHandoff(t *testing.T) {
	f := newFixture(t, func(c *Config) { c.DevAuth = true })
	owner, ownerCookie := f.owner()
	_, displayCookie := f.display(owner, f.room)
	_, devCookie, err := f.svc.DevSignIn(t.Context(), "Dee")
	if err != nil {
		t.Fatal(err)
	}
	for _, c := range []struct {
		name, cookie string
		want         bool
	}{{"owner", ownerCookie, true}, {"display", displayCookie, false}, {"dev", devCookie, false}} {
		rec := f.do(http.MethodGet, "/api/me", c.cookie, "")
		var me Me
		if err := json.Unmarshal(rec.Body.Bytes(), &me); err != nil || me.CanHandoff != c.want {
			t.Errorf("%s: %d %s", c.name, rec.Code, rec.Body)
		}
	}
	rec := f.do(http.MethodGet, "/api/me?dev_name=bot", "", "")
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `"canHandoff":false`) {
		t.Errorf("dev_name: %d %s", rec.Code, rec.Body)
	}
}
