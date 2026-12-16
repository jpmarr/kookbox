package room

import (
	"context"
	"fmt"
	"slices"
	"strings"
	"testing"
	"testing/synctest"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/rules"
)

type perms map[rules.Permission]bool

func (p perms) Allows(_ string, perm rules.Permission) bool { return perm == rules.Join || p[perm] }

func (p perms) Outranks(actor, target string) bool { return actor != target }

func (p perms) Role(string) (rules.Role, bool) { return rules.RoleListener, true }

func (p perms) Spectator(string) bool { return false }

var everything = perms{rules.RequestTrack: true, rules.RequestAlbum: true, rules.RequestLocked: true, rules.RequestConsecutiveArtistTracks: true}

// artistRoom starts a room whose track i+1 is by artist artists[i], with track 1 playing.
func artistRoom(t *testing.T, artists string, upcoming int, cfg Config) (*Room, *memStore, *subscriber) {
	t.Helper()
	store := newMemStore(len(artists), song)
	for i, a := range artists {
		store.setArtist(int64(a-'A')+1, int64(i+1))
	}
	p := &scriptedPlayer{}
	cfg.Store, cfg.Players, cfg.Upcoming = store, p.factory(), upcoming
	r, _ := startRoom(t, cfg)
	sub := &subscriber{}
	join(t, r, sub, "", 0)
	startCued(t, r, p)
	return r, store, sub
}

// queueOf renders upcoming as "rA5 fB2": kind, artist, track id.
func queueOf(t *testing.T, r *Room) string {
	t.Helper()
	var parts []string
	r.do(func() {
		for _, e := range r.upcoming {
			parts = append(parts, fmt.Sprintf("%c%c%d", e.Kind[0], 'A'+rune(e.Track.ArtistID)-1, e.Track.ID))
		}
	})
	return strings.Join(parts, " ")
}

func ask(r *Room, req *kookboxv1.Request) (*kookboxv1.RequestResult, *kookboxv1.Error) {
	return r.Request(context.Background(), auth.Principal{UserID: "dev:amy"}, req)
}

func trackReq(id int64) *kookboxv1.Request {
	return &kookboxv1.Request{Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: fmt.Sprint(id)}}}
}

func albumReq(id int64) *kookboxv1.Request {
	return &kookboxv1.Request{Target: &kookboxv1.Request_Album{Album: &kookboxv1.AlbumRef{Source: "local", Id: fmt.Sprint(id)}}}
}

func mustAsk(t *testing.T, r *Room, req *kookboxv1.Request) []string {
	t.Helper()
	res, e := ask(r, req)
	if e != nil {
		t.Fatalf("request %v: %v", req, e)
	}
	stateOf(t, r)
	return res.GetEntryIds()
}

func wantQueue(t *testing.T, r *Room, sub *subscriber, want string) {
	t.Helper()
	if got := queueOf(t, r); got != want {
		t.Fatalf("queue %q, want %q", got, want)
	}
	checkModel(t, r, sub)
}

func TestRequestRejectsPlayingAndRequestedTracks(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, sub := artistRoom(t, "ABCDEFGH", 3, Config{})
		if _, e := ask(r, trackReq(1)); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_CONFLICT || !strings.Contains(e.GetDetail(), "playing") {
			t.Fatalf("requesting the playing track: %v", e)
		}
		mustAsk(t, r, trackReq(7))
		if _, e := ask(r, trackReq(7)); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_CONFLICT || !strings.Contains(e.GetDetail(), "already requested") {
			t.Fatalf("requesting twice: %v", e)
		}
		wantQueue(t, r, sub, "rG7 fB2 fC3")
	})
}

