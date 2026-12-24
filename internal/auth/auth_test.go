package auth

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"net/url"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type clock struct {
	mu  sync.Mutex
	now time.Time
}

func (c *clock) Now() time.Time {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.now
}

func (c *clock) Add(d time.Duration) {
	c.mu.Lock()
	c.now = c.now.Add(d)
	c.mu.Unlock()
}

type fixture struct {
	t     *testing.T
	st    *store.Store
	svc   *Service
	clk   *clock
	room  int64
	other int64
	h     http.Handler
	host  string
}

func newFixture(t *testing.T, mutate ...func(*Config)) *fixture {
	t.Helper()
	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	main, err := st.EnsureRoom(t.Context(), "main", "Main")
	if err != nil {
		t.Fatal(err)
	}
	other, err := st.CreateRoom(t.Context(), db.CreateRoomParams{Slug: "other", Name: "Other", CreatedAt: 1})
	if err != nil {
		t.Fatal(err)
	}
	f := &fixture{t: t, st: st, clk: &clock{now: time.Date(2026, 12, 16, 12, 0, 0, 0, time.UTC)}, room: main.ID, other: other.ID}
	cfg := Config{Store: st, Now: f.clk.Now, Logger: discard()}
	for _, m := range mutate {
		m(&cfg)
	}
	f.svc, err = New(t.Context(), cfg)
	if err != nil {
		t.Fatal(err)
	}
	f.h = f.svc.Handler()
	if u, err := url.Parse(cfg.PublicURL); err == nil && u.Host != "" {
		f.host = u.Host
	}
	return f
}

func discard() *slog.Logger { return slog.New(slog.DiscardHandler) }

func (f *fixture) owner() (Principal, string) {
	f.t.Helper()
	tok, ok, err := f.svc.Bootstrap(f.t.Context(), f.room, false)
	if err != nil || !ok {
		f.t.Fatalf("bootstrap: %v %v", ok, err)
	}
	j, err := f.svc.Redeem(f.t.Context(), Redemption{Token: tok, Name: "Olive"})
	if err != nil {
		f.t.Fatal(err)
	}
	return j.Principal, j.Token
}

func (f *fixture) invite(by Principal, room int64, role rules.Role) string {
	f.t.Helper()
	inv, err := f.svc.CreateInvite(f.t.Context(), by, room, role, time.Hour, nil)
	if err != nil {
		f.t.Fatalf("invite %v: %v", role, err)
	}
	return inv.Token
}

func (f *fixture) join(token, name string) (Principal, string) {
	f.t.Helper()
	j, err := f.svc.Redeem(f.t.Context(), Redemption{Token: token, Name: name})
	if err != nil {
		f.t.Fatalf("redeem: %v", err)
	}
	return j.Principal, j.Token
}

func (f *fixture) do(method, path, cookie, body string) *httptest.ResponseRecorder {
	f.t.Helper()
	var rd io.Reader
	if body != "" {
		rd = strings.NewReader(body)
	}
	req := httptest.NewRequest(method, path, rd)
	if f.host != "" {
		req.Host = f.host
	}
	if body != "" {
		req.Header.Set("Content-Type", "application/json")
	}
	if cookie != "" {
		req.AddCookie(&http.Cookie{Name: sessionCookie, Value: cookie})
	}
	rec := httptest.NewRecorder()
	f.h.ServeHTTP(rec, req)
	return rec
}

func (f *fixture) authenticate(cookie string) (Principal, error) {
	req := httptest.NewRequest(http.MethodGet, "/ws", nil)
	req.AddCookie(&http.Cookie{Name: sessionCookie, Value: cookie})
	return f.svc.Authenticate(httptest.NewRecorder(), req)
}

func TestBootstrapMakesServerOwner(t *testing.T) {
	f := newFixture(t)
	p, tok := f.owner()
	if !p.ServerOwner || p.DeviceID == "" || tok == "" {
		t.Fatalf("owner = %+v", p)
	}
	perms := f.svc.Access().ForRoom(f.other)
	if !perms.Allows(p.UserID, rules.ManageRoom) {
		t.Error("server owner lacks ManageRoom in another room")
	}
	if _, ok, err := f.svc.Bootstrap(t.Context(), f.room, false); ok || err != nil {
		t.Errorf("second bootstrap issued: %v %v", ok, err)
	}
	got, err := f.authenticate(tok)
	if err != nil || got.UserID != p.UserID || !got.ServerOwner {
		t.Fatalf("authenticate = %+v %v", got, err)
	}
}

func TestBootstrapIsExclusiveAndSingleUse(t *testing.T) {
	f := newFixture(t)
	first, _, _ := f.svc.Bootstrap(t.Context(), f.room, false)
	second, _, _ := f.svc.Bootstrap(t.Context(), f.room, false)
	if _, err := f.svc.Redeem(t.Context(), Redemption{Token: first, Name: "A"}); !errors.Is(err, ErrInviteInvalid) {
		t.Fatalf("superseded bootstrap: %v", err)
	}
	owner, _ := f.join(second, "B")
	if _, err := f.svc.Redeem(t.Context(), Redemption{Token: second, Name: "C"}); !errors.Is(err, ErrInviteInvalid) {
		t.Fatalf("reused bootstrap: %v", err)
	}
	listener, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lis")
	for _, existing := range []*Principal{nil, &listener} {
		forced, ok, err := f.svc.Bootstrap(t.Context(), f.room, true)
		if !ok || err != nil {
			t.Fatalf("forced bootstrap: %v %v", ok, err)
		}
		j, err := f.svc.Redeem(t.Context(), Redemption{Token: forced, Name: "Someone", Avatar: "bolt:teal", Existing: existing})
		if err != nil || j.Principal.UserID != owner.UserID || j.Token == "" || f.svc.Access().Name(owner.UserID) != "B" || f.svc.Access().Avatar(owner.UserID) != "" {
			t.Errorf("forced link from %v: %+v %v, want the existing owner", existing, j.Principal, err)
		}
	}
	if f.svc.Access().serverOwner(listener.UserID) {
		t.Error("forced link promoted the signed-in listener")
	}

	fresh := newFixture(t)
	forced, _, _ := fresh.svc.Bootstrap(t.Context(), fresh.room, true)
	if p, _ := fresh.join(forced, "First"); !p.ServerOwner {
		t.Error("forced link with no owner did not make one")
	}
}

