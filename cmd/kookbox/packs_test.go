package main

import (
	"os"
	"slices"
	"testing"
	"time"

	"github.com/coder/websocket"
	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/theme"
)

func TestMain(m *testing.M) {
	roomPacks = func() []theme.Pack { return nil }
	os.Exit(m.Run())
}

func packCoveringToday(t *testing.T) theme.Pack {
	t.Helper()
	i := slices.IndexFunc(theme.BuiltinPacks(), func(p theme.Pack) bool { return p.ID == "christmas" })
	if i < 0 {
		t.Fatal("no christmas pack")
	}
	p := theme.BuiltinPacks()[i]
	today := theme.Today(time.Now(), time.UTC)
	yesterday := theme.Today(time.Now().AddDate(0, 0, -1), time.UTC)
	tomorrow := theme.Today(time.Now().AddDate(0, 0, 1), time.UTC)
	if today.Month == time.February && today.Day == 29 {
		today = yesterday
	}
	if !yesterday.Valid() {
		yesterday = today
	}
	if !tomorrow.Valid() {
		tomorrow = today
	}
	p.Window = theme.Window{Start: yesterday, End: tomorrow}
	return p
}

func TestChristmasPackReachesEveryClientAndDeletesCleanly(t *testing.T) {
	pack := packCoveringToday(t)
	roomPacks = func() []theme.Pack { return []theme.Pack{pack} }
	t.Cleanup(func() { roomPacks = func() []theme.Pack { return nil } })

	s := startIdentityServer(t)
	guest := s.join(s.owner.invite("listener"), "Gus")
	kiosk := s.pairDisplay(s.owner)
	conns := map[string]*websocket.Conn{"owner": s.owner.mustDial(), "member": guest.mustDial(), "display": kiosk.mustDial()}
	for name, c := range conns {
		th := joinedTheme(t, c)
		if th.GetActiveEventId() != "christmas" || th.GetTokens()["color.accent"].GetColor() != "#FFFF4058" ||
			th.GetTokens()["gel.frost"].GetNumber() != 1 || !slices.Contains(th.GetFx(), "snow") {
			t.Fatalf("%s joined with %v", name, th)
		}
	}

	send(t, conns["owner"], &kookboxv1.Command{Id: "d", Kind: &kookboxv1.Command_DeleteRoomEvent{
		DeleteRoomEvent: &kookboxv1.DeleteRoomEvent{Id: "christmas"},
	}})
	var off *kookboxv1.ResolvedTheme
	for name, c := range conns {
		id := ""
		if name == "owner" {
			id = "d"
		}
		th, res := awaitTheme(t, c, id)
		if res.GetError() != nil {
			t.Fatalf("delete: %v", res)
		}
		if th.GetActiveEventId() != "" || th.GetTokens()["gel.frost"].GetNumber() != 0 || len(th.GetFx()) != 0 {
			t.Fatalf("%s saw %v after the delete", name, th)
		}
		if off != nil && !proto.Equal(th, off) {
			t.Fatalf("%s saw %v, others %v", name, th, off)
		}
		off = th
	}
}
