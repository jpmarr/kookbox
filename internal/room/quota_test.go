package room

import (
	"context"
	"errors"
	"slices"
	"testing"
	"testing/synctest"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/rules"
)

const quotaCode = kookboxv1.ErrorCode_ERROR_CODE_QUOTA

func listenerPerms() perms {
	return perms{rules.RequestTrack: true, rules.RequestAlbum: true, rules.Skip: true, rules.Vote: true}
}

var quotaPerms = userPerms{
	"own": {rules.RequestTrack: true, rules.RequestAlbum: true, rules.Skip: true, rules.Vote: true, rules.ManageRoom: true},
	"amy": listenerPerms(),
	"bob": listenerPerms(),
	"cat": {rules.RequestTrack: true, rules.RequestAlbum: true, rules.Vote: true},
}

func mustPolicy(t *testing.T, s string) *rules.Policy {
	t.Helper()
	p, err := rules.ParseLegacy(s)
	if err != nil {
		t.Fatal(err)
	}
	return &p
}

// quotaRoom starts a room in UTC; synctest time starts on Saturday 2000-01-01.
func quotaRoom(t *testing.T, setup func(*memStore)) *pollFixture {
	t.Helper()
	return quotaRoomN(t, setup, 3)
}

func quotaRoomN(t *testing.T, setup func(*memStore), upcoming int) *pollFixture {
	t.Helper()
	return quotaRoomCfg(t, setup, Config{Upcoming: upcoming})
}

func quotaRoomCfg(t *testing.T, setup func(*memStore), cfg Config) *pollFixture {
	t.Helper()
	store := newMemStore(8, time.Hour)
	store.policies.TimeZone = "UTC"
	store.members = map[string]bool{"own": true, "amy": true, "bob": true}
	if setup != nil {
		setup(store)
	}
	f := &pollFixture{store: store, p: &scriptedPlayer{}, sub: &subscriber{}}
	cfg.Store, cfg.Players, cfg.Permissions = store, f.p.factory(), quotaPerms
	f.r, f.cancel = startRoom(t, cfg)
	join(t, f.r, f.sub, "", 0)
	f.head = startCued(t, f.r, f.p)
	return f
}

func listenerPolicy(t *testing.T, perm rules.Permission, s string) func(*memStore) {
	return func(m *memStore) { m.setPolicy(PolicyScope{Role: rules.RoleListener}, perm, mustPolicy(t, s)) }
}

func (f *pollFixture) chargeCount(user string, perm rules.Permission) int {
	f.store.mu.Lock()
	defer f.store.mu.Unlock()
	n := 0
	for _, c := range f.store.charges {
		if c.UserID == user && c.Permission == perm {
			n++
		}
	}
	return n
}

// free returns n tracks that aren't playing.
func (f *pollFixture) free(t *testing.T, n int) []int64 {
	t.Helper()
	playing := f.trackOf(t, f.head)
	var out []int64
	for id := int64(1); len(out) < n; id++ {
		if id != playing {
			out = append(out, id)
		}
	}
	return out
}

func retryAt(e *kookboxv1.Error) time.Time {
	if e.RetryAtUnixMs == nil {
		return time.Time{}
	}
	return time.UnixMilli(e.GetRetryAtUnixMs())
}