func TestBootstrapExpires(t *testing.T) {
	f := newFixture(t)
	tok, _, _ := f.svc.Bootstrap(t.Context(), f.room, false)
	f.clk.Add(bootstrapTTL + time.Second)
	if _, err := f.svc.Redeem(t.Context(), Redemption{Token: tok, Name: "Late"}); !errors.Is(err, ErrInviteInvalid) {
		t.Fatalf("expired bootstrap: %v", err)
	}
}

func TestPreviewInviteNamesTheOwnerOfAForcedLink(t *testing.T) {
	f := newFixture(t)
	fresh, _, _ := f.svc.Bootstrap(t.Context(), f.room, true)
	if pv, err := f.svc.PreviewInvite(t.Context(), fresh); pv != nil || err != nil {
		t.Errorf("forced link with no owner: %+v %v", pv, err)
	}
	boot, _, _ := f.svc.Bootstrap(t.Context(), f.room, false)
	if pv, err := f.svc.PreviewInvite(t.Context(), boot); pv != nil || err != nil {
		t.Errorf("unforced bootstrap: %+v %v", pv, err)
	}
	owner, err := f.svc.Redeem(t.Context(), Redemption{Token: boot, Name: "Olive", Avatar: "bolt:teal"})
	if err != nil {
		t.Fatal(err)
	}
	if pv, err := f.svc.PreviewInvite(t.Context(), f.invite(owner.Principal, f.room, rules.RoleListener)); pv != nil || err != nil {
		t.Errorf("guest invite: %+v %v", pv, err)
	}
	forced, _, _ := f.svc.Bootstrap(t.Context(), f.room, true)
	for range 2 {
		rec := f.do(http.MethodPost, "/api/join/preview", "", `{"token":"`+forced+`"}`)
		if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `"signInAs":{"userId":"`+owner.Principal.UserID+`","name":"Olive","avatar":"bolt:teal"}`) {
			t.Fatalf("preview = %d %s", rec.Code, rec.Body)
		}
	}
	rec := f.do(http.MethodPost, "/api/join", "", `{"token":"`+forced+`","name":"Olive","as":""}`)
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `"avatar":"bolt:teal"`) || !strings.Contains(rec.Body.String(), `"userId":"`+owner.Principal.UserID+`"`) {
		t.Fatalf("join = %d %s", rec.Code, rec.Body)
	}
	if rec := f.do(http.MethodPost, "/api/join/preview", "", `{"token":"`+forced+`"}`); rec.Code != http.StatusOK || rec.Body.String() != "{}\n" {
		t.Errorf("used link preview = %d %q", rec.Code, rec.Body)
	}
}

func TestInviteRolesAndCaps(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	mod, _ := f.join(f.invite(owner, f.room, rules.RoleModerator), "Mo")
	if _, err := f.svc.CreateInvite(t.Context(), mod, f.room, rules.RoleModerator, time.Hour, nil); !errors.Is(err, ErrForbidden) {
		t.Errorf("moderator invited a moderator: %v", err)
	}
	dj, _ := f.join(f.invite(mod, f.room, rules.RoleDJ), "Dee")
	perms := f.svc.Access().ForRoom(f.room)
	if !perms.Allows(dj.UserID, rules.Volume) || perms.Allows(dj.UserID, rules.BanUser) {
		t.Error("dj permissions wrong")
	}
	if _, err := f.svc.CreateInvite(t.Context(), dj, f.room, rules.RoleListener, time.Hour, nil); !errors.Is(err, ErrForbidden) {
		t.Errorf("dj invited: %v", err)
	}
	if f.svc.Access().ForRoom(f.other).Allows(dj.UserID, rules.Join) {
		t.Error("member of main may join other")
	}
	if _, err := f.svc.CreateInvite(t.Context(), owner, f.room, rules.RoleListener, time.Second, nil); !errors.Is(err, ErrInvalid) {
		t.Errorf("short ttl: %v", err)
	}
}

func TestInviteMaxUsesUnderConcurrency(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	two := int64(2)
	inv, err := f.svc.CreateInvite(t.Context(), owner, f.room, rules.RoleListener, time.Hour, &two)
	if err != nil {
		t.Fatal(err)
	}
	var wg sync.WaitGroup
	var mu sync.Mutex
	ok := 0
	for range 8 {
		wg.Go(func() {
			if _, err := f.svc.Redeem(context.Background(), Redemption{Token: inv.Token, Name: "Guest"}); err == nil {
				mu.Lock()
				ok++
				mu.Unlock()
			}
		})
	}
	wg.Wait()
	if ok != 2 {
		t.Fatalf("%d redemptions, want 2", ok)
	}
}

func TestInviteRecheckedAgainstIssuer(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	mod, _ := f.join(f.invite(owner, f.room, rules.RoleModerator), "Mo")
	pending := f.invite(mod, f.room, rules.RoleDJ)
	listener := rules.RoleListener
	if err := f.svc.SetMember(t.Context(), owner, f.room, mod.UserID, MemberChange{Role: &listener}); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.Redeem(t.Context(), Redemption{Token: pending, Name: "Late"}); !errors.Is(err, ErrInviteInvalid) {
		t.Fatalf("invite from demoted moderator: %v", err)
	}
}

