package sonos

import (
	"context"
	"log/slog"
	"net/netip"
	"slices"
	"testing"
	"time"
)

const household = `<ZoneGroupState><ZoneGroups>
<ZoneGroup Coordinator="K" ID="K:1"><ZoneGroupMember UUID="K" Location="http://10.0.0.85:1400/x" ZoneName="Kitchen Move"/></ZoneGroup>
<ZoneGroup Coordinator="D1" ID="D1:1">
 <ZoneGroupMember UUID="D2" Location="http://10.0.0.238:1400/x" ZoneName="Dining Room" Invisible="1" ChannelMapSet="D1:LF,LF;D2:RF,RF"/>
 <ZoneGroupMember UUID="D1" Location="http://10.0.0.126:1400/x" ZoneName="Dining Room" ChannelMapSet="D1:LF,LF;D2:RF,RF"/></ZoneGroup>
<ZoneGroup Coordinator="L" ID="L:1">
 <ZoneGroupMember UUID="B" Location="http://10.0.0.61:1400/x" ZoneName="Bedroom"/>
 <ZoneGroupMember UUID="L" Location="http://10.0.0.60:1400/x" ZoneName="Living Room" HTSatChanMapSet="L:LF,RF;S:SW"><Satellite UUID="S" Location="http://10.0.0.62:1400/x" ZoneName="Living Room" Invisible="1"/></ZoneGroupMember></ZoneGroup>
</ZoneGroups><VanishedDevices><Device UUID="Z" ZoneName="Shed"/></VanishedDevices></ZoneGroupState>`

func TestParseTopology(t *testing.T) {
	groups, err := parseTopology(household)
	if err != nil || len(groups) != 3 {
		t.Fatalf("parseTopology = %+v, %v", groups, err)
	}
	for i, want := range []struct {
		uuid, addr, name string
		pair             bool
		members          int
	}{
		{"K", "10.0.0.85:1400", "Kitchen Move", false, 1},
		{"D1", "10.0.0.126:1400", "Dining Room", true, 2},
		{"L", "10.0.0.60:1400", "Living Room + Bedroom", false, 3},
	} {
		g := groups[i]
		if g.UUID != want.uuid || g.Addr != want.addr || g.Name() != want.name || g.Pair != want.pair || len(g.Members) != want.members {
			t.Errorf("group %d = %+v, want %+v", i, g, want)
		}
	}
	if g, addr, ok := Find(groups, "B"); !ok || g.UUID != "L" || addr != "10.0.0.61:1400" {
		t.Errorf("Find(B) = %v %q %v", g, addr, ok)
	}
}

func TestNeighbours(t *testing.T) {
	got := Neighbours(netip.MustParseAddr("192.168.1.156"))
	if len(got) != 254 || got[0] != "192.168.1.1:1400" || got[253] != "192.168.1.254:1400" {
		t.Fatalf("Neighbours = %d, %q…", len(got), got[0])
	}
}

func TestDiscoverAndState(t *testing.T) {
	z := newZonePlayer(t, "PLAYING", "")
	gone := newZonePlayer(t, "", "")
	gone.Close()
	groups := Discover(t.Context(), []string{gone.addr(), z.addr()})
	g, _, ok := Find(groups, "LEAD")
	if !ok || g.Addr != z.addr() {
		t.Fatalf("Discover = %+v", groups)
	}
	for uri, want := range map[string]State{
		radioScheme + roomURL:       Playing,
		"x-sonos-htastream:L:spdif": TV,
		"x-sonosapi-stream:radio2":  Busy,
	} {
		z.set("PLAYING", uri)
		if got := g.State(t.Context(), roomURL); got != want {
			t.Errorf("playing %s = %s, want %s", uri, got, want)
		}
	}
	z.set("PAUSED_PLAYBACK", "x-sonosapi-stream:radio2")
	if got := g.State(t.Context(), roomURL); got != Free {
		t.Errorf("paused = %s", got)
	}
	z.Close()
	if got := g.State(t.Context(), roomURL); got != Unknown {
		t.Errorf("gone = %s", got)
	}
}

func TestFollowsASpeakerToItsNewAddress(t *testing.T) {
	old, now := newZonePlayer(t, "", ""), newZonePlayer(t, "STOPPED", "")
	old.Close()
	searches := 0
	var found []string
	k := Follow("LEAD", old.addr(), "Kookbox", func(context.Context) (string, error) { return roomURL, nil },
		func(ctx context.Context) []Group { searches++; return Discover(ctx, found) }, slog.New(slog.DiscardHandler))
	for range 2 {
		if err := k.tick(t.Context(), false); err == nil {
			t.Fatal("tick found a speaker that is gone")
		}
	}
	if searches != 1 {
		t.Fatalf("searched %d times within a minute", searches)
	}
	found, k.searched = []string{now.addr()}, time.Time{}
	for range 2 {
		if err := k.tick(t.Context(), false); err != nil {
			t.Fatal(err)
		}
	}
	if got := now.take(); !slices.Equal(got, []string{"SetAVTransportURI", "Play"}) || searches != 2 {
		t.Fatalf("speaker was sent %v after %d searches", got, searches)
	}
}