func TestQuotaLimitsRequests(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, listenerPolicy(t, rules.RequestTrack, ";;allow,2,60"))
		start := time.Now()
		ids := f.free(t, 4)
		for _, id := range ids[:2] {
			if e := f.requestAs("amy", id); e != nil {
				t.Fatalf("request %d: %v", id, e)
			}
		}
		e := f.requestAs("amy", ids[2])
		if code(e) != quotaCode || !retryAt(e).Equal(start.Add(time.Hour)) {
			t.Fatalf("third request: %v (retry %v)", e, retryAt(e))
		}
		if e := f.requestAs("bob", ids[2]); e != nil {
			t.Fatalf("bob has his own quota: %v", e)
		}
		if n := f.chargeCount("amy", rules.RequestTrack); n != 2 {
			t.Fatalf("amy charged %d times", n)
		}
		if e := f.requestAs("own", ids[3]); e != nil {
			t.Fatalf("the owner falls back to the room default: %v", e)
		}
		if n := f.chargeCount("own", rules.RequestTrack); n != 0 {
			t.Fatalf("an unlimited request was charged %d times", n)
		}
		time.Sleep(time.Hour)
		synctest.Wait()
		f.r.do(func() {
			if w := f.r.window("amy", rules.RequestTrack, time.Now()); !w.Allowed || w.Remaining != 2 {
				t.Errorf("after an hour: %+v", w)
			}
		})
	})
}

func TestQuotaRefusedRequestsAreFree(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, listenerPolicy(t, rules.RequestTrack, ";;allow,2,60"))
		if e := f.requestAs("amy", f.trackOf(t, f.head)); code(e) != conflict {
			t.Fatalf("requesting the playing track: %v", e)
		}
		ids := f.free(t, 2)
		if e := f.requestAs("amy", ids[0]); e != nil {
			t.Fatal(e)
		}
		if e := f.requestAs("amy", ids[0]); code(e) != conflict {
			t.Fatalf("requesting it again: %v", e)
		}
		f.store.remove(ids[1])
		if e := f.requestAs("amy", ids[1]); code(e) != invalid {
			t.Fatalf("requesting a gone track: %v", e)
		}
		if n := f.chargeCount("amy", rules.RequestTrack); n != 1 {
			t.Fatalf("charged %d times", n)
		}
	})
}

func TestQuotaAlbumChargesOnce(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, listenerPolicy(t, rules.RequestAlbum, ";;allow,1,60"))
		f.store.setAlbum(9, 5, 6, 7)
		_, e := f.r.Request(context.Background(), auth.Principal{UserID: "amy"}, albumReq(9))
		if e != nil {
			t.Fatal(e)
		}
		if n := f.chargeCount("amy", rules.RequestAlbum); n != 1 {
			t.Fatalf("charged %d times", n)
		}
		f.store.setAlbum(10, 8)
		if _, e := f.r.Request(context.Background(), auth.Principal{UserID: "amy"}, albumReq(10)); code(e) != quotaCode {
			t.Fatalf("second album: %v", e)
		}
	})
}

func TestQuotaClosedHours(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, listenerPolicy(t, rules.RequestTrack, "Mon-Fri;;allow|;;deny"))
		e := f.requestAs("amy", 6)
		monday := time.Date(2000, 1, 3, 0, 0, 0, 0, time.UTC)
		if code(e) != quotaCode || !retryAt(e).Equal(monday) || e.GetDetail() != "requests are closed right now" {
			t.Fatalf("weekend request: %v (retry %v)", e, retryAt(e))
		}
		f.r.do(func() {
			if w := f.r.window("amy", rules.RequestTrack, time.Now()); !w.NextChangeAt.Equal(monday) {
				t.Errorf("next change %v", w.NextChangeAt)
			}
		})
	})
}

func TestQuotaPollStartIsChargedJoiningIsFree(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, listenerPolicy(t, rules.Vote, ";;allow,1,60"))
		first, second := f.upcoming(t, 0), f.upcoming(t, 1)
		f.mustVote(t, "amy", first, skip)
		f.mustVote(t, "bob", first, keep)
		if n := f.chargeCount("amy", rules.Vote); n != 1 {
			t.Fatalf("amy charged %d times", n)
		}
		if n := f.chargeCount("bob", rules.Vote); n != 0 {
			t.Fatalf("joining a poll charged %d times", n)
		}
		if _, e := f.vote("amy", second, skip); code(e) != quotaCode {
			t.Fatalf("second poll: %v", e)
		}
	})
}