func TestRedeemSignedInAddsMembershipWithoutDevice(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	dj, _ := f.join(f.invite(owner, f.room, rules.RoleDJ), "Dee")
	j, err := f.svc.Redeem(t.Context(), Redemption{Token: f.invite(owner, f.other, rules.RoleListener), Existing: &dj})
	if err != nil || j.Token != "" || j.Principal.UserID != dj.UserID {
		t.Fatalf("redeem signed in: %+v %v", j, err)
	}
	if !f.svc.Access().ForRoom(f.other).Allows(dj.UserID, rules.Join) {
		t.Error("membership not added")
	}
	j, err = f.svc.Redeem(t.Context(), Redemption{Token: f.invite(owner, f.room, rules.RoleListener), Existing: &dj})
	if err != nil {
		t.Fatal(err)
	}
	if !f.svc.Access().ForRoom(f.room).Allows(j.Principal.UserID, rules.Volume) {
		t.Error("a lower-role invite downgraded the member")
	}
}

func TestSessionSlidesAndExpires(t *testing.T) {
	f := newFixture(t)
	_, tok := f.owner()
	f.clk.Add(sessionTTL - time.Hour)
	req := httptest.NewRequest(http.MethodGet, "/ws", nil)
	req.AddCookie(&http.Cookie{Name: sessionCookie, Value: tok})
	rec := httptest.NewRecorder()
	if _, err := f.svc.Authenticate(rec, req); err != nil {
		t.Fatal(err)
	}
	if cs := rec.Result().Cookies(); len(cs) != 1 || cs[0].MaxAge != int(sessionTTL.Seconds()) || !cs[0].HttpOnly {
		t.Fatalf("refreshed cookie = %+v", cs)
	}
	f.clk.Add(2 * time.Hour)
	if _, err := f.authenticate(tok); err != nil {
		t.Fatalf("slid session expired at the original expiry: %v", err)
	}
	f.clk.Add(sessionTTL + time.Minute)
	if _, err := f.authenticate(tok); !errors.Is(err, ErrUnauthenticated) {
		t.Fatalf("expired session: %v", err)
	}
}

func TestSlideWritesAtMostHourly(t *testing.T) {
	f := newFixture(t)
	_, tok := f.owner()
	req := httptest.NewRequest(http.MethodGet, "/ws", nil)
	req.AddCookie(&http.Cookie{Name: sessionCookie, Value: tok})
	rec := httptest.NewRecorder()
	f.clk.Add(time.Minute)
	if _, err := f.svc.Authenticate(rec, req); err != nil || len(rec.Result().Cookies()) != 0 {
		t.Fatalf("refreshed within the hour: %v %v", err, rec.Result().Cookies())
	}
}

func TestRevokeDevicePublishesAndRejects(t *testing.T) {
	f := newFixture(t)
	owner, ownerTok := f.owner()
	guest, guestTok := f.join(f.invite(owner, f.room, rules.RoleListener), "Gus")
	var got []Revocation
	cancel := f.svc.OnRevoke(func(r Revocation) { got = append(got, r) })
	defer cancel()

	if err := f.svc.RevokeDevice(t.Context(), guest, "", owner.DeviceID); !errors.Is(err, ErrNotFound) {
		t.Fatalf("guest revoked the owner's device: %v", err)
	}
	if err := f.svc.RevokeDevice(t.Context(), owner, owner.UserID, guest.DeviceID); !errors.Is(err, ErrNotFound) {
		t.Fatalf("device/user mismatch accepted: %v", err)
	}
	if err := f.svc.RevokeDevice(t.Context(), owner, guest.UserID, guest.DeviceID); err != nil {
		t.Fatal(err)
	}
	if len(got) != 1 || got[0].DeviceID != guest.DeviceID {
		t.Fatalf("revocations = %+v", got)
	}
	if _, err := f.authenticate(guestTok); !errors.Is(err, ErrUnauthenticated) {
		t.Fatalf("revoked device: %v", err)
	}
	if f.svc.DeviceActive(guest.DeviceID) || !f.svc.DeviceActive(owner.DeviceID) {
		t.Error("DeviceActive wrong")
	}
	if _, err := f.authenticate(ownerTok); err != nil {
		t.Fatal(err)
	}
}

func TestOverrideCeilingAndHierarchy(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	mod, _ := f.join(f.invite(owner, f.room, rules.RoleModerator), "Mo")
	mod2, _ := f.join(f.invite(owner, f.room, rules.RoleModerator), "Max")
	lis, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	yes := true
	if err := f.svc.SetMember(t.Context(), mod, f.room, lis.UserID, MemberChange{Overrides: map[rules.Permission]*bool{rules.ManageRoom: &yes}}); !errors.Is(err, ErrForbidden) {
		t.Errorf("moderator granted ManageRoom: %v", err)
	}
	if err := f.svc.SetMember(t.Context(), mod, f.room, lis.UserID, MemberChange{Overrides: map[rules.Permission]*bool{rules.BanUser: &yes}}); !errors.Is(err, ErrForbidden) {
		t.Errorf("moderator granted BanUser: %v", err)
	}
	if err := f.svc.SetMember(t.Context(), mod, f.room, lis.UserID, MemberChange{Overrides: map[rules.Permission]*bool{rules.Skip: &yes}}); err != nil {
		t.Fatalf("moderator granted Skip: %v", err)
	}
	perms := f.svc.Access().ForRoom(f.room)
	if !perms.Allows(lis.UserID, rules.Skip) {
		t.Error("Skip override not applied")
	}
	if err := f.svc.SetMember(t.Context(), mod, f.room, mod2.UserID, MemberChange{}); !errors.Is(err, ErrForbidden) {
		t.Errorf("moderator managed a peer: %v", err)
	}
	if perms.Outranks(mod.UserID, owner.UserID) || !perms.Outranks(owner.UserID, mod.UserID) || perms.Outranks(owner.UserID, owner.UserID) {
		t.Error("Outranks wrong")
	}
	dj := rules.RoleDJ
	if err := f.svc.SetMember(t.Context(), owner, f.room, lis.UserID, MemberChange{Role: &dj}); err != nil {
		t.Fatal(err)
	}
	listener := rules.RoleListener
	if err := f.svc.SetMember(t.Context(), owner, f.room, lis.UserID, MemberChange{Role: &listener}); err != nil {
		t.Fatal(err)
	}
	if perms.Allows(lis.UserID, rules.Skip) {
		t.Error("demotion kept overrides")
	}
}

