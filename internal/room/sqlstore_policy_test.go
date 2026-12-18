package room

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func addMember(t *testing.T, st *store.Store, roomID int64, userID string) {
	t.Helper()
	ctx := context.Background()
	if err := st.UpsertUser(ctx, db.UpsertUserParams{ID: userID, Name: userID, CreatedAt: 1}); err != nil {
		t.Fatal(err)
	}
	if err := st.UpsertMembership(ctx, db.UpsertMembershipParams{RoomID: roomID, UserID: userID, Role: "listener", CreatedAt: 1}); err != nil {
		t.Fatal(err)
	}
}

func TestSQLNewRoomsAllowEverythingByDefault(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	set, err := NewSQLStore(st).Policies(context.Background(), roomID)
	if err != nil {
		t.Fatal(err)
	}
	if len(set.Room) != len(rules.QuotaPermissions) || len(set.Roles) != 0 || len(set.Members) != 0 || set.TimeZone != "" {
		t.Fatalf("policies %+v", set)
	}
	for _, p := range rules.QuotaPermissions {
		if got := set.Room[p].Legacy(); got != rules.AllowAlways().Legacy() {
			t.Errorf("%s: %q", p, got)
		}
	}
}

func TestSQLPolicies(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	addMember(t, st, roomID, "amy")
	s := NewSQLStore(st)
	ctx := context.Background()
	quota, deny := rules.Policy{Rules: []rules.Rule{{Quota: &rules.Quota{Count: 2, Window: time.Hour}}}}.Normalize(), legacyPolicy(t, ";;deny")

	if err := s.SetPolicy(ctx, roomID, PolicyScope{Role: rules.RoleListener}, rules.Skip, &quota); err != nil {
		t.Fatal(err)
	}
	if err := s.SetPolicy(ctx, roomID, PolicyScope{UserID: "amy"}, rules.Vote, &deny); err != nil {
		t.Fatal(err)
	}
	if err := s.SetPolicy(ctx, roomID, PolicyScope{UserID: "eve"}, rules.Vote, &deny); !errors.Is(err, ErrNotMember) {
		t.Fatalf("a non-member's policy: %v", err)
	}
	if err := s.SetPolicy(ctx, roomID, PolicyScope{UserID: "eve"}, rules.Vote, nil); !errors.Is(err, ErrNotMember) {
		t.Fatalf("clearing a non-member's policy: %v", err)
	}
	if err := s.SetPolicy(ctx, roomID, PolicyScope{UserID: "amy"}, rules.Skip, nil); err != nil {
		t.Fatalf("clearing a member's absent policy: %v", err)
	}
	if err := s.SetPolicy(ctx, roomID, PolicyScope{}, rules.RequestAlbum, nil); err != nil {
		t.Fatal(err)
	}
	if err := s.SetTimeZone(ctx, roomID, "Europe/London"); err != nil {
		t.Fatal(err)
	}
	set, err := s.Policies(ctx, roomID)
	if err != nil {
		t.Fatal(err)
	}
	if set.TimeZone != "Europe/London" || set.Roles[rules.RoleListener][rules.Skip].Legacy() != ";;allow,2,60" ||
		set.Members["amy"][rules.Vote].Legacy() != ";;disallow" {
		t.Fatalf("policies %+v", set)
	}
	if _, ok := set.Room[rules.RequestAlbum]; ok {
		t.Fatal("cleared room default still there")
	}
	if mine, err := s.MemberPolicies(ctx, roomID, "amy"); err != nil || len(mine) != 1 {
		t.Fatalf("amy's policies %v %v", mine, err)
	}

	if _, err := st.DeleteMembership(ctx, db.DeleteMembershipParams{RoomID: roomID, UserID: "amy"}); err != nil {
		t.Fatal(err)
	}
	addMember(t, st, roomID, "amy")
	if mine, err := s.MemberPolicies(ctx, roomID, "amy"); err != nil || len(mine) != 0 {
		t.Fatalf("a re-added member kept old policies: %v %v", mine, err)
	}
}