func TestQuotaChargeFailureStopsTheAction(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, func(m *memStore) {
			listenerPolicy(t, rules.Vote, ";;allow,1,60")(m)
			listenerPolicy(t, rules.Skip, ";;allow,1,60")(m)
		})
		f.store.mu.Lock()
		f.store.chargeErr = errors.New("disk full")
		f.store.mu.Unlock()
		if _, e := f.vote("amy", f.upcoming(t, 0), skip); code(e) != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
			t.Fatalf("vote: %v", e)
		}
		if e := f.skip("amy", f.head); code(e) != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
			t.Fatalf("skip: %v", e)
		}
		f.r.do(func() {
			if len(f.r.polls) != 0 || f.r.skipping {
				t.Errorf("polls %d, skipping %v", len(f.r.polls), f.r.skipping)
			}
		})
	})
}

func TestQuotaSkips(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, listenerPolicy(t, rules.Skip, ";;allow,2,60"))
		if e := f.skip("amy", f.head); e != nil {
			t.Fatal(e)
		}
		if e := f.skip("amy", f.head); e != nil {
			t.Fatalf("skipping again: %v", e)
		}
		if n := f.chargeCount("amy", rules.Skip); n != 1 {
			t.Fatalf("a repeated skip was charged: %d", n)
		}
		if e := f.skip("amy", f.upcoming(t, 1)); e != nil {
			t.Fatal(e)
		}
		if n := f.chargeCount("amy", rules.Skip); n != 2 {
			t.Fatalf("an upcoming skip: %d charges", n)
		}
		if e := f.skip("amy", f.upcoming(t, 1)); code(e) != quotaCode {
			t.Fatalf("third skip: %v", e)
		}
		if e := f.skip("amy", "e999"); code(e) != conflict {
			t.Fatalf("a gone entry is a conflict first: %v", e)
		}
	})
}

func TestQuotaVotedOffIsNotCharged(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, listenerPolicy(t, rules.Skip, ";;allow,1,60"))
		f.mustVote(t, "amy", f.upcoming(t, 0), skip)
		f.settle(t, DefaultPollDuration)
		if n := f.chargeCount("amy", rules.Skip); n != 0 {
			t.Fatalf("a voted-off entry charged a skip: %d", n)
		}
	})
}

func TestPolicyResolution(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, func(m *memStore) {
			m.setPolicy(PolicyScope{}, rules.RequestTrack, mustPolicy(t, ";;allow,5,60"))
			m.setPolicy(PolicyScope{Role: rules.RoleListener}, rules.RequestTrack, mustPolicy(t, ";;allow,3,60"))
			m.setPolicy(PolicyScope{UserID: "amy"}, rules.RequestTrack, mustPolicy(t, ";;allow,1,60"))
		})
		limits := func() (amy, bob, own int) {
			f.r.do(func() {
				now := time.Now()
				amy = f.r.window("amy", rules.RequestTrack, now).Limit
				bob = f.r.window("bob", rules.RequestTrack, now).Limit
				own = f.r.window("own", rules.RequestTrack, now).Limit
			})
			return
		}
		if a, b, o := limits(); a != 1 || b != 3 || o != 5 {
			t.Fatalf("limits %d %d %d", a, b, o)
		}
		f.store.mu.Lock()
		f.store.setPolicy(PolicyScope{UserID: "amy"}, rules.RequestTrack, nil)
		f.store.mu.Unlock()
		f.r.MemberChanged("amy")
		if a, _, _ := limits(); a != 3 {
			t.Fatalf("after the member policy went, amy's limit is %d", a)
		}
		if _, e := f.r.SetPolicy(context.Background(), auth.Principal{UserID: "own"}, &kookboxv1.SetPolicy{
			Permission: "request_track", Scope: &kookboxv1.SetPolicy_RoomDefault{RoomDefault: true}, Change: &kookboxv1.SetPolicy_Clear{Clear: true},
		}); e != nil {
			t.Fatal(e)
		}
		if e := f.requestAs("own", 6); code(e) != quotaCode {
			t.Fatalf("with no policy left the owner is denied: %v", e)
		}
	})
}