func TestRequestReplacesFillerCopy(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, store, sub := artistRoom(t, "ABCDEFGH", 3, Config{})
		wantQueue(t, r, sub, "fB2 fC3 fD4")
		mustAsk(t, r, trackReq(3))
		wantQueue(t, r, sub, "rC3 fB2 fD4")
		var reasons []kookboxv1.QueueChangeReason
		sub.mu.Lock()
		for _, ev := range sub.events {
			if q := ev.GetQueueChanged(); q != nil {
				reasons = append(reasons, q.GetReason())
			}
		}
		sub.mu.Unlock()
		if !slices.Contains(reasons, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UPCOMING_REPLACED_WITH_REQUEST) {
			t.Fatalf("no replacement event in %v", reasons)
		}
		store.mu.Lock()
		reserved, drawn := store.reserve[3], store.drawn[3]
		store.mu.Unlock()
		if reserved != 0 || drawn {
			t.Fatalf("replaced filler: reserved=%d drawn=%v", reserved, drawn)
		}
	})
}

func TestRequestPushesSameArtistPastAFiller(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, sub := artistRoom(t, "ABCDAAGH", 3, Config{})
		mustAsk(t, r, trackReq(5))
		wantQueue(t, r, sub, "rA5 fB2 fC3")
		mustAsk(t, r, trackReq(6))
		wantQueue(t, r, sub, "rA5 fB2 rA6")
		mustAsk(t, r, trackReq(8))
		wantQueue(t, r, sub, "rA5 fB2 rA6 rH8")
	})
}

func TestRequestAfterPlayingSameArtist(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, sub := artistRoom(t, "ABCDAFGH", 3, Config{})
		r.do(func() { r.head.Kind = Request })
		mustAsk(t, r, trackReq(5))
		wantQueue(t, r, sub, "fB2 rA5 fC3")
	})
}

func TestRequestDrawsSeparator(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, sub := artistRoom(t, "XACDAAGH", 1, Config{})
		mustAsk(t, r, trackReq(5))
		wantQueue(t, r, sub, "rA5")
		mustAsk(t, r, trackReq(6))
		wantQueue(t, r, sub, "rA5 fC3 rA6")

		mustAsk(t, r, trackReq(3))
		wantQueue(t, r, sub, "rA5 fD4 rA6 rC3")
	})
}

func TestRequestConsecutiveArtistBypass(t *testing.T) {
	for name, cfg := range map[string]Config{
		"permission":  {Permissions: everything},
		"room option": {AllowConsecutiveArtists: true},
	} {
		t.Run(name, func(t *testing.T) {
			synctest.Test(t, func(t *testing.T) {
				r, _, sub := artistRoom(t, "ABCDAAGH", 3, cfg)
				mustAsk(t, r, trackReq(5))
				mustAsk(t, r, trackReq(6))
				wantQueue(t, r, sub, "rA5 rA6 fB2")
			})
		})
	}
}

func TestRequestSingleArtistLibraryRelaxesRule(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, store, sub := artistRoom(t, "AAAAA", 1, Config{})
		store.mu.Lock()
		cycle := store.cycle
		store.mu.Unlock()
		mustAsk(t, r, trackReq(3))
		mustAsk(t, r, trackReq(4))
		wantQueue(t, r, sub, "rA3 rA4")
		store.mu.Lock()
		defer store.mu.Unlock()
		if store.cycle != cycle {
			t.Fatalf("separator draw rolled the cycle %d -> %d", cycle, store.cycle)
		}
	})
}

func TestRequestLocked(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		locked := trackReq(5)
		locked.Locked = true
		r, _, _ := artistRoom(t, "ABCDEFGH", 3, Config{})
		if _, e := ask(r, locked); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_DENIED {
			t.Fatalf("listener locked request: %v", e)
		}
		r2, _, _ := artistRoom(t, "ABCDEFGH", 3, Config{Permissions: everything})
		mustAsk(t, r2, locked)
		r2.do(func() {
			if !r2.upcoming[0].Locked {
				t.Error("request was not locked")
			}
		})
	})
}