func TestRemoveMemberRevokesAccess(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	lis, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	var got []Revocation
	defer f.svc.OnRevoke(func(r Revocation) { got = append(got, r) })()
	if err := f.svc.RemoveMember(t.Context(), owner, f.room, lis.UserID); err != nil {
		t.Fatal(err)
	}
	if f.svc.Access().ForRoom(f.room).Allows(lis.UserID, rules.Join) {
		t.Error("removed member may still join")
	}
	if len(got) != 1 || got[0].UserID != lis.UserID || got[0].DeviceID != "" {
		t.Errorf("revocations = %+v", got)
	}
}

func TestBannedModeratorCannotInvite(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	mod, _ := f.join(f.invite(owner, f.room, rules.RoleModerator), "Mo")
	if err := f.st.UpsertUserBan(t.Context(), db.UpsertUserBanParams{
		RoomID: f.room, UserID: nullString(mod.UserID), ByUserID: owner.UserID, CreatedAt: 1,
	}); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.CreateInvite(t.Context(), mod, f.room, rules.RoleListener, time.Hour, nil); !errors.Is(err, ErrForbidden) {
		t.Fatalf("banned moderator invited: %v", err)
	}
}

func TestCacheSurvivesRestart(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	lis, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	no := false
	if err := f.svc.SetMember(t.Context(), owner, f.room, lis.UserID, MemberChange{Overrides: map[rules.Permission]*bool{rules.Vote: &no}}); err != nil {
		t.Fatal(err)
	}
	svc, err := New(t.Context(), Config{Store: f.st, Now: f.clk.Now})
	if err != nil {
		t.Fatal(err)
	}
	perms := svc.Access().ForRoom(f.room)
	if !perms.Allows(lis.UserID, rules.Join) || perms.Allows(lis.UserID, rules.Vote) || svc.Access().Name(lis.UserID) != "Lee" {
		t.Fatal("cache not reloaded")
	}
	if !perms.Allows(owner.UserID, rules.ManageRoom) {
		t.Fatal("server owner not reloaded")
	}
}

func TestDevDevicesRejectedWithoutDevAuth(t *testing.T) {
	f := newFixture(t, func(c *Config) { c.DevAuth = true })
	p, tok, err := f.svc.DevSignIn(t.Context(), "Zoë")
	if err != nil || p.UserID != "dev:zoë" {
		t.Fatalf("dev sign in: %+v %v", p, err)
	}
	if !f.svc.Access().ForRoom(f.room).Allows(p.UserID, rules.BanUser) {
		t.Error("dev user is not an owner in dev mode")
	}
	if _, err := f.authenticate(tok); err != nil {
		t.Fatal(err)
	}
	prod, err := New(t.Context(), Config{Store: f.st, Now: f.clk.Now})
	if err != nil {
		t.Fatal(err)
	}
	req := httptest.NewRequest(http.MethodGet, "/ws", nil)
	req.AddCookie(&http.Cookie{Name: sessionCookie, Value: tok})
	if _, err := prod.Authenticate(nil, req); !errors.Is(err, ErrUnauthenticated) {
		t.Fatalf("dev device accepted without dev auth: %v", err)
	}
	if prod.Access().ForRoom(f.room).Allows(p.UserID, rules.Join) {
		t.Error("dev user keeps rights without dev auth")
	}
}

func TestDevNameParam(t *testing.T) {
	f := newFixture(t, func(c *Config) { c.DevAuth = true })
	p, err := f.svc.Authenticate(nil, httptest.NewRequest(http.MethodGet, "/ws?dev_name=bot1", nil))
	if err != nil || p.Name != "bot1" || p.DeviceID != "" {
		t.Fatalf("scripted: %+v %v", p, err)
	}
	browser := httptest.NewRequest(http.MethodGet, "/ws?dev_name=bot1", nil)
	browser.Header.Set("Origin", "http://example.com")
	if _, err := f.svc.Authenticate(nil, browser); err == nil {
		t.Error("dev_name accepted with an Origin header")
	}
	withBad := httptest.NewRequest(http.MethodGet, "/ws?dev_name=bot1", nil)
	withBad.AddCookie(&http.Cookie{Name: sessionCookie, Value: "bad"})
	if _, err := f.svc.Authenticate(nil, withBad); err == nil {
		t.Error("dev_name used to bypass an invalid cookie")
	}
	prod := newFixture(t)
	if _, err := prod.svc.Authenticate(nil, httptest.NewRequest(http.MethodGet, "/ws?dev_name=bot1", nil)); err == nil {
		t.Error("dev_name accepted without dev auth")
	}
}

func TestFailedCookiesRateLimited(t *testing.T) {
	f := newFixture(t)
	var last error
	for range 20 {
		_, last = f.authenticate("garbage")
	}
	if !errors.Is(last, ErrRateLimited) {
		t.Fatalf("after 20 failures: %v", last)
	}
	f.clk.Add(time.Minute)
	if _, err := f.authenticate("garbage"); !errors.Is(err, ErrUnauthenticated) {
		t.Fatalf("after a minute: %v", err)
	}
}

