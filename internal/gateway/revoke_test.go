package gateway

import (
	"net/http"
	"sync"
	"testing"

	"github.com/coder/websocket"

	"github.com/jpmarr/kookbox/internal/auth"
)

type fakeRevocations struct {
	mu       sync.Mutex
	fns      []func(auth.Revocation)
	inactive map[string]bool
}

func (f *fakeRevocations) OnRevoke(fn func(auth.Revocation)) func() {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.fns = append(f.fns, fn)
	return func() {}
}

func (f *fakeRevocations) DeviceActive(id string) bool {
	f.mu.Lock()
	defer f.mu.Unlock()
	return !f.inactive[id]
}

func (f *fakeRevocations) revoke(rv auth.Revocation) {
	f.mu.Lock()
	fns := f.fns
	if rv.DeviceID != "" {
		f.inactive[rv.DeviceID] = true
	}
	f.mu.Unlock()
	for _, fn := range fns {
		fn(rv)
	}
}

func joined(t *testing.T, url string) *client {
	t.Helper()
	c := mustDial(t, url)
	c.join("j", "r1", "", 0)
	if res := c.result(); res.GetJoinRoom() == nil {
		t.Fatalf("join: %v", res)
	}
	c.event()
	return c
}

func TestRevokedDeviceIsClosedWith4003(t *testing.T) {
	revs := &fakeRevocations{inactive: map[string]bool{}}
	_, url := newServer(t, Config{Hub: fakeHub{"r1": newFakeRoom("r1")}, Revocations: revs})
	a := joined(t, url+"?user=amy&device=d1")
	b := joined(t, url+"?user=amy&device=d1")
	other := joined(t, url+"?user=amy&device=d2")

	revs.revoke(auth.Revocation{DeviceID: "d1", UserID: "amy"})
	for _, c := range []*client{a, b} {
		if code := c.closeStatus(); code != closeRevoked {
			t.Fatalf("close status %d, want %d", code, closeRevoked)
		}
	}
	other.join("j2", "r1", "", 0)
	if res := other.result(); res.GetJoinRoom() == nil {
		t.Fatalf("other device was closed: %v", res)
	}
}

func TestDeviceRevokedBeforeRegisterIsClosed(t *testing.T) {
	revs := &fakeRevocations{inactive: map[string]bool{"gone": true}}
	_, url := newServer(t, Config{Hub: fakeHub{"r1": newFakeRoom("r1")}, Revocations: revs})
	c := mustDial(t, url+"?user=amy&device=gone")
	if code := c.closeStatus(); code != closeRevoked {
		t.Fatalf("close status %d, want %d", code, closeRevoked)
	}
}

func TestLostAccessClosesUserWith4004(t *testing.T) {
	revs := &fakeRevocations{inactive: map[string]bool{}}
	_, url := newServer(t, Config{Hub: fakeHub{"r1": newFakeRoom("r1")}, Revocations: revs})
	amy := joined(t, url+"?user=amy&device=d1")
	bob := joined(t, url+"?user=bob&device=d2")
	revs.revoke(auth.Revocation{UserID: "amy", RoomID: 2, Room: "r2"})
	amy.join("j2", "r1", "", 0)
	if res := amy.result(); res.GetJoinRoom() == nil {
		t.Fatalf("a revocation for another room closed amy: %v", res)
	}
	revs.revoke(auth.Revocation{UserID: "amy", RoomID: 1, Room: "r1"})
	if code := amy.closeStatus(); code != closeAccess {
		t.Fatalf("close status %d, want %d", code, closeAccess)
	}
	bob.join("j2", "r1", "", 0)
	if res := bob.result(); res.GetJoinRoom() == nil {
		t.Fatalf("bob was closed: %v", res)
	}
}

func TestRateLimitedUpgradeIs429(t *testing.T) {
	_, url := newServer(t, Config{Hub: fakeHub{}})
	_, resp, err := websocket.Dial(t.Context(), url+"?user=flood", nil)
	if resp != nil {
		_ = resp.Body.Close()
	}
	if err == nil || resp == nil || resp.StatusCode != http.StatusTooManyRequests {
		t.Fatalf("err=%v resp=%v", err, resp)
	}
}

type pendingRoom struct {
	*fakeRoom
	started chan Subscription
}

func (p pendingRoom) Join(sub Subscription, _ string, _ uint64) { p.started <- sub }

type pendingHub struct{ room pendingRoom }

func (h pendingHub) Room(string) (Room, error) { return h.room, nil }

func TestLostAccessDuringJoinClosesWith4004(t *testing.T) {
	revs := &fakeRevocations{inactive: map[string]bool{}}
	room := pendingRoom{newFakeRoom("r1"), make(chan Subscription, 1)}
	_, url := newServer(t, Config{Hub: pendingHub{room}, Revocations: revs})
	amy := mustDial(t, url+"?user=amy&device=d1")
	amy.join("j1", "r1", "", 0)
	sub := <-room.started
	revs.revoke(auth.Revocation{UserID: "amy", RoomID: 1, Room: "r1"})
	if code := amy.closeStatus(); code != closeAccess {
		t.Fatalf("close status %d, want %d", code, closeAccess)
	}
	sub.Joined(nil, nil)
}