func TestRequestPermissionsDenied(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _ := artistRoom(t, "ABCDEFGH", 3, Config{Permissions: perms{}})
		for _, req := range []*kookboxv1.Request{trackReq(5), albumReq(1)} {
			if _, e := ask(r, req); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_DENIED {
				t.Errorf("%v: %v", req, e)
			}
		}
	})
}

func TestRequestAlbum(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, store, sub := artistRoom(t, "ABCDEAAAAJ", 3, Config{})
		store.setAlbum(9, 6, 7, 8, 9)
		store.setAlbum(4, 3)
		mustAsk(t, r, trackReq(7))
		ids := mustAsk(t, r, albumReq(9))
		if len(ids) != 3 {
			t.Fatalf("album entry ids %v, want 3", ids)
		}
		wantQueue(t, r, sub, "rA7 rA6 rA8 rA9")

		if _, e := ask(r, albumReq(9)); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_CONFLICT {
			t.Fatalf("album again: %v", e)
		}
		if _, e := ask(r, albumReq(99)); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
			t.Fatalf("unknown album: %v", e)
		}
		mustAsk(t, r, albumReq(4))
		wantQueue(t, r, sub, "rA7 rA6 rA8 rA9 rC3")
	})
}

func TestRequestAlbumSkipsTracksRemovedMidRequest(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, store, sub := artistRoom(t, "ABCDEFGH", 3, Config{})
		store.setAlbum(9, 6, 7, 8)
		store.onAlbum = func() { store.removed[7] = true }
		ids := mustAsk(t, r, albumReq(9))
		if len(ids) != 2 {
			t.Fatalf("entry ids %v, want 2", ids)
		}
		wantQueue(t, r, sub, "rF6 rH8 fB2")
	})
}

func TestQueueDrainsBackToLengthAfterBigAlbum(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		p := &scriptedPlayer{}
		store := newMemStore(12, song)
		store.setAlbum(9, 5, 6, 7, 8, 9)
		r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: 3})
		sub := &subscriber{}
		join(t, r, sub, "", 0)
		startCued(t, r, p)
		mustAsk(t, r, albumReq(9))
		if got := queueOf(t, r); got != "r@5 r@6 r@7 r@8 r@9" {
			t.Fatalf("queue %q", got)
		}
		for range 5 {
			startCued(t, r, p)
		}
		if st := stateOf(t, r); len(st.upcoming) != 3 || slices.Contains(st.kinds, Request) {
			t.Fatalf("upcoming %v %v", st.upcoming, st.kinds)
		}
		checkModel(t, r, sub)
	})
}

func TestRequestingTheCuedFillerKeepsItsEntry(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, store, sub := scripted(t, 8, 3)
		startCued(t, r, p)
		cued := p.lastCue()
		var track int64
		r.do(func() { track = r.upcoming[0].Track.ID })
		ids := mustAsk(t, r, trackReq(track))
		if ids[0] != cued || p.lastCue() != cued {
			t.Fatalf("request entry %s, cue %s; want the cued entry %s", ids[0], p.lastCue(), cued)
		}
		p.send(PlayerEvent{Kind: Started, EntryID: cued, OnStream: true})
		if st := stateOf(t, r); st.head != cued || p.skips != 0 {
			t.Fatalf("head %s skips %d after the cued request started", st.head, p.skips)
		}
		store.mu.Lock()
		reserved := store.reserve[track]
		store.mu.Unlock()
		if reserved != 0 {
			t.Fatalf("requested track still reserved by entry %d", reserved)
		}
		checkModel(t, r, sub)
	})
}

func TestRequestingTheSeparatorMovesATrailingFiller(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, sub := artistRoom(t, "XBCAA", 4, Config{})
		mustAsk(t, r, trackReq(4))
		mustAsk(t, r, trackReq(5))
		wantQueue(t, r, sub, "rA4 fB2 rA5 fC3")
		mustAsk(t, r, trackReq(2))
		wantQueue(t, r, sub, "rA4 fC3 rA5 rB2")
	})
}
