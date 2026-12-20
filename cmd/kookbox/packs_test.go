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
	_ = os.Setenv("KOOKBOX_NAME_SERVICE", "off")
	os.Exit(m.Run())
}

func allYearChristmas(t *testing.T) theme.Pack {
	t.Helper()
	i := slices.IndexFunc(theme.BuiltinPacks(), func(p theme.Pack) bool { return p.ID == "christmas" })
	if i < 0 {
		t.Fatal("no christmas pack")
	}
	p := theme.BuiltinPacks()[i]
	p.Window = theme.Window{Start: theme.MonthDay{Month: time.January, Day: 1}, End: theme.MonthDay{Month: time.December, Day: 31}}
	return p
}

func TestChristmasPackReachesEveryClientAndDeletesCleanly(t *testing.T) {
	pack := allYearChristmas(t)
	roomPacks = func() []theme.Pack { return []theme.Pack{pack} }
	t.Cleanup(func() { roomPacks = func() []theme.Pack { return nil } })

	s := startIdentityServer(t)
	guest := s.join(s.owner.invite("listener"), "Gus")
	kiosk := s.pairDisplay(s.owner)
	conns := map[string]*websocket.Conn{"owner": s.owner.mustDial(), "member": guest.mustDial(), "display": kiosk.mustDial()}
	for name, c := range conns {
		th := joinedTheme(t, c)
		if th.GetActiveEventId() != "christmas" || th.GetTokens()["color.accent"].GetColor() != "#FFFF4F65" ||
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