func windowFor(pw *kookboxv1.PolicyWindow, perm string) *kookboxv1.PermissionWindow {
	for _, w := range pw.GetWindows() {
		if w.GetPermission() == perm {
			return w
		}
	}
	return nil
}

func (s *subscriber) policyWindows() []*kookboxv1.PolicyWindow {
	s.mu.Lock()
	defer s.mu.Unlock()
	return append([]*kookboxv1.PolicyWindow(nil), s.windows...)
}

func TestPolicyWindowDelivery(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, listenerPolicy(t, rules.RequestTrack, ";;allow,2,60"))
		amy := &namedSub{user: "amy", subscriber: subscriber{policy: true}}
		other := &namedSub{user: "amy"}
		bob := &namedSub{user: "bob", subscriber: subscriber{policy: true}}
		for _, s := range []*namedSub{amy, other, bob} {
			f.r.Join(s, "", 0)
		}
		stateOf(t, f.r)
		if other.policyWindows() != nil {
			t.Fatal("a client that didn't ask got policy windows")
		}
		ws := amy.policyWindows()
		if len(ws) != 1 || len(ws[0].GetWindows()) != len(rules.QuotaPermissions) {
			t.Fatalf("on join: %v", ws)
		}
		if w := windowFor(ws[0], "request_track"); !w.GetAllowed() || !w.GetLimited() || w.GetRemaining() != 2 || w.GetLimit() != 2 || w.GetWindowMinutes() != 60 {
			t.Fatalf("request window %v", w)
		}
		if w := windowFor(ws[0], "skip"); !w.GetAllowed() || w.GetLimited() || w.ResetsAtUnixMs != nil || w.NextChangeAtUnixMs != nil {
			t.Fatalf("skip window %v", w)
		}

		start := time.Now()
		if e := f.requestAs("amy", f.free(t, 1)[0]); e != nil {
			t.Fatal(e)
		}
		ws = amy.policyWindows()
		if len(ws) != 2 {
			t.Fatalf("after a request: %d windows", len(ws))
		}
		if w := windowFor(ws[1], "request_track"); w.GetRemaining() != 1 || w.GetResetsAtUnixMs() != start.Add(time.Hour).UnixMilli() {
			t.Fatalf("after a request: %v", w)
		}
		if len(bob.policyWindows()) != 1 {
			t.Fatal("bob was told about amy's request")
		}

		time.Sleep(time.Hour)
		synctest.Wait()
		stateOf(t, f.r)
		ws = amy.policyWindows()
		if w := windowFor(ws[len(ws)-1], "request_track"); len(ws) != 3 || w.GetRemaining() != 2 || w.ResetsAtUnixMs != nil {
			t.Fatalf("after the reset: %d windows, last %v", len(ws), w)
		}

		f.r.do(f.r.resync)
		if n := len(amy.policyWindows()); n != 4 {
			t.Fatalf("a resync sent %d windows in all", n)
		}
	})
}

func TestPolicyWindowResetSurvivesAnotherCharge(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, listenerPolicy(t, rules.RequestTrack, ";;allow,2,60"))
		amy := &namedSub{user: "amy", subscriber: subscriber{policy: true}}
		f.r.Join(amy, "", 0)
		time.Sleep(30 * time.Minute)
		if e := f.requestAs("amy", f.free(t, 1)[0]); e != nil {
			t.Fatal(e)
		}
		time.Sleep(40 * time.Minute)
		synctest.Wait()
		f.r.do(func() {
			time.Sleep(20 * time.Minute)
			f.r.charged([]Charge{{UserID: "bob", Permission: rules.RequestTrack, At: time.Now()}})
		})
		synctest.Wait()
		stateOf(t, f.r)
		ws := amy.policyWindows()
		if w := windowFor(ws[len(ws)-1], "request_track"); w.GetRemaining() != 2 {
			t.Fatalf("amy's reset was lost: %v", w)
		}
	})
}

