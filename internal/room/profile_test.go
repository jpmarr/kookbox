package room

import (
	"context"
	"slices"
	"testing"
	"testing/synctest"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/rules"
)

type profileFixture struct {
	r       *Room
	p       *scriptedPlayer
	perms   *mutablePerms
	sub     *subscriber
	avatars map[string]string
}

func profileRoom(t *testing.T) *profileFixture {
	t.Helper()
	listener := perms{rules.RequestTrack: true, rules.Vote: true}
	f := &profileFixture{
		p:       &scriptedPlayer{},
		perms:   &mutablePerms{u: userPerms{"amy": listener, "bob": listener}},
		sub:     &subscriber{},
		avatars: map[string]string{"amy": "star:teal", "bob": "bolt:amber"},
	}
	f.r, _ = startRoom(t, Config{Store: newMemStore(6, song), Players: f.p.factory(), Upcoming: 2, Permissions: f.perms,
		Names:   func(id string) string { return map[string]string{"amy": "Amy", "bob": "Bob"}[id] },
		Avatars: func(id string) string { return f.avatars[id] }})
	join(t, f.r, f.sub, "", 0)
	return f
}

func (f *profileFixture) request(t *testing.T, by, track, to string) string {
	t.Helper()
	res, e := f.r.Request(context.Background(), auth.Principal{UserID: by}, requestFor(track, to, "hi"))
	if e != nil {
		t.Fatal(e)
	}
	return res.GetEntryIds()[0]
}

func (f *profileFixture) profileUpdates(t *testing.T, from int) []*kookboxv1.QueueEntry {
	t.Helper()
	stateOf(t, f.r)
	f.sub.mu.Lock()
	defer f.sub.mu.Unlock()
	if f.sub.modelErr != nil {
		t.Fatal(f.sub.modelErr)
	}
	var out []*kookboxv1.QueueEntry
	for _, ev := range f.sub.events[from:] {
		for _, op := range ev.GetQueueChanged().GetOps() {
			if u := op.GetUpdate(); u != nil {
				out = append(out, u.GetEntry())
			}
		}
	}
	return out
}

func (f *profileFixture) setAvatar(user, avatar string) {
	f.r.do(func() { f.avatars[user] = avatar })
}

func (f *profileFixture) seen() int {
	f.sub.mu.Lock()
	defer f.sub.mu.Unlock()
	return len(f.sub.events)
}

func ids(es []*kookboxv1.QueueEntry) []string {
	out := make([]string, 0, len(es))
	for _, e := range es {
		out = append(out, e.GetId())
	}
	return out
}

func TestRenderCarriesAvatars(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := profileRoom(t)
		id := f.request(t, "amy", "5", "bob")
		var got *kookboxv1.QueueEntry
		f.r.do(func() { got = f.r.render(f.r.entry(id)) })
		if got.GetRequestedByAvatar() != "star:teal" || got.GetDedicatedToAvatar() != "bolt:amber" {
			t.Fatalf("entry %v, want both avatars", got)
		}
		f.setAvatar("amy", "")
		f.r.do(func() { got = f.r.render(f.r.entry(id)) })
		if got.RequestedByAvatar != nil {
			t.Fatalf("cleared avatar still sent: %v", got)
		}
	})
}

func TestProfileChangeRefreshesTheUsersEntries(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := profileRoom(t)
		head := startCued(t, f.r, f.p)
		mine := f.request(t, "amy", "5", "")
		forAmy := f.request(t, "bob", "6", "amy")
		from := f.seen()

		f.setAvatar("amy", "mic:pink")
		f.r.ProfileChanged("amy")
		got := f.profileUpdates(t, from)
		if !slices.Equal(ids(got), []string{mine, forAmy}) {
			t.Fatalf("updated %v, want %s and %s (not the filler %s)", ids(got), mine, forAmy, head)
		}
		if got[0].GetRequestedByAvatar() != "mic:pink" || got[1].GetDedicatedToAvatar() != "mic:pink" {
			t.Fatalf("updates %v", got)
		}

		from = f.seen()
		f.r.ProfileChanged("eve")
		if got := f.profileUpdates(t, from); len(got) != 0 {
			t.Fatalf("a user with no entries refreshed %v", ids(got))
		}
	})
}

func TestProfileChangeReachesExMembersEntries(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := profileRoom(t)
		startCued(t, f.r, f.p)
		mine := f.request(t, "amy", "5", "")
		f.perms.mu.Lock()
		delete(f.perms.u, "amy")
		f.perms.mu.Unlock()
		from := f.seen()
		f.setAvatar("amy", "mic:pink")
		f.r.ProfileChanged("amy")
		if got := f.profileUpdates(t, from); !slices.Equal(ids(got), []string{mine}) {
			t.Fatalf("updated %v, want %s", ids(got), mine)
		}
	})
}

func TestProfileChangeRefreshesTheEndedTrackDuringGrace(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := profileRoom(t)
		filler := startCued(t, f.r, f.p)
		mine := f.request(t, "amy", "5", "")
		f.p.send(PlayerEvent{Kind: Ended, EntryID: filler})
		stateOf(t, f.r)
		if got := startCued(t, f.r, f.p); got != mine {
			t.Fatalf("playing %s, want the request %s", got, mine)
		}
		f.p.send(PlayerEvent{Kind: Ended, EntryID: mine})
		from := f.seen()
		f.setAvatar("amy", "mic:pink")
		f.r.ProfileChanged("amy")
		if got := f.profileUpdates(t, from); !slices.Equal(ids(got), []string{mine}) {
			t.Fatalf("updated %v, want the ended %s", ids(got), mine)
		}
	})
}

func TestProfileChangeKeepsTheRunningPoll(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := profileRoom(t)
		startCued(t, f.r, f.p)
		mine := f.request(t, "amy", "5", "")
		vote := &kookboxv1.Vote{EntryId: mine, Choice: kookboxv1.VoteChoice_VOTE_CHOICE_SKIP}
		if _, e := f.r.Vote(context.Background(), auth.Principal{UserID: "bob"}, vote); e != nil {
			t.Fatal(e)
		}
		from := f.seen()
		f.r.ProfileChanged("amy")
		got := f.profileUpdates(t, from)
		if len(got) != 1 || !slices.Equal(got[0].GetPoll().GetSkipUserIds(), []string{"bob"}) {
			t.Fatalf("update dropped the poll: %v", got)
		}
	})
}
