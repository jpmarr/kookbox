package rules

import "testing"

func TestRolePermissions(t *testing.T) {
	for _, tc := range []struct {
		role       Role
		has, lacks []Permission
	}{
		{RoleListener, []Permission{Join, RequestTrack, RequestAlbum, Vote}, []Permission{Skip, Transport, Volume, BanUser, Invite}},
		{RoleDJ, []Permission{Skip, RequestLocked, RequestConsecutiveArtistTracks, Transport, Volume}, []Permission{BanUser, BanTrack, Invite, ManageMembers}},
		{RoleModerator, []Permission{BanUser, BanTrack, Invite, ManageMembers}, []Permission{ManageRoom}},
		{RoleOwner, AllPermissions(), nil},
	} {
		set := tc.role.Permissions()
		for _, p := range tc.has {
			if !set.Has(p) {
				t.Errorf("%v lacks %v", tc.role, p)
			}
		}
		for _, p := range tc.lacks {
			if set.Has(p) {
				t.Errorf("%v has %v", tc.role, p)
			}
		}
	}
}

func TestRoleRankIncludesLower(t *testing.T) {
	for r := RoleDJ; r <= RoleOwner; r++ {
		if lower := (r - 1).Permissions(); r.Permissions()&lower != lower {
			t.Errorf("%v does not include %v", r, r-1)
		}
	}
}

func TestGrantCap(t *testing.T) {
	for _, tc := range []struct {
		role    Role
		maxRole Role
		set     Set
	}{
		{RoleListener, 0, 0},
		{RoleDJ, 0, 0},
		{RoleModerator, RoleDJ, RoleDJ.Permissions()},
		{RoleOwner, RoleOwner, RoleOwner.Permissions()},
	} {
		if r, s := tc.role.GrantCap(); r != tc.maxRole || s != tc.set {
			t.Errorf("%v.GrantCap() = %v, %b; want %v, %b", tc.role, r, s, tc.maxRole, tc.set)
		}
	}
}

func TestEffectiveDenyWins(t *testing.T) {
	got := Effective(RoleListener, SetOf(Skip, Vote), SetOf(Vote, Skip, RequestAlbum))
	if got.Has(Skip) || got.Has(Vote) || got.Has(RequestAlbum) || !got.Has(RequestTrack) {
		t.Fatalf("Effective = %v", got.List())
	}
	if got := Effective(RoleListener, SetOf(Skip), 0); !got.Has(Skip) {
		t.Fatal("allow override not applied")
	}
}

func TestNamesRoundTrip(t *testing.T) {
	for _, p := range AllPermissions() {
		if q, ok := ParsePermission(p.String()); !ok || q != p {
			t.Errorf("ParsePermission(%q) = %v, %v", p.String(), q, ok)
		}
	}
	for r := RoleListener; r <= RoleOwner; r++ {
		if q, ok := ParseRole(r.String()); !ok || q != r {
			t.Errorf("ParseRole(%q) = %v, %v", r.String(), q, ok)
		}
	}
	if _, ok := ParsePermission("nope"); ok {
		t.Error("ParsePermission accepted an unknown name")
	}
	if _, ok := ParseRole(""); ok {
		t.Error("ParseRole accepted an empty name")
	}
}