func TestHTTPJoinAndMe(t *testing.T) {
	f := newFixture(t)
	owner, ownerTok := f.owner()
	rec := f.do(http.MethodPost, "/api/rooms/main/invites", ownerTok, `{"role":"dj","ttlSeconds":3600,"maxUses":1}`)
	if rec.Code != http.StatusCreated {
		t.Fatalf("create invite: %d %s", rec.Code, rec.Body)
	}
	var created struct {
		Invite Invite `json:"invite"`
		Path   string `json:"path"`
	}
	_ = json.Unmarshal(rec.Body.Bytes(), &created)
	if !strings.HasPrefix(created.Path, "/join#t=") || created.Invite.Token == "" {
		t.Fatalf("created = %+v", created)
	}

	rec = f.do(http.MethodPost, "/api/join", "", `{"token":"`+created.Invite.Token+`","name":"Dee"}`)
	if rec.Code != http.StatusOK {
		t.Fatalf("join: %d %s", rec.Code, rec.Body)
	}
	cs := rec.Result().Cookies()
	if len(cs) != 1 || !cs[0].HttpOnly || cs[0].SameSite != http.SameSiteLaxMode {
		t.Fatalf("join cookie = %+v", cs)
	}
	if !strings.Contains(rec.Body.String(), `"room":"main"`) {
		t.Errorf("join body = %s", rec.Body)
	}
	rec = f.do(http.MethodPost, "/api/join", "", `{"token":"`+created.Invite.Token+`","name":"Again"}`)
	if rec.Code != http.StatusGone {
		t.Fatalf("reused invite: %d", rec.Code)
	}
	if rec := f.do(http.MethodGet, "/api/rooms/main/invites", ownerTok, ""); strings.Contains(rec.Body.String(), created.Invite.ID) {
		t.Errorf("used-up invite still listed: %s", rec.Body)
	}

	rec = f.do(http.MethodGet, "/api/me", cs[0].Value, "")
	var me struct {
		Name  string       `json:"name"`
		Rooms []RoomAccess `json:"rooms"`
	}
	_ = json.Unmarshal(rec.Body.Bytes(), &me)
	if rec.Code != http.StatusOK || me.Name != "Dee" || len(me.Rooms) != 1 || me.Rooms[0].Role != "dj" {
		t.Fatalf("me: %d %s", rec.Code, rec.Body)
	}
	if rec := f.do(http.MethodGet, "/api/me", "", ""); rec.Code != http.StatusUnauthorized || !strings.Contains(rec.Body.String(), `"devAuth":false`) {
		t.Fatalf("me signed out: %d %s", rec.Code, rec.Body)
	}

	rec = f.do(http.MethodGet, "/api/rooms/main/members", ownerTok, "")
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), owner.DeviceID) {
		t.Fatalf("members: %d %s", rec.Code, rec.Body)
	}
	if rec := f.do(http.MethodGet, "/api/rooms/nope/members", ownerTok, ""); rec.Code != http.StatusNotFound {
		t.Fatalf("unknown room: %d", rec.Code)
	}

	if rec := f.do(http.MethodDelete, "/api/session", cs[0].Value, ""); rec.Code != http.StatusNoContent {
		t.Fatalf("sign out: %d", rec.Code)
	}
	if rec := f.do(http.MethodGet, "/api/me", cs[0].Value, ""); rec.Code != http.StatusUnauthorized {
		t.Fatalf("me after sign out: %d", rec.Code)
	}
}

func TestHTTPRejectsCrossOriginAndNonJSON(t *testing.T) {
	f := newFixture(t)
	_, ownerTok := f.owner()
	for _, tc := range []struct{ method, path, body string }{
		{http.MethodPost, "/api/join", `{"token":"x","name":"y"}`},
		{http.MethodDelete, "/api/session", ""},
		{http.MethodPost, "/api/rooms/main/invites", `{"role":"listener","ttlSeconds":60}`},
		{http.MethodPut, "/api/rooms/main/members/u_x", `{}`},
		{http.MethodDelete, "/api/me/devices/d_x", ""},
	} {
		req := httptest.NewRequest(tc.method, tc.path, strings.NewReader(tc.body))
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("Sec-Fetch-Site", "cross-site")
		req.AddCookie(&http.Cookie{Name: sessionCookie, Value: ownerTok})
		rec := httptest.NewRecorder()
		f.h.ServeHTTP(rec, req)
		if rec.Code != http.StatusForbidden {
			t.Errorf("cross-site %s %s: %d", tc.method, tc.path, rec.Code)
		}
	}
	req := httptest.NewRequest(http.MethodPost, "/api/join", strings.NewReader("token=x&name=y"))
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	rec := httptest.NewRecorder()
	f.h.ServeHTTP(rec, req)
	if rec.Code != http.StatusUnsupportedMediaType {
		t.Errorf("form join: %d", rec.Code)
	}
}

func TestSessionCookie(t *testing.T) {
	f := newFixture(t)
	tok, _, _ := f.svc.Bootstrap(t.Context(), f.room, false)
	rec := f.do(http.MethodPost, "/api/join", "", `{"token":"`+tok+`","name":"Olive"}`)
	cs := rec.Result().Cookies()
	if rec.Code != http.StatusOK || len(cs) != 1 || cs[0].Name != sessionCookie || cs[0].Secure || cs[0].Path != "/" {
		t.Fatalf("http cookie = %d %+v", rec.Code, cs)
	}
	session := cs[0].Value

	send := func(method, path string, c *http.Cookie, proto string) []*http.Cookie {
		req := httptest.NewRequest(method, path, nil)
		req.AddCookie(c)
		if proto != "" {
			req.Header.Set("X-Forwarded-Proto", proto)
		}
		rec := httptest.NewRecorder()
		f.h.ServeHTTP(rec, req)
		if rec.Code >= 300 {
			t.Fatalf("%s %s: %d %s", method, path, rec.Code, rec.Body)
		}
		return rec.Result().Cookies()
	}
	byName := func(cs []*http.Cookie) map[string]*http.Cookie {
		m := map[string]*http.Cookie{}
		for _, c := range cs {
			m[c.Name] = c
		}
		return m
	}

	got := byName(send(http.MethodGet, "/api/me", &http.Cookie{Name: legacyCookie, Value: session}, "https"))
	if c := got[sessionCookie]; c == nil || c.Value != session || !c.Secure || c.MaxAge <= 0 {
		t.Errorf("legacy cookie not re-issued as a Secure session cookie: %+v", got)
	}
	if c := got[legacyCookie]; c == nil || c.MaxAge >= 0 {
		t.Errorf("legacy cookie not expired: %+v", got)
	}

	req := httptest.NewRequest(http.MethodGet, "/api/me", nil)
	req.AddCookie(&http.Cookie{Name: sessionCookie, Value: "stale"})
	req.AddCookie(&http.Cookie{Name: legacyCookie, Value: session})
	rec = httptest.NewRecorder()
	f.h.ServeHTTP(rec, req)
	if c := byName(rec.Result().Cookies())[sessionCookie]; c == nil || c.Value != session || !strings.Contains(rec.Body.String(), "Olive") {
		t.Errorf("stale cookie hid a valid legacy one: %s %+v", rec.Body, rec.Result().Cookies())
	}

	got = byName(send(http.MethodDelete, "/api/session", &http.Cookie{Name: legacyCookie, Value: session}, ""))
	if got[sessionCookie] == nil || got[sessionCookie].MaxAge >= 0 || got[legacyCookie] == nil || got[legacyCookie].MaxAge >= 0 {
		t.Errorf("sign-out left a cookie: %+v", got)
	}
}