func legacyPolicy(t *testing.T, s string) rules.Policy {
	t.Helper()
	return *mustPolicy(t, s)
}

func TestSQLUnreadablePolicyDenies(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ctx := context.Background()
	if err := st.UpsertRoomPolicy(ctx, db.UpsertRoomPolicyParams{RoomID: roomID, Role: "", Permission: "skip", Policy: "{nope"}); err != nil {
		t.Fatal(err)
	}
	set, err := NewSQLStore(st).Policies(ctx, roomID)
	if err == nil || set.Room == nil {
		t.Fatalf("set %+v err %v", set, err)
	}
	if w := rules.Evaluate(set.Room[rules.Skip], time.UTC, nil, time.Now()); w.Allowed {
		t.Fatal("an unreadable policy allows")
	}
}

func TestSQLQuotaUses(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 3, song)
	s := NewSQLStore(st)
	ctx := context.Background()
	now := time.UnixMilli(time.Now().UnixMilli())
	if err := s.Charge(ctx, roomID, Charge{UserID: "amy", Permission: rules.Skip, At: now.Add(-2 * time.Hour)}); err != nil {
		t.Fatal(err)
	}
	entry := &Entry{Track: Track{ID: ids[0]}, Kind: Request, RequestedBy: "amy", CreatedAt: now}
	if err := s.Commit(ctx, roomID, Change{Order: []*Entry{entry}, Charges: []Charge{{UserID: "amy", Permission: rules.RequestTrack, At: now}}}, now); err != nil {
		t.Fatal(err)
	}
	uses, err := s.QuotaUses(ctx, roomID, now.Add(-3*time.Hour))
	if err != nil {
		t.Fatal(err)
	}
	if len(uses) != 2 || uses[0].Permission != rules.Skip || uses[1].Permission != rules.RequestTrack || !uses[1].At.Equal(now) {
		t.Fatalf("uses %+v", uses)
	}
	if err := s.PruneQuotaUses(ctx, roomID, now.Add(-time.Hour)); err != nil {
		t.Fatal(err)
	}
	if uses, _ := s.QuotaUses(ctx, roomID, time.Time{}); len(uses) != 1 {
		t.Fatalf("after pruning %+v", uses)
	}

	failing := &Entry{Track: Track{ID: 999}, Kind: Request, CreatedAt: now}
	if err := s.Commit(ctx, roomID, Change{Requested: []*Entry{failing}, Order: []*Entry{entry}, Charges: []Charge{{UserID: "amy", Permission: rules.Skip, At: now}}}, now); err == nil {
		t.Fatal("commit of a gone entry succeeded")
	}
	if uses, _ := s.QuotaUses(ctx, roomID, time.Time{}); len(uses) != 1 {
		t.Fatalf("a failed commit charged: %+v", uses)
	}
}

func TestSQLThemeRoundTrip(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	other := createRoom(t, st, "o")
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, ok, err := s.Theme(ctx, roomID); ok || err != nil {
		t.Fatalf("new room has a theme: %v %v", ok, err)
	}
	addMember(t, st, roomID, "u1")
	if err := s.SetTheme(ctx, roomID, "minimal", []byte(`{"rule.width":2}`), "u1", time.UnixMilli(5), nil); err != nil {
		t.Fatal(err)
	}
	if err := s.SetTheme(ctx, roomID, "neo-gel", []byte(`{}`), "", time.UnixMilli(6), nil); err != nil {
		t.Fatal(err)
	}
	skin, tokens, ok, err := s.Theme(ctx, roomID)
	if err != nil || !ok || skin != "neo-gel" || string(tokens) != `{}` {
		t.Fatalf("theme %q %s %v %v", skin, tokens, ok, err)
	}
	if _, _, ok, _ := s.Theme(ctx, other); ok {
		t.Fatal("the theme leaked into another room")
	}
	if err := s.SetTheme(ctx, roomID, "neo-gel", []byte(`not json`), "", time.UnixMilli(7), nil); err == nil {
		t.Fatal("stored invalid JSON")
	}
}