func TestPolicyWindowCoversMissingPermissions(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		cat := &namedSub{user: "cat", subscriber: subscriber{policy: true}}
		f.r.Join(cat, "", 0)
		stateOf(t, f.r)
		ws := cat.policyWindows()
		if len(ws) != 1 || len(ws[0].GetWindows()) != len(rules.QuotaPermissions) {
			t.Fatalf("on join: %v", ws)
		}
		if w := windowFor(ws[0], "skip"); w == nil || w.GetAllowed() || w.GetLimited() {
			t.Fatalf("skip window %v", w)
		}
	})
}

func TestSetPolicyCommand(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		amy := &namedSub{user: "amy", subscriber: subscriber{policy: true}}
		f.r.Join(amy, "", 0)
		stateOf(t, f.r)
		set := func(user string, req *kookboxv1.SetPolicy) *kookboxv1.Error {
			_, e := f.r.SetPolicy(context.Background(), auth.Principal{UserID: user}, req)
			return e
		}
		role := &kookboxv1.SetPolicy_Role{Role: "listener"}
		legacy := func(s string) *kookboxv1.SetPolicy_Legacy { return &kookboxv1.SetPolicy_Legacy{Legacy: s} }
		cases := []struct {
			name string
			user string
			req  *kookboxv1.SetPolicy
			want kookboxv1.ErrorCode
		}{
			{"needs ManageRoom", "amy", &kookboxv1.SetPolicy{Permission: "skip", Scope: role, Change: legacy(";;deny")}, denied},
			{"quota permissions only", "own", &kookboxv1.SetPolicy{Permission: "volume", Scope: role, Change: legacy(";;deny")}, invalid},
			{"a scope", "own", &kookboxv1.SetPolicy{Permission: "skip", Change: legacy(";;deny")}, invalid},
			{"a known role", "own", &kookboxv1.SetPolicy{Permission: "skip", Scope: &kookboxv1.SetPolicy_Role{Role: "king"}, Change: legacy(";;deny")}, invalid},
			{"a member", "own", &kookboxv1.SetPolicy{Permission: "skip", Scope: &kookboxv1.SetPolicy_UserId{UserId: "eve"}, Change: legacy(";;deny")}, invalid},
			{"a change", "own", &kookboxv1.SetPolicy{Permission: "skip", Scope: role}, invalid},
			{"a parsable policy", "own", &kookboxv1.SetPolicy{Permission: "skip", Scope: role, Change: legacy("Funday;;deny")}, invalid},
			{"a non-empty spec", "own", &kookboxv1.SetPolicy{Permission: "skip", Scope: role, Change: &kookboxv1.SetPolicy_Spec{Spec: &kookboxv1.PolicySpec{}}}, invalid},
		}
		for _, c := range cases {
			if e := set(c.user, c.req); code(e) != c.want {
				t.Errorf("%s: %v", c.name, e)
			}
		}

		before := len(amy.policyWindows())
		from, to, count, window := uint32(0), uint32(24*60), uint32(1), uint32(30)
		spec := &kookboxv1.PolicySpec{Rules: []*kookboxv1.PolicyRule{{FromMinute: &from, ToMinute: &to, QuotaCount: &count, QuotaWindowMinutes: &window}}}
		if e := set("own", &kookboxv1.SetPolicy{Permission: "skip", Scope: role, Change: &kookboxv1.SetPolicy_Spec{Spec: spec}}); e != nil {
			t.Fatal(e)
		}
		ws := amy.policyWindows()
		if len(ws) != before+1 || windowFor(ws[len(ws)-1], "skip").GetLimit() != 1 {
			t.Fatalf("after setting: %v", ws[len(ws)-1])
		}
		if e := set("own", &kookboxv1.SetPolicy{Permission: "skip", Scope: &kookboxv1.SetPolicy_UserId{UserId: "amy"}, Change: legacy(";;deny")}); e != nil {
			t.Fatal(e)
		}
		if e := f.skip("amy", f.head); code(e) != quotaCode {
			t.Fatalf("member deny: %v", e)
		}
		if e := set("own", &kookboxv1.SetPolicy{Permission: "skip", Scope: &kookboxv1.SetPolicy_UserId{UserId: "amy"}, Change: &kookboxv1.SetPolicy_Clear{Clear: true}}); e != nil {
			t.Fatal(e)
		}
		if e := f.skip("amy", f.head); e != nil {
			t.Fatalf("after clearing: %v", e)
		}

		zone := func(user, z string) *kookboxv1.Error {
			_, e := f.r.SetRoomTimeZone(context.Background(), auth.Principal{UserID: user}, &kookboxv1.SetRoomTimeZone{TimeZone: z})
			return e
		}
		for _, z := range []string{"Mars/Olympus", "Local"} {
			if e := zone("own", z); code(e) != invalid {
				t.Errorf("zone %q: %v", z, e)
			}
		}
		if e := zone("amy", "Europe/London"); code(e) != denied {
			t.Errorf("amy set the zone: %v", e)
		}
		if e := zone("own", "Europe/London"); e != nil {
			t.Fatal(e)
		}
		f.store.mu.Lock()
		got := f.store.policies.TimeZone
		f.store.mu.Unlock()
		f.r.do(func() {
			if got != "Europe/London" || f.r.q.loc.String() != "Europe/London" {
				t.Errorf("zone stored %q, in use %v", got, f.r.q.loc)
			}
		})
	})
}