func TestJoinRateLimited(t *testing.T) {
	f := newFixture(t)
	codes := map[int]int{}
	for range 8 {
		codes[f.do(http.MethodPost, "/api/join", "", `{"token":"bad","name":"x"}`).Code]++
	}
	if codes[http.StatusTooManyRequests] == 0 {
		t.Fatalf("codes = %v", codes)
	}
}

func TestStreamGate(t *testing.T) {
	f := newFixture(t)
	owner, ownerTok := f.owner()
	_, lisTok := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	gate := f.svc.StreamGate(func(ctx context.Context, slug string) (int64, error) { return f.svc.RoomID(ctx, slug) })
	mux := http.NewServeMux()
	mux.Handle("GET /rooms/{id}/stream.mp3", gate(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusOK)
	})))
	get := func(path, cookie string) int {
		req := httptest.NewRequest(http.MethodGet, path, nil)
		if cookie != "" {
			req.AddCookie(&http.Cookie{Name: sessionCookie, Value: cookie})
		}
		rec := httptest.NewRecorder()
		mux.ServeHTTP(rec, req)
		return rec.Code
	}
	if c := get("/rooms/main/stream.mp3", ""); c != http.StatusUnauthorized {
		t.Errorf("anonymous: %d", c)
	}
	if c := get("/rooms/main/stream.mp3", lisTok); c != http.StatusOK {
		t.Errorf("member: %d", c)
	}
	if c := get("/rooms/other/stream.mp3", lisTok); c != http.StatusForbidden {
		t.Errorf("non-member: %d", c)
	}
	if c := get("/rooms/nope/stream.mp3", lisTok); c != http.StatusNotFound {
		t.Errorf("unknown room: %d", c)
	}
	if c := get("/rooms/main/stream.mp3?k=", ""); c != http.StatusUnauthorized {
		t.Errorf("empty key: %d", c)
	}
	rec := f.do(http.MethodPost, "/api/rooms/main/stream-key", ownerTok, `{}`)
	var body struct{ Key, URL string }
	_ = json.Unmarshal(rec.Body.Bytes(), &body)
	if rec.Code != http.StatusOK || body.Key == "" || !strings.HasSuffix(body.URL, "/rooms/main/stream.mp3?k="+body.Key) {
		t.Fatalf("rotate: %d %s", rec.Code, rec.Body)
	}
	if c := get("/rooms/main/stream.mp3?k="+body.Key, ""); c != http.StatusOK {
		t.Errorf("key: %d", c)
	}
	if c := get("/rooms/other/stream.mp3?k="+body.Key, ""); c != http.StatusUnauthorized {
		t.Errorf("key for another room: %d", c)
	}
	if rec := f.do(http.MethodPost, "/api/rooms/main/stream-key", lisTok, `{}`); rec.Code != http.StatusForbidden {
		t.Errorf("listener rotated: %d", rec.Code)
	}
	f.do(http.MethodPost, "/api/rooms/main/stream-key", ownerTok, `{}`)
	if c := get("/rooms/main/stream.mp3?k="+body.Key, ""); c != http.StatusUnauthorized {
		t.Errorf("old key after rotation: %d", c)
	}
}

func TestSinkKeyOpensOnlyItsRoomUntilRotation(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	key := f.svc.SinkKey(f.room)
	hash, ok := hashToken(key)
	if !ok || f.svc.SinkKey(f.room) != key {
		t.Fatalf("sink key %q is malformed or not stable", key)
	}
	if !f.svc.streamKeyValid(f.room, hash) || f.svc.streamKeyValid(f.room+1, hash) {
		t.Fatal("sink key does not open exactly its own room")
	}
	if f.svc.streamKeyValid(f.room, nil) {
		t.Fatal("an empty key opens the room")
	}
	if _, err := f.svc.RotateStreamKey(t.Context(), owner, f.room); err != nil {
		t.Fatal(err)
	}
	if f.svc.streamKeyValid(f.room, hash) || f.svc.SinkKey(f.room) == key {
		t.Fatal("sink key survived rotation")
	}
}

