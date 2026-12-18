package room

import (
	"context"
	"testing"
	"testing/synctest"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
)

func namedCtrlRoom(t *testing.T) *pollFixture {
	t.Helper()
	f := &pollFixture{store: newMemStore(8, song), p: &scriptedPlayer{}, sub: &subscriber{}}
	f.r, f.cancel = startRoom(t, Config{Store: f.store, Players: f.p.factory(), Upcoming: 3, Permissions: ctrlPerms,
		Names: func(id string) string { return map[string]string{"amy": "Amy", "bob": "Bob", "cat": "Cat"}[id] }})
	join(t, f.r, f.sub, "", 0)
	f.head = startCued(t, f.r, f.p)
	return f
}

func TestActorEventsCarryNames(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := namedCtrlRoom(t)
		n := f.mark()
		amy := auth.Principal{UserID: "amy"}
		if _, e := f.r.SetTransport(context.Background(), amy, &kookboxv1.SetTransport{Paused: true}); e != nil {
			t.Fatal(e)
		}
		if _, e := f.r.SetVolume(context.Background(), amy, &kookboxv1.SetVolume{Volume: 40}); e != nil {
			t.Fatal(e)
		}
		if e := f.ban("amy", userTarget("cat"), 0); e != nil {
			t.Fatal(e)
		}
		if _, e := f.r.Unban(context.Background(), amy, &kookboxv1.Unban{Target: userTarget("cat")}); e != nil {
			t.Fatal(e)
		}
		if _, e := f.vote("bob", f.head, kookboxv1.VoteChoice_VOTE_CHOICE_SKIP); e != nil {
			t.Fatal(e)
		}
		if e := f.skip("amy", stateOf(t, f.r).upcoming[0]); e != nil {
			t.Fatal(e)
		}
		stateOf(t, f.r)

		seen := map[string]string{}
		f.sub.mu.Lock()
		for _, ev := range f.sub.events[n:] {
			switch {
			case ev.GetTransportChanged() != nil:
				seen["transport"] = ev.GetTransportChanged().GetByName()
			case ev.GetVolumeChanged() != nil:
				seen["volume"] = ev.GetVolumeChanged().GetByName()
			case ev.GetBanned() != nil:
				seen["banned"] = ev.GetBanned().GetBan().GetByName()
			case ev.GetUnbanned() != nil:
				seen["unbanned"] = ev.GetUnbanned().GetByName()
			case ev.GetPollStarted() != nil:
				seen["poll"] = ev.GetPollStarted().GetPoll().GetStartedByName()
			case ev.GetQueueChanged().GetByUserId() != "":
				seen["queue"] = ev.GetQueueChanged().GetByName()
			}
		}
		f.sub.mu.Unlock()
		want := map[string]string{"transport": "Amy", "volume": "Amy", "banned": "Amy", "unbanned": "Amy", "poll": "Bob", "queue": "Amy"}
		for k, v := range want {
			if seen[k] != v {
				t.Errorf("%s by %q, want %q (all: %v)", k, seen[k], v, seen)
			}
		}
		if got := f.snapshot(t).GetNowPlaying().GetPoll().GetStartedByName(); got != "Bob" {
			t.Errorf("snapshot poll started by %q", got)
		}
	})
}

func TestBanEventsCarryTargetNames(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := namedCtrlRoom(t)
		n := f.mark()
		amy := auth.Principal{UserID: "amy"}
		for _, id := range []string{"cat", "dan"} {
			if e := f.ban("amy", userTarget(id), 0); e != nil {
				t.Fatal(e)
			}
		}
		bans := map[string]string{}
		for _, b := range f.snapshot(t).GetBans() {
			bans[b.GetTarget().GetUserId()] = b.GetTargetName()
		}
		for _, id := range []string{"cat", "dan"} {
			if _, e := f.r.Unban(context.Background(), amy, &kookboxv1.Unban{Target: userTarget(id)}); e != nil {
				t.Fatal(e)
			}
		}
		stateOf(t, f.r)

		banned, unbanned := map[string]string{}, map[string]string{}
		f.sub.mu.Lock()
		for _, ev := range f.sub.events[n:] {
			if b := ev.GetBanned().GetBan(); b != nil {
				banned[b.GetTarget().GetUserId()] = b.GetTargetName()
			}
			if u := ev.GetUnbanned(); u != nil {
				unbanned[u.GetTarget().GetUserId()] = u.GetTargetName()
			}
		}
		f.sub.mu.Unlock()
		want := map[string]string{"cat": "Cat", "dan": ""}
		for name, got := range map[string]map[string]string{"banned": banned, "unbanned": unbanned, "snapshot": bans} {
			if len(got) != len(want) || got["cat"] != want["cat"] || got["dan"] != want["dan"] {
				t.Errorf("%s target names %v, want %v", name, got, want)
			}
		}
	})
}

func TestMusicAddedGoesOnlyToClientsThatAsked(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := namedCtrlRoom(t)
		wants := &subscriber{user: "bob", music: true}
		join(t, f.r, wants, "", 0)
		seqOf := func() (seq uint64) {
			f.r.do(func() { seq = f.r.seq })
			return seq
		}
		before := seqOf()
		f.r.MusicAdded(&kookboxv1.MusicAdded{Tracks: 3, Album: "Parklife", Artist: "Blur"})
		if after := seqOf(); after != before {
			t.Errorf("seq moved %d -> %d", before, after)
		}
		wants.mu.Lock()
		got, wantsErr := wants.musicAdded, wants.modelErr
		wants.mu.Unlock()
		if wantsErr != nil || len(got) != 1 || got[0].GetAlbum() != "Parklife" || got[0].GetTracks() != 3 {
			t.Fatalf("got %v (%v)", got, wantsErr)
		}
		f.sub.mu.Lock()
		defer f.sub.mu.Unlock()
		if f.sub.modelErr != nil || len(f.sub.musicAdded) != 0 {
			t.Errorf("a subscriber that did not ask got %v (%v)", f.sub.musicAdded, f.sub.modelErr)
		}
	})
}
