package room

import (
	"context"
	"slices"
	"testing"
	"testing/synctest"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
)

type presenceFixture struct {
	r     *Room
	perms *mutablePerms
	watch *subscriber
	names map[string]string
}

func presenceRoom(t *testing.T) *presenceFixture {
	t.Helper()
	f := &presenceFixture{
		perms: &mutablePerms{u: userPerms{"amy": {}, "bob": {}}},
		watch: &subscriber{},
		names: map[string]string{"amy": "Amy", "bob": "Bob"},
	}
	f.r, _ = startRoom(t, Config{Store: newMemStore(8, song), Players: (&scriptedPlayer{}).factory(), Upcoming: 3,
		Permissions: f.perms, Names: func(id string) string { return f.names[id] },
		Avatars: func(id string) string { return "star:" + id }})
	join(t, f.r, f.watch, "", 0)
	return f
}

func (f *presenceFixture) connect(t *testing.T, user string) *subscriber {
	t.Helper()
	sub := &subscriber{user: user}
	join(t, f.r, sub, "", 0)
	return sub
}

func (f *presenceFixture) leave(t *testing.T, sub *subscriber) {
	t.Helper()
	f.r.Leave(sub)
	stateOf(t, f.r)
}

func (f *presenceFixture) changes() []string {
	f.watch.mu.Lock()
	defer f.watch.mu.Unlock()
	var out []string
	for _, ev := range f.watch.events {
		if pc := ev.GetPresenceChanged(); pc != nil {
			state := "off"
			if pc.GetOnline() {
				state = "on"
			}
			out = append(out, pc.GetUser().GetUserId()+":"+state)
		}
	}
	return out
}

func (f *presenceFixture) present(t *testing.T) []string {
	t.Helper()
	f.watch.mu.Lock()
	defer f.watch.mu.Unlock()
	if f.watch.modelErr != nil {
		t.Fatal(f.watch.modelErr)
	}
	ids := make([]string, 0, len(f.watch.present))
	for id := range f.watch.present {
		ids = append(ids, id)
	}
	slices.Sort(ids)
	return ids
}

func settle(t *testing.T, r *Room, d time.Duration) {
	t.Helper()
	time.Sleep(d)
	synctest.Wait()
	stateOf(t, r)
}

func TestPresenceCountsConnectionsPerUser(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := presenceRoom(t)
		a1 := f.connect(t, "amy")
		a2 := f.connect(t, "amy")
		wantEvents(t, f.changes(), "dev:test:on", "amy:on")
		f.leave(t, a1)
		settle(t, f.r, DefaultPresenceGrace*2)
		wantEvents(t, f.changes(), "dev:test:on", "amy:on")
		f.leave(t, a2)
		settle(t, f.r, DefaultPresenceGrace-time.Second)
		if got := f.present(t); !slices.Equal(got, []string{"amy", "dev:test"}) {
			t.Fatalf("present during grace %v", got)
		}
		settle(t, f.r, time.Second)
		wantEvents(t, f.changes(), "dev:test:on", "amy:on", "amy:off")
		if got := f.present(t); !slices.Equal(got, []string{"dev:test"}) {
			t.Fatalf("present after grace %v", got)
		}
	})
}

func TestReconnectWithinGraceIsSilent(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := presenceRoom(t)
		f.leave(t, f.connect(t, "amy"))
		settle(t, f.r, DefaultPresenceGrace/2)
		b := f.connect(t, "amy")
		settle(t, f.r, DefaultPresenceGrace/2+time.Second)
		f.leave(t, b)
		settle(t, f.r, DefaultPresenceGrace/2+time.Second)
		f.leave(t, f.connect(t, "amy"))
		settle(t, f.r, DefaultPresenceGrace-time.Second)
		wantEvents(t, f.changes(), "dev:test:on", "amy:on")
		settle(t, f.r, time.Second)
		wantEvents(t, f.changes(), "dev:test:on", "amy:on", "amy:off")
	})
}

func TestDisplaysAreNeverPresent(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := presenceRoom(t)
		d := &subscriber{user: "amy", display: 1}
		join(t, f.r, d, "", 0)
		f.leave(t, d)
		settle(t, f.r, DefaultPresenceGrace*2)
		wantEvents(t, f.changes(), "dev:test:on")
	})
}