func TestStreamEndsOnRotateAndRevoke(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	lis, lisTok := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	key, err := f.svc.RotateStreamKey(t.Context(), owner, f.room)
	if err != nil {
		t.Fatal(err)
	}
	gate := f.svc.StreamGate(func(ctx context.Context, slug string) (int64, error) { return f.svc.RoomID(ctx, slug) })
	started := make(chan struct{}, 2)
	h := gate(http.HandlerFunc(func(_ http.ResponseWriter, r *http.Request) {
		started <- struct{}{}
		<-r.Context().Done()
	}))
	serve := func(req *http.Request) chan struct{} {
		req.SetPathValue("id", "main")
		done := make(chan struct{})
		go func() { h.ServeHTTP(httptest.NewRecorder(), req); close(done) }()
		<-started
		return done
	}
	byKey := serve(httptest.NewRequest(http.MethodGet, "/rooms/main/stream.mp3?k="+key, nil))
	cookieReq := httptest.NewRequest(http.MethodGet, "/rooms/main/stream.mp3", nil)
	cookieReq.AddCookie(&http.Cookie{Name: sessionCookie, Value: lisTok})
	byCookie := serve(cookieReq)

	if _, err := f.svc.RotateStreamKey(t.Context(), owner, f.room); err != nil {
		t.Fatal(err)
	}
	waitClosed(t, byKey, "key listener after rotation")
	if err := f.svc.RevokeDevice(t.Context(), lis, "", lis.DeviceID); err != nil {
		t.Fatal(err)
	}
	waitClosed(t, byCookie, "cookie listener after revoke")
}

func TestMembershipRevocationEndsOnlyThatRoomsStreams(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	lis, lisTok := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	if _, err := f.svc.Redeem(t.Context(), Redemption{Token: f.invite(owner, f.other, rules.RoleListener), Existing: &lis}); err != nil {
		t.Fatal(err)
	}
	gate := f.svc.StreamGate(func(ctx context.Context, slug string) (int64, error) { return f.svc.RoomID(ctx, slug) })
	started := make(chan struct{}, 2)
	h := gate(http.HandlerFunc(func(_ http.ResponseWriter, r *http.Request) {
		started <- struct{}{}
		<-r.Context().Done()
	}))
	serve := func(slug string) chan struct{} {
		req := httptest.NewRequest(http.MethodGet, "/rooms/"+slug+"/stream.mp3", nil)
		req.AddCookie(&http.Cookie{Name: sessionCookie, Value: lisTok})
		req.SetPathValue("id", slug)
		done := make(chan struct{})
		go func() { h.ServeHTTP(httptest.NewRecorder(), req); close(done) }()
		<-started
		return done
	}
	inMain, inOther := serve("main"), serve("other")
	var got []Revocation
	defer f.svc.OnRevoke(func(r Revocation) { got = append(got, r) })()
	if err := f.svc.RemoveMember(t.Context(), owner, f.room, lis.UserID); err != nil {
		t.Fatal(err)
	}
	waitClosed(t, inMain, "stream in the room the member left")
	select {
	case <-inOther:
		t.Fatal("stream in another room ended")
	case <-time.After(50 * time.Millisecond):
	}
	if len(got) != 1 || got[0].RoomID != f.room || got[0].Room != "main" {
		t.Fatalf("revocations = %+v", got)
	}
	if err := f.svc.RevokeDevice(t.Context(), lis, "", lis.DeviceID); err != nil {
		t.Fatal(err)
	}
	waitClosed(t, inOther, "stream after device revoke")
}

func TestRevocationEnds(t *testing.T) {
	device := Revocation{DeviceID: "d1", UserID: "u1"}
	room := Revocation{UserID: "u1", RoomID: 7, Room: "main"}
	for _, c := range []struct {
		r         Revocation
		dev, user string
		id        int64
		slug      string
		want      bool
	}{
		{device, "d1", "u1", 9, "x", true},
		{device, "d2", "u1", 9, "x", false},
		{room, "d2", "u1", 7, "", true},
		{room, "d2", "u1", 0, "main", true},
		{room, "d2", "u1", 8, "other", false},
		{room, "d2", "u2", 7, "main", false},
		{Revocation{UserID: "u1", RoomID: 7}, "d2", "u1", 0, "", false},
		{Revocation{UserID: "u1", Room: "main"}, "d2", "u1", 0, "", false},
	} {
		if got := c.r.Ends(c.dev, c.user, c.id, c.slug); got != c.want {
			t.Errorf("%+v.Ends(%s,%s,%d,%s) = %v", c.r, c.dev, c.user, c.id, c.slug, got)
		}
	}
}

func TestDemotionCannotLiftDeniesAboveTheActor(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	mod, _ := f.join(f.invite(owner, f.room, rules.RoleModerator), "Mo")
	dj, _ := f.join(f.invite(owner, f.room, rules.RoleDJ), "Dee")
	no := false
	deny := MemberChange{Overrides: map[rules.Permission]*bool{rules.RequestTrack: &no}}
	for _, u := range []string{mod.UserID, dj.UserID} {
		if err := f.svc.SetMember(t.Context(), owner, f.room, u, deny); err != nil {
			t.Fatal(err)
		}
	}
	listener := rules.RoleListener
	if err := f.svc.SetMember(t.Context(), mod, f.room, dj.UserID, MemberChange{Role: &listener}); !errors.Is(err, ErrForbidden) {
		t.Fatalf("demotion lifted a deny the moderator cannot grant: %v", err)
	}
	deny.Role = &listener
	if err := f.svc.SetMember(t.Context(), mod, f.room, dj.UserID, deny); err != nil {
		t.Fatalf("demotion keeping the deny: %v", err)
	}
	if f.svc.Access().ForRoom(f.room).Allows(dj.UserID, rules.RequestTrack) {
		t.Error("deny lost")
	}
	skipDenied := MemberChange{Overrides: map[rules.Permission]*bool{rules.Skip: &no}}
	if err := f.svc.SetMember(t.Context(), owner, f.room, mod.UserID, skipDenied); err != nil {
		t.Fatal(err)
	}
	djRole := rules.RoleDJ
	if err := f.svc.SetMember(t.Context(), mod, f.room, dj.UserID, MemberChange{Role: &djRole}); err != nil {
		t.Fatalf("promotion within the role cap: %v", err)
	}
}