func TestQuotaUsesSurviveRestart(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, func(m *memStore) {
			listenerPolicy(t, rules.RequestTrack, ";;allow,2,60")(m)
			now := time.Now()
			m.charges = []Charge{
				{UserID: "amy", Permission: rules.RequestTrack, At: now.Add(-25 * time.Hour)},
				{UserID: "amy", Permission: rules.RequestTrack, At: now.Add(-10 * time.Minute)},
			}
		})
		f.r.do(func() {
			if w := f.r.window("amy", rules.RequestTrack, time.Now()); w.Remaining != 1 {
				t.Errorf("remaining %d", w.Remaining)
			}
		})
		f.store.mu.Lock()
		defer f.store.mu.Unlock()
		if len(f.store.charges) != 1 {
			t.Errorf("old uses not pruned: %v", f.store.charges)
		}
	})
}

func TestPolicyFromProto(t *testing.T) {
	u := func(v uint32) *uint32 { return &v }
	bad := []*kookboxv1.PolicyRule{
		{Days: []kookboxv1.Weekday{kookboxv1.Weekday_WEEKDAY_UNSPECIFIED}},
		{FromMinute: u(60)},
		{FromMinute: u(1440), ToMinute: u(60)},
		{FromMinute: u(60), ToMinute: u(1441)},
		{QuotaCount: u(1)},
		{QuotaCount: u(1001), QuotaWindowMinutes: u(60)},
		{QuotaCount: u(1), QuotaWindowMinutes: u(1441)},
		{Deny: true, QuotaCount: u(1), QuotaWindowMinutes: u(60)},
	}
	for i, r := range bad {
		if _, err := policyFromProto(&kookboxv1.PolicySpec{Rules: []*kookboxv1.PolicyRule{r}}); err == nil {
			t.Errorf("bad rule %d accepted", i)
		}
	}
	p, err := policyFromProto(&kookboxv1.PolicySpec{Rules: []*kookboxv1.PolicyRule{
		{Days: []kookboxv1.Weekday{kookboxv1.Weekday_WEEKDAY_MONDAY, kookboxv1.Weekday_WEEKDAY_SUNDAY}, FromMinute: u(480), ToMinute: u(1050), QuotaCount: u(2), QuotaWindowMinutes: u(60)},
		{Deny: true},
	}})
	if err != nil {
		t.Fatal(err)
	}
	if got := p.Legacy(); got != "Sun,Mon;08:00-17:29;allow,2,60|;;disallow" {
		t.Errorf("policy %s", got)
	}
}

