package auth

import (
	"database/sql"
	"encoding/json"
	"errors"
	"net/http"
	"slices"
	"strings"
	"testing"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func ptr[T any](v T) *T { return &v }

func TestUpdateProfile(t *testing.T) {
	f := newFixture(t)
	var changed []string
	defer f.svc.OnProfileChange(func(u string) { changed = append(changed, u) })()
	owner, _ := f.owner()
	lee, cookie := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")

	for name, ch := range map[string]ProfileChange{
		"blank name":     {Name: ptr("  ")},
		"unknown avatar": {Avatar: ptr("cat:purple")},
		"long text":      {Description: ptr(strings.Repeat("x", maxDescriptionRunes+1))},
		"control char":   {Description: ptr("hi\x07")},
	} {
		if _, err := f.svc.UpdateProfile(t.Context(), lee, ch); !errors.Is(err, ErrInvalid) {
			t.Errorf("%s: %v", name, err)
		}
	}
	if len(changed) != 0 {
		t.Fatalf("rejected changes notified %v", changed)
	}

	rec := f.do(http.MethodPut, "/api/me/profile", cookie, `{"name":"Leela","avatar":"bolt:teal","description":"  Mostly 80s synth\nsorry  "}`)
	if rec.Code != http.StatusOK {
		t.Fatalf("PUT profile %d %s", rec.Code, rec.Body)
	}
	var got Profile
	if err := json.Unmarshal(rec.Body.Bytes(), &got); err != nil || got.Name != "Leela" || *got.Avatar != "bolt:teal" || got.Description != "Mostly 80s synth\nsorry" {
		t.Fatalf("profile %+v %v", got, err)
	}
	if !slices.Equal(changed, []string{lee.UserID}) {
		t.Fatalf("notified %v", changed)
	}
	if acc := f.svc.Access(); acc.Name(lee.UserID) != "Leela" || acc.Avatar(lee.UserID) != "bolt:teal" {
		t.Fatalf("access cache %q %q", acc.Name(lee.UserID), acc.Avatar(lee.UserID))
	}
	me, err := f.svc.Me(t.Context(), lee)
	if err != nil || me.Name != "Leela" || me.Description != "Mostly 80s synth\nsorry" {
		t.Fatalf("me %+v %v", me, err)
	}

	if _, err := f.svc.UpdateProfile(t.Context(), lee, ProfileChange{Description: ptr("")}); err != nil {
		t.Fatal(err)
	}
	if me, _ := f.svc.Me(t.Context(), lee); me.Name != "Leela" || me.Description != "" || *me.Avatar != "bolt:teal" {
		t.Fatalf("partial update touched other fields: %+v", me)
	}
	var audits int
	if err := f.st.DB.QueryRowContext(t.Context(), `SELECT count(*) FROM auth_events WHERE kind = 'profile_changed'`).Scan(&audits); err != nil || audits != 2 {
		t.Fatalf("profile audits %d %v", audits, err)
	}
}

func TestDisplaysCannotEditProfiles(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	d, _ := f.display(owner, f.room)
	if _, err := f.svc.UpdateProfile(t.Context(), d, ProfileChange{Name: ptr("Telly")}); !errors.Is(err, ErrForbidden) {
		t.Fatalf("display edited a profile: %v", err)
	}
}

func TestMembersCarryDescriptionsAndWhatTheCallerMayDo(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	mod, _ := f.join(f.invite(owner, f.room, rules.RoleModerator), "Mo")
	dj, _ := f.join(f.invite(owner, f.room, rules.RoleDJ), "Dee")
	lee, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	if _, err := f.svc.UpdateProfile(t.Context(), lee, ProfileChange{Description: ptr("hello")}); err != nil {
		t.Fatal(err)
	}
	ms, err := f.svc.ListMembers(t.Context(), mod, f.room)
	if err != nil {
		t.Fatal(err)
	}
	byID := map[string]Member{}
	for _, m := range ms {
		byID[m.UserID] = m
	}
	if byID[lee.UserID].Description != "hello" {
		t.Errorf("description %q", byID[lee.UserID].Description)
	}
	if m := byID[mod.UserID].Manage; m != nil {
		t.Errorf("may manage self: %+v", m)
	}
	if m := byID[owner.UserID].Manage; m != nil {
		t.Errorf("may manage the owner: %+v", m)
	}
	m := byID[dj.UserID].Manage
	if m == nil || !m.Ban || !m.Edit || !slices.Equal(m.Roles, []string{"listener", "dj"}) || slices.Contains(m.Grantable, "manage_members") {
		t.Fatalf("moderator over dj: %+v", m)
	}
	ms, _ = f.svc.ListMembers(t.Context(), lee, f.room)
	for _, m := range ms {
		if m.Manage != nil {
			t.Fatalf("listener may manage %s: %+v", m.UserID, m.Manage)
		}
	}
}

func TestBannedFormerMembersAreListed(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	lee, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	gone, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Gus")
	now := f.clk.Now().UnixMilli()
	for _, b := range []db.UpsertUserBanParams{
		{RoomID: f.room, UserID: sql.NullString{String: lee.UserID, Valid: true}, CreatedAt: now},
		{RoomID: f.room, UserID: sql.NullString{String: gone.UserID, Valid: true}, Until: sql.NullInt64{Int64: now - 1, Valid: true}, CreatedAt: now},
	} {
		if err := f.st.UpsertUserBan(t.Context(), b); err != nil {
			t.Fatal(err)
		}
	}
	for _, u := range []Principal{lee, gone} {
		if err := f.svc.RemoveMember(t.Context(), owner, f.room, u.UserID); err != nil {
			t.Fatal(err)
		}
	}
	ms, err := f.svc.ListMembers(t.Context(), owner, f.room)
	if err != nil {
		t.Fatal(err)
	}
	var former []string
	for _, m := range ms {
		if m.Former {
			former = append(former, m.Name)
			if m.Manage == nil || !m.Manage.Ban {
				t.Errorf("owner cannot lift %s's ban: %+v", m.Name, m.Manage)
			}
			if m.Manage != nil && m.Manage.Edit {
				t.Errorf("owner may edit former member %s: %+v", m.Name, m.Manage)
			}
		}
	}
	if !slices.Equal(former, []string{"Lee"}) {
		t.Fatalf("former members %v", former)
	}
}

func TestEditNeedsAGrantCap(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	dj, _ := f.join(f.invite(owner, f.room, rules.RoleDJ), "Dee")
	lee, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	allow := true
	if err := f.svc.SetMember(t.Context(), owner, f.room, dj.UserID, MemberChange{
		Overrides: map[rules.Permission]*bool{rules.ManageMembers: &allow, rules.BanUser: &allow},
	}); err != nil {
		t.Fatal(err)
	}
	ms, err := f.svc.ListMembers(t.Context(), dj, f.room)
	if err != nil {
		t.Fatal(err)
	}
	for _, m := range ms {
		if m.UserID == lee.UserID && (m.Manage == nil || !m.Manage.Ban || m.Manage.Edit) {
			t.Fatalf("dj with overrides over listener: %+v", m.Manage)
		}
	}
}

func TestRedeemingWithANewAvatarIsAProfileChange(t *testing.T) {
	f := newFixture(t)
	var changed []string
	defer f.svc.OnProfileChange(func(u string) { changed = append(changed, u) })()
	owner, _ := f.owner()
	lee, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	for _, av := range []string{"pets:teal", "pets:teal"} {
		if _, err := f.svc.Redeem(t.Context(), Redemption{Token: f.invite(owner, f.other, rules.RoleListener), Avatar: av, Existing: &lee}); err != nil {
			t.Fatal(err)
		}
	}
	if !slices.Equal(changed, []string{lee.UserID}) || f.svc.access.Avatar(lee.UserID) != "pets:teal" {
		t.Fatalf("changed %v avatar %q", changed, f.svc.access.Avatar(lee.UserID))
	}
}

func TestPublicRatingsToggle(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	lee, cookie := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	if me, err := f.svc.Me(t.Context(), lee); err != nil || me.PublicRatings {
		t.Fatalf("default me %+v %v", me, err)
	}
	rec := f.do(http.MethodPut, "/api/me/profile", cookie, `{"publicRatings":true}`)
	var got Profile
	if err := json.Unmarshal(rec.Body.Bytes(), &got); err != nil || rec.Code != http.StatusOK || !got.PublicRatings || got.Name != "Lee" {
		t.Fatalf("PUT %d %+v %v", rec.Code, got, err)
	}
	if me, _ := f.svc.Me(t.Context(), lee); !me.PublicRatings {
		t.Error("me not public")
	}
	members, err := f.svc.ListMembers(t.Context(), owner, f.room)
	if err != nil {
		t.Fatal(err)
	}
	for _, m := range members {
		if m.PublicRatings != (m.UserID == lee.UserID) {
			t.Errorf("member %s publicRatings %v", m.Name, m.PublicRatings)
		}
	}
	if _, err := f.svc.UpdateProfile(t.Context(), lee, ProfileChange{Name: ptr("Leela")}); err != nil {
		t.Fatal(err)
	}
	if me, _ := f.svc.Me(t.Context(), lee); !me.PublicRatings {
		t.Error("a name change reset publicRatings")
	}
	if _, err := f.svc.UpdateProfile(t.Context(), lee, ProfileChange{PublicRatings: ptr(false)}); err != nil {
		t.Fatal(err)
	}
	if me, _ := f.svc.Me(t.Context(), lee); me.PublicRatings {
		t.Error("still public")
	}
}