func TestJoinRejectsAChangedIdentity(t *testing.T) {
	f := newFixture(t)
	owner, ownerTok := f.owner()
	tok := f.invite(owner, f.other, rules.RoleListener)
	if rec := f.do(http.MethodPost, "/api/join", ownerTok, `{"token":"`+tok+`","name":"Ann"}`); rec.Code != http.StatusConflict {
		t.Fatalf("join as signed-out while signed in: %d %s", rec.Code, rec.Body)
	}
	if rec := f.do(http.MethodPost, "/api/join", "", `{"token":"`+tok+`","as":"`+owner.UserID+`"}`); rec.Code != http.StatusConflict {
		t.Fatalf("join as owner while signed out: %d %s", rec.Code, rec.Body)
	}
	if rec := f.do(http.MethodPost, "/api/join", ownerTok, `{"token":"`+tok+`","as":"`+owner.UserID+`"}`); rec.Code != http.StatusOK {
		t.Fatalf("join as owner: %d %s", rec.Code, rec.Body)
	}
}

func TestBootstrapOverDevSessionMakesADurableOwner(t *testing.T) {
	f := newFixture(t, func(c *Config) { c.DevAuth = true })
	dev, _, err := f.svc.DevSignIn(t.Context(), "Zoë")
	if err != nil {
		t.Fatal(err)
	}
	tok, _, err := f.svc.Bootstrap(t.Context(), f.room, false)
	if err != nil {
		t.Fatal(err)
	}
	j, err := f.svc.Redeem(t.Context(), Redemption{Token: tok, Name: "", Existing: &dev})
	if err != nil {
		t.Fatal(err)
	}
	if strings.HasPrefix(j.Principal.UserID, devPrefix) || j.Token == "" || !j.Principal.ServerOwner || j.Principal.Name != "Zoë" {
		t.Fatalf("joined = %+v", j)
	}
	prod, err := New(t.Context(), Config{Store: f.st, Now: f.clk.Now})
	if err != nil {
		t.Fatal(err)
	}
	req := httptest.NewRequest(http.MethodGet, "/ws", nil)
	req.AddCookie(&http.Cookie{Name: sessionCookie, Value: j.Token})
	if p, err := prod.Authenticate(nil, req); err != nil || !p.ServerOwner {
		t.Fatalf("owner without dev auth: %+v %v", p, err)
	}
}

func waitClosed(t *testing.T, ch chan struct{}, what string) {
	t.Helper()
	select {
	case <-ch:
	case <-time.After(5 * time.Second):
		t.Fatalf("%s did not end", what)
	}
}

func TestClientIP(t *testing.T) {
	proxies, err := ParseProxies("127.0.0.1, 10.0.0.0/8")
	if err != nil {
		t.Fatal(err)
	}
	for _, tc := range []struct{ remote, xff, want string }{
		{"192.0.2.1:5000", "203.0.113.9", "192.0.2.1"},
		{"127.0.0.1:5000", "203.0.113.9", "203.0.113.9"},
		{"127.0.0.1:5000", "198.51.100.7, 203.0.113.9, 10.1.1.1", "203.0.113.9"},
		{"127.0.0.1:5000", "", "127.0.0.1"},
		{"127.0.0.1:5000", "junk", "127.0.0.1"},
	} {
		req := httptest.NewRequest(http.MethodGet, "/", nil)
		req.RemoteAddr = tc.remote
		if tc.xff != "" {
			req.Header.Set("X-Forwarded-For", tc.xff)
		}
		if got := ClientIP(req, proxies); got != tc.want {
			t.Errorf("ClientIP(%s, %q) = %s, want %s", tc.remote, tc.xff, got, tc.want)
		}
	}
	if _, err := ParseProxies("nope"); err == nil {
		t.Error("ParseProxies accepted junk")
	}
}

func TestLimiterBounded(t *testing.T) {
	l := newLimiter(60, 1)
	now := time.Unix(0, 0)
	for i := range maxBuckets + 50 {
		l.allow(string(rune(i)), now)
	}
	if len(l.buckets) > maxBuckets {
		t.Fatalf("%d buckets", len(l.buckets))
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
		if _, ok := validName(in); ok != want {
			t.Errorf("validName(%q) = %v, want %v", in, ok, want)
		}
	}
}

func TestDeny(t *testing.T) {
	if _, err := (Deny{}).Authenticate(nil, httptest.NewRequest(http.MethodGet, "/ws", nil)); !errors.Is(err, ErrUnauthenticated) {
		t.Errorf("Deny: %v", err)
	}
}

func TestRolesAndMemberChanges(t *testing.T) {
	f := newFixture(t)
	var changes []string
	defer f.svc.OnMemberChange(func(roomID int64, userID string) {
		changes = append(changes, fmt.Sprintf("%d:%s", roomID, userID))
	})()
	owner, _ := f.owner()
	lis, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	perms := f.svc.Access().ForRoom(f.room)
	if r, ok := perms.Role(owner.UserID); !ok || r != rules.RoleOwner {
		t.Errorf("server owner role %v %v", r, ok)
	}
	if r, ok := perms.Role(lis.UserID); !ok || r != rules.RoleListener {
		t.Errorf("listener role %v %v", r, ok)
	}
	if _, ok := perms.Role("nobody"); ok {
		t.Error("a stranger has a role")
	}
	dj := rules.RoleDJ
	if err := f.svc.SetMember(t.Context(), owner, f.room, lis.UserID, MemberChange{Role: &dj}); err != nil {
		t.Fatal(err)
	}
	if r, _ := perms.Role(lis.UserID); r != rules.RoleDJ {
		t.Errorf("promoted role %v", r)
	}
	if err := f.svc.RemoveMember(t.Context(), owner, f.room, lis.UserID); err != nil {
		t.Fatal(err)
	}
	if _, ok := perms.Role(lis.UserID); ok {
		t.Error("a removed member keeps a role")
	}
	if len(changes) == 0 || changes[0] != "0:"+owner.UserID {
		t.Errorf("becoming server owner should reach every room: %v", changes)
	}
	want := fmt.Sprintf("%[1]d:%[2]s", f.room, lis.UserID)
	if len(changes) < 3 || !slices.Equal(changes[len(changes)-3:], []string{want, want, want}) {
		t.Errorf("member changes %v", changes)
	}
}