func TestGetPolicies(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, func(m *memStore) {
			m.setPolicy(PolicyScope{Role: rules.RoleListener}, rules.RequestTrack, mustPolicy(t, "Mon-Fri;08:00-17:29;allow,2,60|;;allow"))
			m.setPolicy(PolicyScope{UserID: "bob"}, rules.Vote, mustPolicy(t, ";;deny"))
		})
		get := func(user, preview string) (*kookboxv1.GetPoliciesResult, *kookboxv1.Error) {
			return f.r.GetPolicies(context.Background(), auth.Principal{UserID: user}, &kookboxv1.GetPolicies{PreviewUserId: preview})
		}
		if _, e := get("amy", ""); code(e) != denied {
			t.Fatalf("amy read the policies: %v", e)
		}
		out, e := get("own", "")
		if e != nil {
			t.Fatal(e)
		}
		if out.GetPreview() != nil || out.GetTimeZone() != "UTC" || out.GetNowLocal() == "" {
			t.Errorf("result %v", out)
		}
		var scopes []string
		for _, sp := range out.GetPolicies() {
			p, err := policyFromProto(sp.GetSpec())
			if err != nil {
				t.Fatal(err)
			}
			var scope string
			switch s := sp.GetScope().(type) {
			case *kookboxv1.ScopedPolicy_RoomDefault:
				scope = "room"
			case *kookboxv1.ScopedPolicy_Role:
				scope = s.Role
			case *kookboxv1.ScopedPolicy_UserId:
				scope = "user:" + s.UserId
			}
			scopes = append(scopes, scope+"/"+sp.GetPermission()+"="+p.Legacy())
		}
		want := []string{
			"room/request_track=;;allow", "room/request_album=;;allow", "room/vote=;;allow", "room/skip=;;allow",
			"listener/request_track=Mon-Fri;08:00-17:29;allow,2,60|;;allow",
			"user:bob/vote=;;disallow",
		}
		if !slices.Equal(scopes, want) {
			t.Errorf("policies\n got %v\nwant %v", scopes, want)
		}

		for _, c := range []struct {
			user    string
			role    string
			sources []string
		}{
			{"amy", "listener", []string{"role", "room", "room", "room"}},
			{"bob", "listener", []string{"role", "room", "user", "room"}},
			{"cat", "listener", []string{"role", "room", "room", ""}},
			{"own", "owner", []string{"room", "room", "room", "room"}},
		} {
			out, e := get("own", c.user)
			if e != nil {
				t.Fatal(e)
			}
			pv := out.GetPreview()
			if pv.GetRole() != c.role || !slices.Equal(pv.GetSources(), c.sources) || len(pv.GetWindow().GetWindows()) != len(rules.QuotaPermissions) {
				t.Errorf("%s preview %v", c.user, pv)
			}
		}
	})
}

func TestPolicyToProtoRoundTrip(t *testing.T) {
	for _, s := range []string{";;allow", "Mon-Fri;08:00-17:29;allow,2,60|Sat,Sun;22:00-01:59;disallow|Wed;;allow,1,1440", "Sun;00:00-23:59;allow"} {
		p := *mustPolicy(t, s)
		back, err := policyFromProto(policyToProto(p))
		if err != nil {
			t.Fatal(err)
		}
		if back.Legacy() != p.Legacy() {
			t.Errorf("%s came back as %s", p.Legacy(), back.Legacy())
		}
	}
}
