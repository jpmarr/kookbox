package auth

import (
	"encoding/json"
	"errors"
	"net/http"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type approvalRoom struct {
	*fixture
	owner   Principal
	display Principal
}

func newApprovalRoom(t *testing.T) approvalRoom {
	t.Helper()
	f := newFixture(t)
	owner, _ := f.owner()
	d, _ := f.display(owner, f.room)
	if err := f.svc.SetJoinSettings(t.Context(), owner, f.room, JoinSettings{Mode: ModeRotating, Approval: true}); err != nil {
		t.Fatal(err)
	}
	return approvalRoom{fixture: f, owner: owner, display: d}
}

func (a approvalRoom) request(name string) (Principal, string) {
	a.t.Helper()
	j, err := a.svc.Redeem(a.t.Context(), Redemption{Token: tokenOf(a.t, a.joinCode(a.display).URL), Name: name, Avatar: "pets:teal"})
	if err != nil || !j.Pending || j.Token == "" {
		a.t.Fatalf("request: %+v %v", j, err)
	}
	return j.Principal, j.Token
}

func TestJoinApproval(t *testing.T) {
	a := newApprovalRoom(t)
	var changed []string
	defer a.svc.OnMemberChange(func(_ int64, u string) { changed = append(changed, u) })()
	p, cookie := a.request("Pat")
	acc := a.svc.Access()
	if acc.ForRoom(a.room).Allows(p.UserID, rules.Join) || acc.CanSearch(p.UserID) || len(changed) != 0 {
		t.Fatalf("pending user has access: changed %v", changed)
	}
	if _, err := a.authenticate(cookie); err != nil {
		t.Fatalf("pending device not signed in: %v", err)
	}
	me, err := a.svc.Me(t.Context(), p)
	if err != nil || !slices.Equal(me.Pending, []string{"main"}) || len(me.Rooms) != 0 || *me.Avatar != "pets:teal" {
		t.Fatalf("me %+v %v", me, err)
	}
	reqs, err := a.svc.ListJoinRequests(t.Context(), a.owner, a.room)
	if err != nil || len(reqs) != 1 || reqs[0].UserID != p.UserID || reqs[0].Name != "Pat" || *reqs[0].Avatar != "pets:teal" {
		t.Fatalf("requests %+v %v", reqs, err)
	}
	if err := a.svc.DecideJoinRequest(t.Context(), a.owner, a.room, p.UserID, a.requestID(a.room, p.UserID), true); err != nil {
		t.Fatal(err)
	}
	if !acc.ForRoom(a.room).Allows(p.UserID, rules.RequestTrack) || !acc.CanSearch(p.UserID) || !slices.Equal(changed, []string{p.UserID}) {
		t.Fatalf("approved user lacks access: changed %v", changed)
	}
	if err := a.svc.DecideJoinRequest(t.Context(), a.owner, a.room, p.UserID, a.requestID(a.room, p.UserID), false); !errors.Is(err, ErrConflict) {
		t.Fatalf("stale deny: %v", err)
	}
	if _, err := a.authenticate(cookie); err != nil {
		t.Fatalf("stale deny revoked the device: %v", err)
	}
	if me, _ := a.svc.Me(t.Context(), p); len(me.Pending) != 0 || len(me.Rooms) != 1 {
		t.Fatalf("me after approval %+v", me)
	}
	kinds := auditKinds(t, a.fixture)
	if !slices.Contains(kinds, "join_requested") || !slices.Contains(kinds, "join_approved") {
		t.Errorf("audit %v", kinds)
	}
}

func auditKinds(t *testing.T, f *fixture) []string {
	t.Helper()
	evs, err := f.st.ListAuthEvents(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	var out []string
	for _, e := range evs {
		out = append(out, e.Kind)
	}
	return out
}

func TestApprovalKeepsAHigherRole(t *testing.T) {
	a := newApprovalRoom(t)
	p, _ := a.request("Pat")
	dj := rules.RoleDJ
	allow := true
	if err := a.svc.SetMember(t.Context(), a.owner, a.room, p.UserID, MemberChange{Role: &dj, Overrides: map[rules.Permission]*bool{rules.BanTrack: &allow}}); err != nil {
		t.Fatal(err)
	}
	if err := a.svc.DecideJoinRequest(t.Context(), a.owner, a.room, p.UserID, a.requestID(a.room, p.UserID), true); err != nil {
		t.Fatal(err)
	}
	m, _ := a.svc.Access().member(a.room, p.UserID)
	if m.role != rules.RoleDJ || !m.allow.Has(rules.BanTrack) {
		t.Errorf("member %+v", m)
	}
	if row, err := a.st.GetMembership(t.Context(), db.GetMembershipParams{RoomID: a.room, UserID: p.UserID}); err != nil || row.Role != "dj" {
		t.Errorf("stored %+v %v", row, err)
	}
}

func TestSignedInMemberSkipsApproval(t *testing.T) {
	a := newApprovalRoom(t)
	lis, _ := a.join(a.invite(a.owner, a.room, rules.RoleListener), "Lee")
	j, err := a.svc.Redeem(t.Context(), Redemption{Token: tokenOf(t, a.joinCode(a.display).URL), Existing: &lis})
	if err != nil || j.Pending {
		t.Fatalf("member re-scan: %+v %v", j, err)
	}
	other, _ := a.join(a.invite(a.owner, a.other, rules.RoleListener), "Oz")
	j, err = a.svc.Redeem(t.Context(), Redemption{Token: tokenOf(t, a.joinCode(a.display).URL), Existing: &other})
	if err != nil || !j.Pending || j.Token != "" {
		t.Fatalf("signed-in non-member: %+v %v", j, err)
	}
	if _, err := a.svc.Redeem(t.Context(), Redemption{Token: tokenOf(t, a.joinCode(a.display).URL), Existing: &a.display}); !errors.Is(err, ErrForbidden) {
		t.Errorf("display redeemed a join code: %v", err)
	}
}

func TestDenyRevokesHomelessDevices(t *testing.T) {
	a := newApprovalRoom(t)
	p, cookie := a.request("Pat")
	other, otherCookie := a.join(a.invite(a.owner, a.other, rules.RoleListener), "Oz")
	if _, err := a.svc.Redeem(t.Context(), Redemption{Token: tokenOf(t, a.joinCode(a.display).URL), Existing: &other}); err != nil {
		t.Fatal(err)
	}
	var ended []string
	defer a.svc.OnRevoke(func(r Revocation) { ended = append(ended, r.DeviceID) })()
	for _, u := range []string{p.UserID, other.UserID} {
		if err := a.svc.DecideJoinRequest(t.Context(), a.owner, a.room, u, a.requestID(a.room, u), false); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := a.authenticate(cookie); !errors.Is(err, ErrUnauthenticated) {
		t.Errorf("denied device still signed in: %v", err)
	}
	if !slices.Equal(ended, []string{p.DeviceID}) {
		t.Errorf("ended %v, want %v", ended, p.DeviceID)
	}
	if _, err := a.authenticate(otherCookie); err != nil {
		t.Errorf("denied member of another room signed out: %v", err)
	}
	if err := a.svc.DecideJoinRequest(t.Context(), a.owner, a.room, p.UserID, a.requestID(a.room, p.UserID), true); !errors.Is(err, ErrConflict) {
		t.Errorf("approved after deny: %v", err)
	}
	if !slices.Contains(auditKinds(t, a.fixture), "join_denied") {
		t.Error("deny not audited")
	}
}

func TestApprovalRechecks(t *testing.T) {
	a := newApprovalRoom(t)
	p, _ := a.request("Pat")
	lis, _ := a.join(a.invite(a.owner, a.room, rules.RoleListener), "Lee")
	if err := a.svc.DecideJoinRequest(t.Context(), lis, a.room, p.UserID, a.requestID(a.room, p.UserID), true); !errors.Is(err, ErrForbidden) {
		t.Errorf("listener approved: %v", err)
	}
	if _, err := a.svc.ListJoinRequests(t.Context(), lis, a.room); !errors.Is(err, ErrForbidden) {
		t.Errorf("listener listed requests: %v", err)
	}
	if err := a.st.UpsertUserBan(t.Context(), db.UpsertUserBanParams{RoomID: a.room, UserID: nullString(p.UserID), ByUserID: a.owner.UserID, CreatedAt: 1}); err != nil {
		t.Fatal(err)
	}
	if err := a.svc.DecideJoinRequest(t.Context(), a.owner, a.room, p.UserID, a.requestID(a.room, p.UserID), true); !errors.Is(err, ErrForbidden) {
		t.Errorf("approved a banned user: %v", err)
	}
	if reqs, _ := a.svc.ListJoinRequests(t.Context(), a.owner, a.room); len(reqs) != 1 {
		t.Errorf("banned request no longer pending: %+v", reqs)
	}
	q, _ := a.request("Quinn")
	a.clk.Add(joinRequestTTL)
	if err := a.svc.DecideJoinRequest(t.Context(), a.owner, a.room, q.UserID, a.requestID(a.room, q.UserID), true); !errors.Is(err, ErrConflict) {
		t.Errorf("approved an expired request: %v", err)
	}
	if reqs, _ := a.svc.ListJoinRequests(t.Context(), a.owner, a.room); len(reqs) != 0 {
		t.Errorf("expired requests listed: %+v", reqs)
	}
	if err := a.svc.DecideJoinRequest(t.Context(), a.owner, a.room, "u_nobody", a.requestID(a.room, "u_nobody"), true); !errors.Is(err, ErrConflict) {
		t.Errorf("unknown user: %v", err)
	}
}

func TestJoinApprovalOverHTTP(t *testing.T) {
	a := newApprovalRoom(t)
	token := tokenOf(t, a.joinCode(a.display).URL)
	rec := a.do(http.MethodPost, "/api/join", "", `{"token":"`+token+`","name":"Pat","as":"","avatar":"star:blue"}`)
	var out struct {
		UserID  string `json:"userId"`
		Room    string `json:"room"`
		Pending bool   `json:"pending"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &out); err != nil || rec.Code != http.StatusOK || !out.Pending || out.Room != "main" {
		t.Fatalf("join %d %s", rec.Code, rec.Body)
	}
	cookie := cookieOf(t, rec.Result())
	rec = a.do(http.MethodGet, "/api/me", cookie, "")
	if !strings.Contains(rec.Body.String(), `"pending":["main"]`) || !strings.Contains(rec.Body.String(), `"avatar":"star:blue"`) {
		t.Fatalf("me %s", rec.Body)
	}
	if rec := a.do(http.MethodPost, "/api/join", "", `{"token":"`+token+`","name":"Pat","as":"","avatar":"star:purple"}`); rec.Code != http.StatusBadRequest {
		t.Errorf("bad avatar: %d", rec.Code)
	}
	if rec := a.do(http.MethodPost, "/api/rooms/main/join-requests/"+out.UserID, cookie, `{"approve":true}`); rec.Code != http.StatusForbidden {
		t.Errorf("pending user approved itself: %d", rec.Code)
	}
}

func cookieOf(t *testing.T, resp *http.Response) string {
	t.Helper()
	for _, c := range resp.Cookies() {
		if c.Name == insecureCookie {
			return c.Value
		}
	}
	t.Fatal("no session cookie")
	return ""
}

func TestAvatars(t *testing.T) {
	if len(AvatarIcons) != 16 || len(AvatarColours) != 8 {
		t.Fatalf("%d icons, %d colours", len(AvatarIcons), len(AvatarColours))
	}
	for _, c := range []struct {
		in string
		ok bool
	}{
		{"music_note:red", true}, {"celebration:pink", true}, {"star:purple", false}, {"star", false},
		{"", false}, {"star:blue:x", false}, {"Star:blue", false}, {":", false},
	} {
		if got := validAvatar(c.in); got != c.ok {
			t.Errorf("validAvatar(%q) = %v", c.in, got)
		}
	}
	f := newFixture(t)
	rec := f.do(http.MethodGet, "/api/avatars", "", "")
	var out struct{ Icons, Colours []string }
	if err := json.Unmarshal(rec.Body.Bytes(), &out); err != nil || !slices.Equal(out.Icons, AvatarIcons) || !slices.Equal(out.Colours, AvatarColours) {
		t.Fatalf("avatars %d %s", rec.Code, rec.Body)
	}
	owner, _ := f.owner()
	j, err := f.svc.Redeem(t.Context(), Redemption{Token: f.invite(owner, f.room, rules.RoleListener), Name: "Ava", Avatar: "rocket_launch:indigo"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.Redeem(t.Context(), Redemption{Token: f.invite(owner, f.room, rules.RoleListener), Name: "Bad", Avatar: "rocket:indigo"}); !errors.Is(err, ErrInvalid) {
		t.Errorf("bad avatar: %v", err)
	}
	ms, err := f.svc.ListMembers(t.Context(), owner, f.room)
	if err != nil {
		t.Fatal(err)
	}
	for _, m := range ms {
		switch m.UserID {
		case j.Principal.UserID:
			if m.Avatar == nil || *m.Avatar != "rocket_launch:indigo" {
				t.Errorf("member avatar %v", m.Avatar)
			}
		case owner.UserID:
			if m.Avatar != nil {
				t.Errorf("owner avatar %v", *m.Avatar)
			}
		}
	}
}

func TestCleanup(t *testing.T) {
	a := newApprovalRoom(t)
	a.request("Pat")
	if _, err := a.svc.StartPairing(t.Context()); err != nil {
		t.Fatal(err)
	}
	if _, err := a.svc.CreateHandoff(t.Context(), a.owner); err != nil {
		t.Fatal(err)
	}
	count := func(sql string) int {
		var n int
		if err := a.st.DB.QueryRowContext(t.Context(), sql).Scan(&n); err != nil {
			t.Fatal(err)
		}
		return n
	}
	a.clk.Add(time.Hour)
	if err := a.svc.cleanup(t.Context()); err != nil {
		t.Fatal(err)
	}
	if count(`SELECT count(*) FROM handoffs`) != 0 || count(`SELECT count(*) FROM display_pairings`) != 0 {
		t.Error("expired handoffs or pairings kept")
	}
	if count(`SELECT count(*) FROM invites WHERE display = 1`) == 0 || count(`SELECT count(*) FROM join_requests WHERE status = 'pending'`) != 1 {
		t.Error("swept too early")
	}
	a.clk.Add(joinRequestTTL)
	if err := a.svc.cleanup(t.Context()); err != nil {
		t.Fatal(err)
	}
	if count(`SELECT count(*) FROM invites WHERE display = 1`) != 0 || count(`SELECT count(*) FROM join_requests WHERE status = 'expired'`) != 1 {
		t.Error("stale display invites or pending requests kept")
	}
	if count(`SELECT count(*) FROM invites WHERE display = 0`) == 0 {
		t.Error("ordinary invites swept")
	}
}

func (f *fixture) requestID(room int64, user string) string {
	f.t.Helper()
	var id string
	if err := f.st.DB.QueryRowContext(f.t.Context(), `SELECT id FROM join_requests WHERE room_id = ? AND user_id = ?`, room, user).Scan(&id); err != nil {
		return "r_none"
	}
	return id
}
