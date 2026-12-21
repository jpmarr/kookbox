package auth

import (
	"encoding/json"
	"errors"
	"net/http"
	"net/url"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func (f *fixture) display(approver Principal, room int64) (Principal, string) {
	f.t.Helper()
	p, err := f.svc.StartPairing(f.t.Context())
	if err != nil {
		f.t.Fatal(err)
	}
	if err := f.svc.ApprovePairing(f.t.Context(), approver, p.Code, room); err != nil {
		f.t.Fatalf("approve: %v", err)
	}
	j, waiting, err := f.svc.ClaimPairing(f.t.Context(), Claim{PollToken: p.PollToken})
	if err != nil || waiting {
		f.t.Fatalf("claim: %v %v", waiting, err)
	}
	d, err := f.authenticate(j.Token)
	if err != nil {
		f.t.Fatal(err)
	}
	return d, j.Token
}

func tokenOf(t *testing.T, link string) string {
	t.Helper()
	u, err := url.Parse(link)
	if err != nil || !strings.HasPrefix(u.Fragment, "t=") {
		t.Fatalf("link %q", link)
	}
	return strings.TrimPrefix(u.Fragment, "t=")
}

func (f *fixture) joinCode(d Principal) JoinCode {
	f.t.Helper()
	c, err := f.svc.JoinCode(f.t.Context(), d, d.Display)
	if err != nil {
		f.t.Fatal(err)
	}
	return c
}

func TestDisplayPairing(t *testing.T) {
	f := newFixture(t, func(c *Config) { c.PublicURL = "https://kook.example/" })
	owner, _ := f.owner()
	p, err := f.svc.StartPairing(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	if len(p.Code) != codeLen || strings.Trim(p.Code, codeAlphabet) != "" || p.URL != "https://kook.example/pair#c="+p.Code {
		t.Fatalf("pairing %+v", p)
	}
	if _, waiting, err := f.svc.ClaimPairing(t.Context(), Claim{PollToken: p.PollToken}); err != nil || !waiting {
		t.Fatalf("claim before approval: %v %v", waiting, err)
	}
	lower := strings.ToLower(p.Code[:4]) + "-" + p.Code[4:]
	if exp, err := f.svc.PreviewPairing(t.Context(), owner, lower); err != nil || !exp.Equal(p.ExpiresAt) {
		t.Fatalf("preview: %v %v", exp, err)
	}
	if err := f.svc.ApprovePairing(t.Context(), owner, p.Code, f.room); err != nil {
		t.Fatal(err)
	}
	if err := f.svc.ApprovePairing(t.Context(), owner, p.Code, f.room); !errors.Is(err, ErrInviteInvalid) {
		t.Fatalf("second approval: %v", err)
	}
	j, waiting, err := f.svc.ClaimPairing(t.Context(), Claim{PollToken: p.PollToken})
	if err != nil || waiting || j.Token == "" {
		t.Fatalf("claim: %+v %v %v", j, waiting, err)
	}
	if _, _, err := f.svc.ClaimPairing(t.Context(), Claim{PollToken: p.PollToken}); !errors.Is(err, ErrInviteInvalid) {
		t.Fatalf("second claim: %v", err)
	}
	d, err := f.authenticate(j.Token)
	if err != nil || d.Display != f.room || d.Name != "Display · Main" {
		t.Fatalf("display %+v %v", d, err)
	}
	rooms, err := f.svc.Rooms(t.Context(), d)
	if err != nil || len(rooms) != 1 || rooms[0].Slug != "main" || !slices.Equal(rooms[0].Permissions, []string{"join"}) {
		t.Fatalf("rooms %+v %v", rooms, err)
	}
	acc := f.svc.Access()
	for _, p := range rules.AllPermissions() {
		if p != rules.Join && acc.ForRoom(f.room).Allows(d.UserID, p) {
			t.Errorf("display may %v", p)
		}
		if acc.ForRoom(f.other).Allows(d.UserID, p) {
			t.Errorf("display may %v in another room", p)
		}
	}
	if acc.CanSearch(d.UserID) {
		t.Error("display may search")
	}
	evs, _ := f.st.ListAuthEvents(t.Context())
	if last := evs[len(evs)-1]; last.Kind != "display_paired" || last.ActorID.String != owner.UserID || last.TargetID.String != d.UserID {
		t.Errorf("audit %+v", last)
	}
}

func TestPairingRefusals(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	lis, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	p, _ := f.svc.StartPairing(t.Context())
	if err := f.svc.ApprovePairing(t.Context(), lis, p.Code, f.room); !errors.Is(err, ErrForbidden) {
		t.Errorf("listener approved: %v", err)
	}
	d, _ := f.display(owner, f.room)
	if err := f.svc.ApprovePairing(t.Context(), d, p.Code, f.room); !errors.Is(err, ErrForbidden) {
		t.Errorf("display approved: %v", err)
	}
	if err := f.svc.ApprovePairing(t.Context(), owner, "ZZZZZZZZ", f.room); !errors.Is(err, ErrInviteInvalid) {
		t.Errorf("unknown code: %v", err)
	}
	f.clk.Add(pairingTTL)
	if err := f.svc.ApprovePairing(t.Context(), owner, p.Code, f.room); !errors.Is(err, ErrInviteInvalid) {
		t.Errorf("expired approval: %v", err)
	}
	if _, _, err := f.svc.ClaimPairing(t.Context(), Claim{PollToken: p.PollToken}); !errors.Is(err, ErrInviteInvalid) {
		t.Errorf("expired claim: %v", err)
	}
	if _, _, err := f.svc.ClaimPairing(t.Context(), Claim{PollToken: "nonsense"}); !errors.Is(err, ErrInviteInvalid) {
		t.Errorf("bad poll token: %v", err)
	}
}

func TestDisplayRestrictedOverHTTP(t *testing.T) {
	f := newFixture(t)
	owner, ownerCookie := f.owner()
	_, cookie := f.display(owner, f.room)
	inviteBody := `{"token":"` + f.invite(owner, f.room, rules.RoleListener) + `","as":""}`
	for _, c := range []struct{ method, path, body string }{
		{http.MethodGet, "/api/me/devices", ""},
		{http.MethodDelete, "/api/me/devices/x", ""},
		{http.MethodPost, "/api/me/handoff", "{}"},
		{http.MethodPost, "/api/handoff/preview", `{"token":"x"}`},
		{http.MethodPost, "/api/handoff", `{"token":"x"}`},
		{http.MethodPost, "/api/join", inviteBody},
		{http.MethodPost, "/api/join/preview", `{"token":"x"}`},
		{http.MethodPost, "/api/display/pair/preview", `{"code":"x"}`},
		{http.MethodPost, "/api/display/pair/approve", `{"code":"x","room":"main"}`},
		{http.MethodGet, "/api/rooms/main/invites", ""},
		{http.MethodPost, "/api/rooms/main/invites", `{"role":"listener","ttlSeconds":600}`},
		{http.MethodGet, "/api/rooms/other/members", ""},
		{http.MethodPut, "/api/rooms/main/members/x", `{"role":"listener"}`},
		{http.MethodDelete, "/api/rooms/main/members/x", ""},
		{http.MethodGet, "/api/rooms/main/join-settings", ""},
		{http.MethodPut, "/api/rooms/main/join-settings", `{"mode":"hidden"}`},
		{http.MethodGet, "/api/rooms/main/join-requests", ""},
		{http.MethodPost, "/api/rooms/main/stream-key", "{}"},
		{http.MethodPost, "/api/rooms/other/join-code", "{}"},
	} {
		if rec := f.do(c.method, c.path, cookie, c.body); rec.Code != http.StatusForbidden {
			t.Errorf("%s %s: %d %s", c.method, c.path, rec.Code, rec.Body)
		}
	}
	var code JoinCode
	if rec := f.do(http.MethodPost, "/api/rooms/main/join-code", ownerCookie, "{}"); rec.Code != http.StatusOK || json.Unmarshal(rec.Body.Bytes(), &code) != nil || code.URL == "" {
		t.Errorf("owner's open display got no join code: %d %s", rec.Code, rec.Body)
	}
	_, lisCookie := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	if rec := f.do(http.MethodPost, "/api/rooms/main/join-code", lisCookie, "{}"); rec.Code != http.StatusForbidden {
		t.Errorf("listener minted a join code: %d", rec.Code)
	}
	rec := f.do(http.MethodGet, "/api/me", cookie, "")
	var me Me
	if err := json.Unmarshal(rec.Body.Bytes(), &me); err != nil || rec.Code != http.StatusOK || me.Display == nil || me.Display.Room != "main" ||
		len(me.Rooms) != 1 || !slices.Equal(me.Rooms[0].Permissions, []string{"join"}) {
		t.Fatalf("me %d %s", rec.Code, rec.Body)
	}
	rec = f.do(http.MethodGet, "/api/rooms/main/members", cookie, "")
	var list struct{ Members []map[string]any }
	if err := json.Unmarshal(rec.Body.Bytes(), &list); err != nil || rec.Code != http.StatusOK || len(list.Members) == 0 {
		t.Fatalf("members %d %s", rec.Code, rec.Body)
	}
	for _, m := range list.Members {
		if m["name"] == "" || m["role"] != "" || m["permissions"] != nil || m["overrides"] != nil || m["devices"] != nil || m["display"] != nil {
			t.Errorf("display sees %v", m)
		}
	}
	if rec := f.do(http.MethodPost, "/api/rooms/main/join-code", cookie, "{}"); rec.Code != http.StatusOK {
		t.Errorf("join code: %d %s", rec.Code, rec.Body)
	}
	if rec := f.do(http.MethodDelete, "/api/session", cookie, ""); rec.Code != http.StatusNoContent {
		t.Errorf("sign out: %d", rec.Code)
	}
	if _, err := f.authenticate(cookie); err == nil {
		t.Error("display still signed in")
	}
}

func TestDisplayLapsesWithItsPairer(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	mod, _ := f.join(f.invite(owner, f.room, rules.RoleModerator), "Mo")
	d, cookie := f.display(mod, f.room)
	var ended []string
	defer f.svc.OnRevoke(func(r Revocation) { ended = append(ended, r.DeviceID) })()
	listener := rules.RoleListener
	if err := f.svc.SetMember(t.Context(), owner, f.room, mod.UserID, MemberChange{Role: &listener}); err != nil {
		t.Fatal(err)
	}
	if !slices.Contains(ended, d.DeviceID) || f.svc.DeviceActive(d.DeviceID) {
		t.Errorf("lapsed display not revoked: ended %v", ended)
	}
	if _, err := f.authenticate(cookie); !errors.Is(err, ErrUnauthenticated) {
		t.Fatalf("lapsed display: %v", err)
	}
	moderator := rules.RoleModerator
	if err := f.svc.SetMember(t.Context(), owner, f.room, mod.UserID, MemberChange{Role: &moderator}); err != nil {
		t.Fatal(err)
	}
	if _, err := f.authenticate(cookie); !errors.Is(err, ErrUnauthenticated) {
		t.Fatalf("revoked display came back: %v", err)
	}
	d, cookie = f.display(mod, f.room)
	if err := f.st.UpsertUserBan(t.Context(), db.UpsertUserBanParams{RoomID: f.room, UserID: nullString(mod.UserID), ByUserID: owner.UserID, CreatedAt: 1}); err != nil {
		t.Fatal(err)
	}
	for range 40 {
		if _, err := f.authenticate(cookie); !errors.Is(err, ErrUnauthenticated) {
			t.Fatalf("display of a banned pairer: %v", err)
		}
	}
	if _, err := f.st.DeleteUserBan(t.Context(), db.DeleteUserBanParams{RoomID: f.room, UserID: nullString(mod.UserID)}); err != nil {
		t.Fatal(err)
	}
	if _, err := f.authenticate(cookie); err != nil {
		t.Fatalf("display after the ban lifted (and not rate limited): %v", err)
	}
	if err := f.svc.RemoveMember(t.Context(), owner, f.room, d.UserID); err != nil {
		t.Fatal(err)
	}
	if f.svc.Access().ForRoom(f.room).Allows(d.UserID, rules.Join) {
		t.Error("removed display may still join")
	}
	if _, err := f.svc.JoinCode(t.Context(), d, f.room); !errors.Is(err, ErrUnauthenticated) {
		t.Errorf("removed display minted a join code: %v", err)
	}
}

func TestDisplayReloadedAfterRestart(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	d, _ := f.display(owner, f.room)
	again, err := New(t.Context(), Config{Store: f.st, Now: f.clk.Now, Logger: discard()})
	if err != nil {
		t.Fatal(err)
	}
	if again.Access().ForRoom(f.room).Allows(d.UserID, rules.RequestTrack) || !again.Access().ForRoom(f.room).Allows(d.UserID, rules.Join) {
		t.Error("display rights not restored")
	}
}

func TestJoinCodeRotates(t *testing.T) {
	f := newFixture(t, func(c *Config) { c.PublicURL = "http://kook.lan:8080" })
	owner, _ := f.owner()
	d, _ := f.display(owner, f.room)
	start := f.clk.Now()
	c := f.joinCode(d)
	if c.Mode != ModeRotating || c.Approval || !strings.HasPrefix(c.URL, "http://kook.lan:8080/join#t=") ||
		!c.RotatesAt.Equal(start.Add(rotateEvery)) || !c.ExpiresAt.Equal(start.Add(rotateEvery+rotateGrace)) {
		t.Fatalf("code %+v", c)
	}
	f.clk.Add(time.Minute)
	if again := f.joinCode(d); again.URL != c.URL {
		t.Fatal("rotated early")
	}
	f.clk.Add(time.Minute)
	next := f.joinCode(d)
	if next.URL == c.URL || !next.RotatesAt.Equal(f.clk.Now().Add(rotateEvery)) {
		t.Fatalf("no rotation: %+v", next)
	}
	f.clk.Add(rotateGrace - time.Second)
	f.join(tokenOf(t, c.URL), "Grace")
	f.clk.Add(time.Second)
	if _, err := f.svc.Redeem(t.Context(), Redemption{Token: tokenOf(t, c.URL), Name: "Late"}); !errors.Is(err, ErrInviteInvalid) {
		t.Fatalf("old code after grace: %v", err)
	}
	invs, err := f.svc.ListInvites(t.Context(), owner, f.room)
	if err != nil || len(invs) != 0 {
		t.Errorf("display invites listed: %+v %v", invs, err)
	}
}

func TestJoinCodeMaxUses(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	d, _ := f.display(owner, f.room)
	c := f.joinCode(d)
	tok := tokenOf(t, c.URL)
	for range rotatingUses {
		f.join(tok, "Guest")
	}
	if _, err := f.svc.Redeem(t.Context(), Redemption{Token: tok, Name: "Extra"}); !errors.Is(err, ErrInviteInvalid) {
		t.Fatalf("use %d: %v", rotatingUses+1, err)
	}
	if next := f.joinCode(d); next.URL == c.URL {
		t.Error("a used-up code was not replaced")
	}
	row, err := f.st.GetInvite(t.Context(), mustInviteID(t, f, tok))
	if err != nil || row.Display != 1 || row.Role != "listener" {
		t.Errorf("invite %+v %v", row, err)
	}
	if err := f.svc.RevokeInvite(t.Context(), owner, f.room, row.ID); !errors.Is(err, ErrNotFound) {
		t.Errorf("revoked a display invite directly: %v", err)
	}
}

func mustInviteID(t *testing.T, f *fixture, raw string) string {
	t.Helper()
	hash, _ := hashToken(raw)
	var id string
	if err := f.st.DB.QueryRowContext(t.Context(), `SELECT id FROM invites WHERE token_hash = ?`, hash).Scan(&id); err != nil {
		t.Fatal(err)
	}
	return id
}

func TestJoinCodeFrozen(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	d, _ := f.display(owner, f.room)
	if err := f.svc.SetJoinSettings(t.Context(), owner, f.room, JoinSettings{Mode: ModeFrozen}); err != nil {
		t.Fatal(err)
	}
	first := f.clk.Now()
	c := f.joinCode(d)
	if c.Mode != ModeFrozen || c.RotatesAt != nil || !c.ExpiresAt.Equal(first.Add(frozenTTL)) {
		t.Fatalf("frozen %+v", c)
	}
	hardCap := first.Add(frozenCap)
	var want time.Time
	for !want.Equal(hardCap) {
		f.clk.Add(9 * time.Minute)
		want = f.clk.Now().Add(frozenTTL)
		if want.After(hardCap) {
			want = hardCap
		}
		next := f.joinCode(d)
		if next.URL != c.URL || !next.ExpiresAt.Equal(want) {
			t.Fatalf("frozen code changed at %v: %+v", f.clk.Now().Sub(first), next)
		}
	}
	f.clk.Add(frozenTTL)
	renewed := f.joinCode(d)
	if renewed.URL == c.URL {
		t.Fatal("frozen code outlived its cap")
	}
	f.clk.Add(frozenTTL)
	if lapsed := f.joinCode(d); lapsed.URL == renewed.URL {
		t.Fatal("a lapsed frozen code was revived")
	}
	frozen := f.joinCode(d)
	if err := f.svc.SetJoinSettings(t.Context(), owner, f.room, JoinSettings{Mode: ModeRotating}); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.Redeem(t.Context(), Redemption{Token: tokenOf(t, frozen.URL), Name: "Late"}); !errors.Is(err, ErrInviteInvalid) {
		t.Errorf("frozen code survived leaving frozen: %v", err)
	}
	if rot := f.joinCode(d); rot.URL == frozen.URL || rot.RotatesAt == nil {
		t.Errorf("no rotation after leaving frozen: %+v", rot)
	}
}

func TestHideRevokesDisplayInvites(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	d, _ := f.display(owner, f.room)
	old := f.joinCode(d)
	f.clk.Add(rotateEvery)
	cur := f.joinCode(d)
	regular := f.invite(owner, f.room, rules.RoleListener)
	if err := f.svc.SetJoinSettings(t.Context(), owner, f.room, JoinSettings{Mode: ModeHidden}); err != nil {
		t.Fatal(err)
	}
	for _, c := range []JoinCode{old, cur} {
		if _, err := f.svc.Redeem(t.Context(), Redemption{Token: tokenOf(t, c.URL), Name: "X"}); !errors.Is(err, ErrInviteInvalid) {
			t.Errorf("display code after hide: %v", err)
		}
	}
	f.join(regular, "Regular")
	if c := f.joinCode(d); c.Mode != ModeHidden || c.URL != "" || c.ExpiresAt != nil {
		t.Fatalf("hidden code %+v", c)
	}
	if err := f.svc.SetJoinSettings(t.Context(), owner, f.room, JoinSettings{Mode: ModeRotating}); err != nil {
		t.Fatal(err)
	}
	fresh := f.joinCode(d)
	if err := f.st.UpsertJoinSettings(t.Context(), db.UpsertJoinSettingsParams{RoomID: f.room, Mode: ModeHidden, UpdatedAt: 1}); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.Redeem(t.Context(), Redemption{Token: tokenOf(t, fresh.URL), Name: "X"}); !errors.Is(err, ErrInviteInvalid) {
		t.Errorf("redeemed while hidden: %v", err)
	}
}

func TestJoinSettingsNeedRights(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	mod, _ := f.join(f.invite(owner, f.room, rules.RoleModerator), "Mo")
	lis, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	if err := f.svc.SetJoinSettings(t.Context(), mod, f.room, JoinSettings{Mode: ModeHidden}); !errors.Is(err, ErrForbidden) {
		t.Errorf("moderator changed settings: %v", err)
	}
	if err := f.svc.SetJoinSettings(t.Context(), owner, f.room, JoinSettings{Mode: "open"}); !errors.Is(err, ErrInvalid) {
		t.Errorf("bad mode: %v", err)
	}
	if set, err := f.svc.GetJoinSettings(t.Context(), mod, f.room); err != nil || set.Mode != ModeRotating || set.Approval {
		t.Errorf("default settings %+v %v", set, err)
	}
	if _, err := f.svc.GetJoinSettings(t.Context(), lis, f.room); !errors.Is(err, ErrForbidden) {
		t.Errorf("listener read settings: %v", err)
	}
	rec := f.do(http.MethodPut, "/api/rooms/main/join-settings", "", `{"mode":"frozen","approval":true}`)
	if rec.Code != http.StatusUnauthorized {
		t.Errorf("anonymous put: %d", rec.Code)
	}
	if err := f.svc.SetJoinSettings(t.Context(), owner, f.room, JoinSettings{Mode: ModeFrozen, Approval: true}); err != nil {
		t.Fatal(err)
	}
	evs, _ := f.st.ListAuthEvents(t.Context())
	if last := evs[len(evs)-1]; last.Kind != "join_settings_changed" || last.Data.String != `{"approval":true,"mode":"frozen"}` {
		t.Errorf("audit %+v", last)
	}
}
