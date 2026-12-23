package main

import (
	"testing"

	"github.com/coder/websocket"
	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

func updateTheme(t *testing.T, conn *websocket.Conn, id, skin, tokens string) {
	t.Helper()
	send(t, conn, &kookboxv1.Command{Id: id, Kind: &kookboxv1.Command_UpdateRoomTheme{
		UpdateRoomTheme: &kookboxv1.UpdateRoomTheme{SkinId: skin, TokensJson: tokens},
	}})
}

// awaitTheme reads until a ThemeChanged arrives; with a command id, it also needs that command's Result.
func awaitTheme(t *testing.T, conn *websocket.Conn, commandID string) (*kookboxv1.ResolvedTheme, *kookboxv1.Result) {
	t.Helper()
	var theme *kookboxv1.ResolvedTheme
	var res *kookboxv1.Result
	for theme == nil || (commandID != "" && res == nil) {
		env := receive(t, conn)
		if th := env.GetEvent().GetThemeChanged(); th != nil {
			theme = th.GetTheme()
		}
		if r := env.GetResult(); r.GetCommandId() == commandID && commandID != "" {
			if r.GetError() != nil {
				t.Fatalf("command %s: %v", commandID, r.GetError())
			}
			res = r
		}
	}
	return theme, res
}

func joinedTheme(t *testing.T, conn *websocket.Conn) *kookboxv1.ResolvedTheme {
	t.Helper()
	if res := joinRoom(t, conn, "j", "main"); res.GetJoinRoom() == nil {
		t.Fatalf("join: %v", res)
	}
	for {
		if snap := receive(t, conn).GetEvent().GetSnapshot(); snap != nil {
			return snap.GetTheme()
		}
	}
}

func TestRoomThemeReachesEveryClient(t *testing.T) {
	s := startIdentityServer(t)
	guest := s.join(s.owner.invite("listener"), "Gus")
	kiosk := s.pairDisplay(s.owner)

	owner, member, display := s.owner.mustDial(), guest.mustDial(), kiosk.mustDial()
	for _, c := range []*websocket.Conn{owner, member, display} {
		if th := joinedTheme(t, c); th.GetSkinId() != "neo-gel" || len(th.GetTokens()) == 0 {
			t.Fatalf("joined with theme %v", th)
		}
	}

	updateTheme(t, owner, "t1", "minimal", `{"color.accent":"#B3261E"}`)
	sent, _ := awaitTheme(t, owner, "t1")
	if sent.GetSkinId() != "minimal" || sent.GetTokens()["color.accent"].GetColor() != "#FFB3261E" {
		t.Fatalf("owner saw %v", sent)
	}
	for name, c := range map[string]*websocket.Conn{"member": member, "display": display} {
		if got, _ := awaitTheme(t, c, ""); !proto.Equal(got, sent) {
			t.Fatalf("%s saw %v, want %v", name, got, sent)
		}
	}

	if res := command(t, owner, &kookboxv1.Command{Id: "t2", Kind: &kookboxv1.Command_UpdateRoomTheme{
		UpdateRoomTheme: &kookboxv1.UpdateRoomTheme{SkinId: "minimal", TokensJson: `{"color.accent":"#b3261e"}`},
	}}); res.GetUpdateRoomTheme() == nil {
		t.Fatalf("identical update: %v", res)
	}
	if res := setVolume(t, owner, "v", 30); res.GetError() != nil {
		t.Fatal(res)
	}
	for {
		ev := receive(t, member).GetEvent()
		if ev.GetThemeChanged() != nil {
			t.Fatal("an identical update was broadcast")
		}
		if ev.GetVolumeChanged() != nil {
			break
		}
	}

	for name, c := range map[string]*websocket.Conn{"member": member, "display": display} {
		res := command(t, c, &kookboxv1.Command{Id: "x", Kind: &kookboxv1.Command_UpdateRoomTheme{
			UpdateRoomTheme: &kookboxv1.UpdateRoomTheme{TokensJson: `{}`},
		}})
		if res.GetError().GetCode() != deniedCode {
			t.Fatalf("%s changed the theme: %v", name, res)
		}
	}
	res := command(t, owner, &kookboxv1.Command{Id: "bad", Kind: &kookboxv1.Command_UpdateRoomTheme{
		UpdateRoomTheme: &kookboxv1.UpdateRoomTheme{TokensJson: `{"radius.tile": 99}`},
	}})
	if res.GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID || res.GetError().GetDetail() != "radius.tile: must be between 0.0 and 48.0" {
		t.Fatalf("invalid update: %v", res)
	}

	row, err := s.st.GetRoomTheme(t.Context(), mainRoomID(t, s))
	if err != nil || row.Skin != "minimal" || row.Tokens != `{"color.accent":"#FFB3261E"}` {
		t.Fatalf("stored %+v %v", row, err)
	}
	if th := joinedTheme(t, guest.mustDial()); !proto.Equal(th, sent) {
		t.Fatalf("a new connection joined with %v", th)
	}
}

func TestSavedThemesAreSharedByRooms(t *testing.T) {
	s := startIdentityServer(t)
	conn := s.owner.mustDial()
	joinRoom(t, conn, "j", "main")
	saved := &kookboxv1.SavedTheme{Name: "Cosy", SkinId: "minimal", TokensJson: `{"rule.width":2}`}
	if res := command(t, conn, &kookboxv1.Command{Id: "s", Kind: &kookboxv1.Command_SaveTheme{
		SaveTheme: &kookboxv1.SaveTheme{Theme: saved},
	}}); res.GetSaveTheme() == nil {
		t.Fatalf("save: %v", res)
	}
	joinRoom(t, conn, "j2", "other")
	if res := command(t, conn, &kookboxv1.Command{Id: "r", Kind: &kookboxv1.Command_RenameSavedTheme{
		RenameSavedTheme: &kookboxv1.RenameSavedTheme{From: "Cosy", To: "Snug"},
	}}); res.GetRenameSavedTheme() == nil {
		t.Fatalf("rename: %v", res)
	}
	list := func(id string) []*kookboxv1.SavedTheme {
		return command(t, conn, &kookboxv1.Command{Id: id, Kind: &kookboxv1.Command_ListSavedThemes{
			ListSavedThemes: &kookboxv1.ListSavedThemes{},
		}}).GetListSavedThemes().GetThemes()
	}
	saved.Name = "Snug"
	if got := list("l"); len(got) != 1 || !proto.Equal(got[0], saved) {
		t.Fatalf("the other room lists %v", got)
	}
	if res := command(t, conn, &kookboxv1.Command{Id: "d", Kind: &kookboxv1.Command_DeleteSavedTheme{
		DeleteSavedTheme: &kookboxv1.DeleteSavedTheme{Name: "Snug"},
	}}); res.GetDeleteSavedTheme() == nil {
		t.Fatalf("delete: %v", res)
	}
	if got := list("l2"); len(got) != 0 {
		t.Fatalf("after deleting: %v", got)
	}
}

func mainRoomID(t *testing.T, s *identityServer) int64 {
	t.Helper()
	r, err := s.st.GetRoomBySlug(t.Context(), "main")
	if err != nil {
		t.Fatal(err)
	}
	return r.ID
}