func TestSnapshotAndReplayCarryPresence(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := presenceRoom(t)
		f.connect(t, "amy")
		late := &subscriber{}
		join(t, f.r, late, "", 0)
		late.mu.Lock()
		snap := late.events[0].GetSnapshot()
		late.mu.Unlock()
		var got []string
		for _, p := range snap.GetPresent() {
			got = append(got, p.GetUserId()+"="+p.GetName()+"/"+p.GetAvatar())
		}
		if !slices.Equal(got, []string{"amy=Amy/star:amy", "dev:test=/star:dev:test"}) {
			t.Fatalf("snapshot present %v", got)
		}

		f.watch.mu.Lock()
		epoch, seq := f.watch.result.GetEpoch(), f.watch.lastSeq
		f.watch.mu.Unlock()
		f.connect(t, "bob")
		resumed := &subscriber{budget: 10}
		resumed.lastSeq = seq
		resumed.present = map[string]*kookboxv1.PresentUser{}
		join(t, f.r, resumed, epoch, seq)
		resumed.mu.Lock()
		defer resumed.mu.Unlock()
		if !resumed.result.GetResumed() || resumed.present["bob"] == nil || resumed.modelErr != nil {
			t.Fatalf("replay missed bob: %v %v", resumed.present, resumed.modelErr)
		}
	})
}

func TestRevokedUserGoesOfflineWithoutGrace(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := presenceRoom(t)
		a := f.connect(t, "amy")
		f.perms.mu.Lock()
		delete(f.perms.u, "amy")
		f.perms.mu.Unlock()
		f.leave(t, a)
		settle(t, f.r, 0)
		wantEvents(t, f.changes(), "dev:test:on", "amy:on", "amy:off")
	})
}

func TestProfileChangeUpdatesPresenceAndRefreshesMembers(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := presenceRoom(t)
		f.connect(t, "amy")
		f.names["amy"] = "Amelia"
		f.r.ProfileChanged("amy")
		f.r.ProfileChanged("eve")
		stateOf(t, f.r)
		wantEvents(t, f.changes(), "dev:test:on", "amy:on", "amy:on")
		f.watch.mu.Lock()
		defer f.watch.mu.Unlock()
		if f.watch.present["amy"].GetName() != "Amelia" {
			t.Fatalf("name not updated: %v", f.watch.present["amy"])
		}
		if !slices.Equal(f.watch.members, []string{"amy"}) {
			t.Fatalf("member refreshes %v", f.watch.members)
		}
	})
}

func TestMemberChangeIsBroadcast(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := presenceRoom(t)
		f.r.MemberChanged("bob")
		stateOf(t, f.r)
		f.watch.mu.Lock()
		defer f.watch.mu.Unlock()
		if !slices.Equal(f.watch.members, []string{"bob"}) {
			t.Fatalf("member refreshes %v", f.watch.members)
		}
	})
}

func TestBanUntilRoomMidnight(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, nil)
		_, e := f.r.Ban(context.Background(), auth.Principal{UserID: "amy"},
			&kookboxv1.Ban{Target: userTarget("bob"), UntilRoomMidnight: true})
		if e != nil {
			t.Fatal(e)
		}
		bans := f.snapshot(t).GetBans()
		if len(bans) != 1 {
			t.Fatalf("bans %v", bans)
		}
		until := time.UnixMilli(bans[0].GetUntilUnixMs()).In(time.Local)
		now := time.Now().In(time.Local)
		if until.Hour() != 0 || until.Minute() != 0 || !until.After(now) || until.Sub(now) > 24*time.Hour {
			t.Fatalf("until %v from %v", until, now)
		}
	})
}

func TestNextMidnightUsesTheZone(t *testing.T) {
	ny, err := time.LoadLocation("America/New_York")
	if err != nil {
		t.Skip(err)
	}
	now := time.Date(2026, 12, 18, 3, 30, 0, 0, time.UTC)
	if got, want := nextMidnight(now, ny), time.Date(2026, 12, 18, 0, 0, 0, 0, ny); !got.Equal(want) {
		t.Fatalf("got %v want %v", got, want)
	}
}

func TestNextMidnightSkippedByDST(t *testing.T) {
	scl, err := time.LoadLocation("America/Santiago")
	if err != nil {
		t.Skip(err)
	}
	now := time.Date(2026, 9, 6, 2, 0, 0, 0, time.UTC)
	if got, want := nextMidnight(now, scl), time.Date(2026, 9, 6, 4, 0, 0, 0, time.UTC); !got.Equal(want) {
		t.Fatalf("got %v want %v", got.In(scl), want.In(scl))
	}
}
