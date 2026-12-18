package room

import (
	"context"
	"sync"
	"testing"
	"testing/synctest"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/rules"
)

type mutablePerms struct {
	mu         sync.Mutex
	u          userPerms
	spectators map[string]bool
}

func (m *mutablePerms) Spectator(user string) bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.spectators[user]
}

func (m *mutablePerms) Allows(user string, p rules.Permission) bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.u.Allows(user, p)
}

func (m *mutablePerms) Outranks(actor, target string) bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.u.Outranks(actor, target)
}

func (m *mutablePerms) Role(user string) (rules.Role, bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.u.Role(user)
}

func (m *mutablePerms) set(user string, p rules.Permission, v bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.u[user][p] = v
}

type namedSub struct {
	subscriber
	user string
}

func (s *namedSub) Principal() auth.Principal { return auth.Principal{UserID: s.user} }

func TestJoinNeedsMembership(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, nil)
		outsider := &namedSub{user: "eve"}
		f.r.Join(outsider, "", 0)
		stateOf(t, f.r)
		outsider.mu.Lock()
		defer outsider.mu.Unlock()
		if code(outsider.err) != denied || outsider.result != nil || len(outsider.events) != 0 {
			t.Fatalf("outsider joined: %v %v", outsider.result, outsider.err)
		}
		member := &namedSub{user: "amy"}
		f.r.Join(member, "", 0)
		stateOf(t, f.r)
		if member.err != nil || member.result == nil {
			t.Fatalf("member refused: %v", member.err)
		}
	})
}

func TestPermissionLostInTheMailboxIsDenied(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		perms := &mutablePerms{u: userPerms{"amy": {rules.Volume: true, rules.Transport: true, rules.Skip: true, rules.RequestTrack: true, rules.ManageRoom: true}}}
		f := &pollFixture{store: newMemStore(8, song), p: &scriptedPlayer{}, sub: &subscriber{}}
		f.r, f.cancel = startRoom(t, Config{Store: f.store, Players: f.p.factory(), Upcoming: 3, Permissions: perms})
		join(t, f.r, f.sub, "", 0)
		f.head = startCued(t, f.r, f.p)
		amy := auth.Principal{UserID: "amy"}

		release := make(chan struct{})
		go f.r.do(func() { <-release })
		synctest.Wait()
		results := make(chan *kookboxv1.Error, 5)
		go func() {
			_, e := f.r.SetVolume(context.Background(), amy, &kookboxv1.SetVolume{Volume: 10})
			results <- e
		}()
		go func() {
			_, e := f.r.SetTransport(context.Background(), amy, &kookboxv1.SetTransport{Paused: true})
			results <- e
		}()
		go func() { results <- f.skip("amy", f.head) }()
		go func() { results <- f.requestAs("amy", 7) }()
		go func() {
			_, e := f.r.ListRoomEvents(context.Background(), amy, &kookboxv1.ListRoomEvents{})
			results <- e
		}()
		synctest.Wait()
		for _, p := range []rules.Permission{rules.Volume, rules.Transport, rules.Skip, rules.RequestTrack, rules.ManageRoom} {
			perms.set("amy", p, false)
		}
		close(release)
		for range 5 {
			if e := <-results; code(e) != denied {
				t.Errorf("queued command after demotion: %v", e)
			}
		}
	})
}

func TestCannotBanOutranking(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		perms := userPerms{
			"amy": {rules.BanUser: true},
			"zed": {rules.BanUser: true, rules.ManageRoom: true},
		}
		f := &pollFixture{store: newMemStore(8, song), p: &scriptedPlayer{}, sub: &subscriber{}}
		f.r, f.cancel = startRoom(t, Config{Store: f.store, Players: f.p.factory(), Upcoming: 3, Permissions: perms})
		join(t, f.r, f.sub, "", 0)
		if e := f.ban("amy", userTarget("zed"), 0); code(e) != denied {
			t.Fatalf("amy banned the owner: %v", e)
		}
		if e := f.ban("zed", userTarget("amy"), 0); e != nil {
			t.Fatalf("owner banned amy: %v", e)
		}
	})
}

func TestVotingNeedsMembership(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		perms := &mutablePerms{u: userPerms{"amy": {rules.Vote: true}, "bob": {}}}
		f := &pollFixture{store: newMemStore(8, song), p: &scriptedPlayer{}, sub: &subscriber{}}
		f.r, f.cancel = startRoom(t, Config{Store: f.store, Players: f.p.factory(), Upcoming: 3, Permissions: perms})
		join(t, f.r, f.sub, "", 0)
		f.head = startCued(t, f.r, f.p)
		f.mustVote(t, "amy", f.head, kookboxv1.VoteChoice_VOTE_CHOICE_SKIP)
		if _, e := f.vote("eve", f.head, kookboxv1.VoteChoice_VOTE_CHOICE_KEEP); code(e) != denied {
			t.Fatalf("non-member voted: %v", e)
		}
		f.mustVote(t, "bob", f.head, kookboxv1.VoteChoice_VOTE_CHOICE_KEEP)
	})
}

func TestSpectatorsCannotVote(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		perms := &mutablePerms{u: userPerms{"amy": {rules.Vote: true}, "kio": {rules.Vote: true}}, spectators: map[string]bool{"kio": true}}
		f := &pollFixture{store: newMemStore(8, song), p: &scriptedPlayer{}, sub: &subscriber{}}
		f.r, f.cancel = startRoom(t, Config{Store: f.store, Players: f.p.factory(), Upcoming: 3, Permissions: perms})
		join(t, f.r, f.sub, "", 0)
		f.head = startCued(t, f.r, f.p)
		f.mustVote(t, "amy", f.head, kookboxv1.VoteChoice_VOTE_CHOICE_SKIP)
		for _, c := range []kookboxv1.VoteChoice{kookboxv1.VoteChoice_VOTE_CHOICE_KEEP, kookboxv1.VoteChoice_VOTE_CHOICE_SKIP} {
			if _, e := f.vote("kio", f.head, c); code(e) != denied {
				t.Fatalf("spectator voted %v: %v", c, e)
			}
		}
	})
}
