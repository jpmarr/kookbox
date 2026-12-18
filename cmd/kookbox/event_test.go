package main

import (
	"testing"
	"time"

	"github.com/coder/websocket"
	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

func TestEventSwitchesAndRevertsEveryClient(t *testing.T) {
	s := startIdentityServer(t)
	guest := s.join(s.owner.invite("listener"), "Gus")
	kiosk := s.pairDisplay(s.owner)

	conns := map[string]*websocket.Conn{"owner": s.owner.mustDial(), "member": guest.mustDial(), "display": kiosk.mustDial()}
	var base *kookboxv1.ResolvedTheme
	for _, c := range conns {
		base = joinedTheme(t, c)
	}

	ev := &kookboxv1.RoomEvent{
		Id: "flash", Name: "Flash", Enabled: true, PatchJson: `{"color.accent":"#FFD54A"}`, Fx: []string{"snow"},
	}
	if res := command(t, conns["member"], &kookboxv1.Command{Id: "x", Kind: &kookboxv1.Command_PutRoomEvent{
		PutRoomEvent: &kookboxv1.PutRoomEvent{Event: ev},
	}}); res.GetError().GetCode() != deniedCode {
		t.Fatalf("member scheduled an event: %v", res)
	}
	now := time.Now()
	ev.Schedule = &kookboxv1.RoomEvent_Once{Once: &kookboxv1.EventSpan{
		StartsAtUnixMs: now.Add(300 * time.Millisecond).UnixMilli(), EndsAtUnixMs: now.Add(1500 * time.Millisecond).UnixMilli(),
	}}
	send(t, conns["owner"], &kookboxv1.Command{Id: "e1", Kind: &kookboxv1.Command_PutRoomEvent{
		PutRoomEvent: &kookboxv1.PutRoomEvent{Event: ev},
	}})

	for name, c := range conns {
		id := ""
		if name == "owner" {
			id = "e1"
		}
		on, _ := awaitTheme(t, c, id)
		if on.GetActiveEventId() != "flash" || on.GetTokens()["color.accent"].GetColor() != "#FFFFD54A" || len(on.GetFx()) != 1 {
			t.Fatalf("%s saw %v during the event", name, on)
		}
		off, _ := awaitTheme(t, c, "")
		if !proto.Equal(off, base) {
			t.Fatalf("%s saw %v after the event, want %v", name, off, base)
		}
	}

	res := command(t, conns["owner"], &kookboxv1.Command{Id: "l", Kind: &kookboxv1.Command_ListRoomEvents{ListRoomEvents: &kookboxv1.ListRoomEvents{}}})
	list := res.GetListRoomEvents()
	if len(list.GetEvents()) != 1 || list.GetEvents()[0].GetId() != "flash" || len(list.GetActiveIds()) != 0 {
		t.Fatalf("list %v", res)
	}
}
