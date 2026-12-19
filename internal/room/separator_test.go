package room

import (
	"context"
	"maps"
	"slices"
	"strings"
	"testing"
	"testing/synctest"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/rules"
)

var dropPerms = perms{rules.RequestTrack: true, rules.Skip: true, rules.Vote: true, rules.BanTrack: true}

// separatedRoom queues "rA4 fB2 rA5 fC3": fB2 alone keeps the two A requests apart.
func separatedRoom(t *testing.T, artists string, cfg Config) (*Room, *memStore, *scriptedPlayer, *subscriber) {
	t.Helper()
	store := newMemStore(len(artists), song)
	for i, a := range artists {
		store.setArtist(int64(a-'A')+1, int64(i+1))
	}
	p := &scriptedPlayer{}
	cfg.Store, cfg.Players, cfg.Upcoming, cfg.Permissions = store, p.factory(), 4, dropPerms
	r, _ := startRoom(t, cfg)
	sub := &subscriber{}
	join(t, r, sub, "", 0)
	startCued(t, r, p)
	mustAsk(t, r, trackReq(4))
	mustAsk(t, r, trackReq(5))
	wantQueue(t, r, sub, "rA4 fB2 rA5 fC3")
	return r, store, p, sub
}

func entryOf(t *testing.T, r *Room, trackID int64) string {
	t.Helper()
	var key string
	r.do(func() {
		for _, e := range r.upcoming {
			if e.Track.ID == trackID {
				key = e.key()
			}
		}
	})
	if key == "" {
		t.Fatalf("track %d not queued", trackID)
	}
	return key
}

func lastQueueOps(sub *subscriber, reason kookboxv1.QueueChangeReason) []*kookboxv1.QueueOp {
	sub.mu.Lock()
	defer sub.mu.Unlock()
	for _, ev := range slices.Backward(sub.events) {
		if q := ev.GetQueueChanged(); q != nil && q.GetReason() == reason {
			return q.GetOps()
		}
	}
	return nil
}

func wantOps(t *testing.T, sub *subscriber, reason kookboxv1.QueueChangeReason, want string) {
	t.Helper()
	var got []string
	for _, op := range lastQueueOps(sub, reason) {
		switch {
		case op.GetInsert() != nil:
			got = append(got, "insert")
		case op.GetRemove() != nil:
			got = append(got, "remove")
		case op.GetMove() != nil:
			got = append(got, "move")
		case op.GetUpdate() != nil:
			got = append(got, "update")
		}
	}
	if s := strings.Join(got, " "); s != want {
		t.Fatalf("%v ops %q, want %q", reason, s, want)
	}
}

func TestSkippedSeparatorIsReplaced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := separatedRoom(t, "XBCAADE", Config{})
		if _, e := r.Skip(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.Skip{EntryId: entryOf(t, r, 2)}); e != nil {
			t.Fatal(e)
		}
		wantQueue(t, r, sub, "rA4 fD6 rA5 fC3")
		wantOps(t, sub, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UPCOMING_TRACK_SKIPPED, "remove insert")
	})
}

func TestVotedOffSeparatorIsReplaced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := separatedRoom(t, "XBCAADE", Config{})
		if _, e := r.Vote(context.Background(), auth.Principal{UserID: "cat"}, &kookboxv1.Vote{EntryId: entryOf(t, r, 2), Choice: skip}); e != nil {
			t.Fatal(e)
		}
		time.Sleep(time.Minute)
		synctest.Wait()
		wantQueue(t, r, sub, "rA4 fD6 rA5 fC3")
		wantOps(t, sub, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UPCOMING_TRACK_VOTED, "remove insert")
	})
}

func TestFailedSeparatorIsReplaced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, p, sub := separatedRoom(t, "XBCAADE", Config{})
		p.send(PlayerEvent{Kind: Failed, EntryID: entryOf(t, r, 2)})
		wantQueue(t, r, sub, "rA4 fD6 rA5 fC3")
		wantOps(t, sub, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_ERRORED, "remove insert")
	})
}

func TestSeparatorRemovedFromLibraryIsReplaced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, store, _, sub := separatedRoom(t, "XBCAADE", Config{})
		store.remove(2)
		r.LibraryChanged()
		wantQueue(t, r, sub, "rA4 fD6 rA5 fC3")
		wantOps(t, sub, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UNSPECIFIED, "remove insert")
	})
}

func TestBannedSeparatorIsReplaced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := separatedRoom(t, "XBCAADE", Config{})
		if _, e := r.Ban(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.Ban{Target: trackTarget(2)}); e != nil {
			t.Fatal(e)
		}
		wantQueue(t, r, sub, "rA4 fD6 rA5 fC3")
		wantOps(t, sub, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_BANNED, "remove insert")
	})
}

func TestSkippedSeparatorWithNothingToDrawMovesATrailingFiller(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := separatedRoom(t, "XBCAA", Config{})
		if _, e := r.Skip(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.Skip{EntryId: entryOf(t, r, 2)}); e != nil {
			t.Fatal(e)
		}
		if got := queueOf(t, r); got[:11] != "rA4 fC3 rA5" {
			t.Fatalf("queue %q, want the trailing fC3 moved between the A requests", got)
		}
		checkModel(t, r, sub)
		wantOps(t, sub, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UPCOMING_TRACK_SKIPPED, "remove move")
	})
}

func TestSkippedSeparatorWithConsecutiveArtistsAllowed(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := separatedRoom(t, "XBCAADE", Config{})
		r.do(func() { r.cfg.AllowConsecutiveArtists = true })
		if _, e := r.Skip(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.Skip{EntryId: entryOf(t, r, 2)}); e != nil {
			t.Fatal(e)
		}
		wantQueue(t, r, sub, "rA4 rA5 fC3 fD6")
		wantOps(t, sub, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UPCOMING_TRACK_SKIPPED, "remove")
	})
}

func TestSkippedPlainFillerIsNotReplacedInPlace(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := separatedRoom(t, "XBCAADE", Config{})
		if _, e := r.Skip(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.Skip{EntryId: entryOf(t, r, 3)}); e != nil {
			t.Fatal(e)
		}
		wantQueue(t, r, sub, "rA4 fB2 rA5 fD6")
		wantOps(t, sub, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UPCOMING_TRACK_SKIPPED, "remove")
	})
}

func TestSeparatorDroppedWithTheRequestAfterItIsNotReplaced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, store, _, sub := separatedRoom(t, "XBCAADE", Config{})
		store.remove(2)
		store.remove(5)
		r.LibraryChanged()
		wantQueue(t, r, sub, "rA4 fC3 fD6 fE7")
		wantOps(t, sub, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UNSPECIFIED, "remove remove")
	})
}

func TestLibraryDropsTwoSeparators(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, store, _, sub := separatedRoom(t, "XBCAADDEFG", Config{})
		r.do(func() { r.cfg.Upcoming = 9 })
		mustAsk(t, r, trackReq(6))
		mustAsk(t, r, trackReq(7))
		before := queueOf(t, r)
		store.remove(2)
		store.remove(3)
		r.LibraryChanged()
		checkModel(t, r, sub)
		var up []*Entry
		r.do(func() { up = slices.Clone(r.upcoming) })
		for i := 1; i < len(up); i++ {
			a, b := up[i-1], up[i]
			if a.Kind == Request && b.Kind == Request && a.Track.ArtistID == b.Track.ArtistID {
				t.Fatalf("queue %q (was %q): same-artist requests adjacent", queueOf(t, r), before)
			}
		}
	})
}

func headOf(t *testing.T, r *Room) string {
	t.Helper()
	return stateOf(t, r).head
}

func TestSeparatorFailingAfterTheRequestEndedIsReplaced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, p, sub := separatedRoom(t, "XBCAADE", Config{})
		p.send(PlayerEvent{Kind: Ended, EntryID: headOf(t, r)})
		p.send(PlayerEvent{Kind: Started, EntryID: entryOf(t, r, 4)})
		wantQueue(t, r, sub, "fB2 rA5 fC3 fD6")
		p.send(PlayerEvent{Kind: Ended, EntryID: headOf(t, r)})
		p.send(PlayerEvent{Kind: Failed, EntryID: entryOf(t, r, 2)})
		time.Sleep(2 * DefaultEndGrace)
		synctest.Wait()
		wantQueue(t, r, sub, "fE7 rA5 fC3 fD6")
		wantOps(t, sub, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_ERRORED, "remove insert")
	})
}

func TestRequestAfterTheRequestEndedIsSeparated(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, p, sub := separatedRoom(t, "XBCAADEA", Config{})
		p.send(PlayerEvent{Kind: Ended, EntryID: headOf(t, r)})
		p.send(PlayerEvent{Kind: Started, EntryID: entryOf(t, r, 4)})
		if _, e := r.Skip(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.Skip{EntryId: entryOf(t, r, 5)}); e != nil {
			t.Fatal(e)
		}
		p.send(PlayerEvent{Kind: Ended, EntryID: headOf(t, r)})
		mustAsk(t, r, trackReq(8))
		if got := queueOf(t, r); !strings.HasPrefix(got, "fB2 rA8 ") {
			t.Fatalf("queue %q, want the A request after a filler", got)
		}
		mustAsk(t, r, trackReq(4))
		if got := queueOf(t, r); !strings.HasPrefix(got, "fB2 rA8 fC3 rA4") {
			t.Fatalf("queue %q, want the just-ended track requested again", got)
		}
		time.Sleep(2 * DefaultEndGrace)
		synctest.Wait()
		checkModel(t, r, sub)
	})
}

func TestStaleCuePromotionOfASeparatorIsReplaced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, p, sub := separatedRoom(t, "XBCAADE", Config{})
		p.send(PlayerEvent{Kind: Ended, EntryID: headOf(t, r)})
		p.send(PlayerEvent{Kind: Started, EntryID: entryOf(t, r, 2)})
		wantQueue(t, r, sub, "rA4 fD6 rA5 fC3")
		wantOps(t, sub, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_PLAYING_CHANGED, "remove insert")
	})
}

func TestStaleCuePromotionOfARequestSeparatesTheQueueFront(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, p, sub := separatedRoom(t, "XBCAADE", Config{})
		p.send(PlayerEvent{Kind: Ended, EntryID: headOf(t, r)})
		p.send(PlayerEvent{Kind: Started, EntryID: entryOf(t, r, 5)})
		wantQueue(t, r, sub, "fD6 rA4 fB2 fC3")
	})
}

func TestRecoveryPromotionOfASeparatorIsReplaced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, store, p, sub := separatedRoom(t, "XBCAADE", Config{})
		p.send(PlayerEvent{Kind: Ended, EntryID: headOf(t, r)})
		stateOf(t, r)
		failNextCommit(store)
		p.send(PlayerEvent{Kind: Started, EntryID: entryOf(t, r, 2)})
		stateOf(t, r)
		if got := queueOf(t, r); !strings.HasPrefix(got, "rA4 f") || strings.HasPrefix(got, "rA4 rA5") {
			t.Fatalf("queue %q after recovery, want rA4 separated from rA5", got)
		}
		checkModel(t, r, sub)
	})
}

// storedRoom starts a room on a stored queue such as "f1 r4 f2", head first, track i+1 by artists[i].
func storedRoom(t *testing.T, artists, queue string, prep func(*memStore)) (*Room, *memStore, *scriptedPlayer, *subscriber) {
	t.Helper()
	return storedRoomOf(t, artists, queue, 4, prep)
}

func storedRoomOf(t *testing.T, artists, queue string, upcoming int, prep func(*memStore)) (*Room, *memStore, *scriptedPlayer, *subscriber) {
	t.Helper()
	store := newMemStore(len(artists), song)
	for i, a := range artists {
		store.setArtist(int64(a-'A')+1, int64(i+1))
	}
	var order []*Entry
	for _, s := range strings.Fields(queue) {
		e := &Entry{Track: store.tracks[int64(s[1]-'0')], Kind: Filler}
		if s[0] == 'r' {
			e.Kind, e.RequestedBy = Request, "dev:amy"
		}
		order = append(order, e)
	}
	if err := store.Commit(t.Context(), 1, Change{Order: order}, time.Now()); err != nil {
		t.Fatal(err)
	}
	prep(store)
	p := &scriptedPlayer{}
	r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: upcoming, Permissions: dropPerms})
	sub := &subscriber{}
	join(t, r, sub, "", 0)
	return r, store, p, sub
}

func TestRequestSeparatorDrawIsNotStarvedByAFilledGap(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := storedRoom(t, "ABABCBX", "f7 r1 f2 r3 r4", func(*memStore) {})
		mustAsk(t, r, trackReq(2))
		wantQueue(t, r, sub, "rA1 fB6 rA3 rB4 fC5 rB2")
	})
}

func TestRequestSeparatorTakesAQueuedFillerForTheGap(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := storedRoomOf(t, "ABABCBX", "f7 r1 f2 r3 r4 f6", 5, func(*memStore) {})
		wantQueue(t, r, sub, "rA1 fB2 rA3 rB4 fB6")
		mustAsk(t, r, trackReq(2))
		wantQueue(t, r, sub, "rA1 fB6 rA3 rB4 fC5 rB2")
	})
}

func TestRequestSeparatorReclaimsASpareMovedIntoAGap(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := storedRoomOf(t, "ABABCBX", "f7 r1 f2 r3 r4 f5 f6", 6, func(*memStore) {})
		wantQueue(t, r, sub, "rA1 fB2 rA3 rB4 fC5 fB6")
		mustAsk(t, r, trackReq(2))
		wantQueue(t, r, sub, "rA1 fB6 rA3 rB4 fC5 rB2")
		wantOps(t, sub, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UPCOMING_REPLACED_WITH_REQUEST, "remove move")
		wantOps(t, sub, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_REQUESTED, "move insert")
	})
}

func TestLoadReplacesAGoneSeparator(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := storedRoom(t, "XBCAADE", "f1 r4 f2 r5 f3", func(s *memStore) { s.remove(2) })
		wantQueue(t, r, sub, "rA4 fD6 rA5 fC3")
	})
}

func TestLoadReplacesABannedSeparator(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := storedRoom(t, "XBCAADE", "f1 r4 f2 r5 f3", func(s *memStore) { s.bans[BanTarget{TrackID: 2}] = Ban{Target: BanTarget{TrackID: 2}} })
		wantQueue(t, r, sub, "rA4 fD6 rA5 fC3")
	})
}

func TestDroppedSeparatorsShareTheSparesWithoutStranding(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		store := newMemStore(9, song)
		for artist, ids := range map[int64][]int64{1: {2, 3}, 2: {4, 5, 9}, 3: {8}, 4: {6}, 5: {7}, 6: {1}} {
			store.setArtist(artist, ids...)
		}
		var order []*Entry
		for _, s := range strings.Fields("f1 r2 f6 r3 r4 f7 r5 f8 f9") {
			e := &Entry{Track: store.tracks[int64(s[1]-'0')], Kind: Filler}
			if s[0] == 'r' {
				e.Kind, e.RequestedBy = Request, "dev:amy"
			}
			order = append(order, e)
		}
		if err := store.Commit(t.Context(), 1, Change{Order: order}, time.Now()); err != nil {
			t.Fatal(err)
		}
		p := &scriptedPlayer{}
		r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: 8})
		sub := &subscriber{}
		join(t, r, sub, "", 0)
		wantQueue(t, r, sub, "rA2 fD6 rA3 rB4 fE7 rB5 fC8 fB9")
		store.remove(6)
		store.remove(7)
		r.LibraryChanged()
		wantQueue(t, r, sub, "rA2 fB9 rA3 rB4 fC8 rB5")
	})
}

func TestDroppedSeparatorDrawsDoNotStrandALaterGap(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		store := newMemStore(9, song)
		for artist, ids := range map[int64][]int64{1: {2, 4}, 2: {5, 7, 9}, 3: {8}, 4: {3}, 5: {6}, 6: {1}} {
			store.setArtist(artist, ids...)
		}
		var order []*Entry
		for _, s := range strings.Fields("f1 r2 f3 r4 r5 f6 r7") {
			e := &Entry{Track: store.tracks[int64(s[1]-'0')], Kind: Filler}
			if s[0] == 'r' {
				e.Kind, e.RequestedBy = Request, "dev:amy"
			}
			order = append(order, e)
		}
		if err := store.Commit(t.Context(), 1, Change{Order: order}, time.Now()); err != nil {
			t.Fatal(err)
		}
		p := &scriptedPlayer{}
		r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: 6})
		sub := &subscriber{}
		join(t, r, sub, "", 0)
		wantQueue(t, r, sub, "rA2 fD3 rA4 rB5 fE6 rB7")
		store.remove(3)
		store.remove(6)
		r.LibraryChanged()
		wantQueue(t, r, sub, "rA2 fB9 rA4 rB5 fC8 rB7")
	})
}

func TestStartingTheNextOfConsecutiveRequestsKeepsThemTogether(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, p, sub := storedRoom(t, "XBCAADE", "f1 r4 r5 f2 f3", func(*memStore) {})
		startCued(t, r, p)
		p.send(PlayerEvent{Kind: Ended, EntryID: headOf(t, r)})
		p.send(PlayerEvent{Kind: Started, EntryID: entryOf(t, r, 4)})
		wantQueue(t, r, sub, "rA5 fB2 fC3 fD6")
	})
}

func TestRecoveryPromotionOfARequestSeparatesTheQueueFront(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, store, p, sub := separatedRoom(t, "XBCAADE", Config{})
		p.send(PlayerEvent{Kind: Ended, EntryID: headOf(t, r)})
		stateOf(t, r)
		failNextCommit(store)
		p.send(PlayerEvent{Kind: Started, EntryID: entryOf(t, r, 5)})
		stateOf(t, r)
		if got := queueOf(t, r); strings.HasPrefix(got, "rA4") || !strings.Contains(got, "rA4") {
			t.Fatalf("queue %q after recovering the promoted A request, want a filler before rA4", got)
		}
		checkModel(t, r, sub)
	})
}

func TestRecoveryDropsAGapWhoseRequestIsGone(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, store, p, sub := separatedRoom(t, "XBCAADE", Config{})
		p.send(PlayerEvent{Kind: Ended, EntryID: headOf(t, r)})
		stateOf(t, r)
		store.remove(5)
		failNextCommit(store)
		p.send(PlayerEvent{Kind: Started, EntryID: entryOf(t, r, 2)})
		stateOf(t, r)
		if got := queueOf(t, r); !strings.HasPrefix(got, "rA4 fC3") {
			t.Fatalf("queue %q, want rA4 followed by the remaining fillers", got)
		}
		checkModel(t, r, sub)
	})
}

// joinedRoom queues "rA4 rB6 rA5 fB2": the B request alone keeps the two A requests apart.
func joinedRoom(t *testing.T, cfg Config) (*Room, *memStore, *scriptedPlayer, *subscriber) {
	t.Helper()
	store := newMemStore(9, song)
	for i, a := range "XBCAABDEF" {
		store.setArtist(int64(a-'A')+1, int64(i+1))
	}
	p := &scriptedPlayer{}
	cfg.Store, cfg.Players, cfg.Upcoming = store, p.factory(), 4
	if cfg.Permissions == nil {
		cfg.Permissions = dropPerms
	}
	r, _ := startRoom(t, cfg)
	sub := &subscriber{}
	join(t, r, sub, "", 0)
	startCued(t, r, p)
	mustAsk(t, r, trackReq(4))
	mustAsk(t, r, trackReq(6))
	mustAsk(t, r, trackReq(5))
	wantQueue(t, r, sub, "rA4 rB6 rA5 fB2")
	return r, store, p, sub
}

func TestSkippedRequestBetweenSameArtistRequestsIsReplaced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := joinedRoom(t, Config{})
		if _, e := r.Skip(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.Skip{EntryId: entryOf(t, r, 6)}); e != nil {
			t.Fatal(e)
		}
		wantQueue(t, r, sub, "rA4 fC3 rA5 fB2")
		wantOps(t, sub, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UPCOMING_TRACK_SKIPPED, "remove insert")
	})
}

func TestVotedOffRequestBetweenSameArtistRequestsIsReplaced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := joinedRoom(t, Config{})
		for _, u := range []string{"cat", "dan"} {
			if _, e := r.Vote(context.Background(), auth.Principal{UserID: u}, &kookboxv1.Vote{EntryId: entryOf(t, r, 6), Choice: skip}); e != nil {
				t.Fatal(e)
			}
		}
		time.Sleep(time.Minute)
		synctest.Wait()
		wantQueue(t, r, sub, "rA4 fC3 rA5 fB2")
	})
}

func TestFailedRequestBetweenSameArtistRequestsIsReplaced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, p, sub := joinedRoom(t, Config{})
		p.send(PlayerEvent{Kind: Failed, EntryID: entryOf(t, r, 6)})
		wantQueue(t, r, sub, "rA4 fC3 rA5 fB2")
	})
}

func TestBannedRequestBetweenSameArtistRequestsIsReplaced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := joinedRoom(t, Config{})
		if _, e := r.Ban(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.Ban{Target: trackTarget(6)}); e != nil {
			t.Fatal(e)
		}
		wantQueue(t, r, sub, "rA4 fC3 rA5 fB2")
	})
}

func TestTwoRequestsRemovedFromBetweenSameArtistRequestsOpenOneGap(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		store := newMemStore(9, song)
		for i, a := range "XBCAABDEF" {
			store.setArtist(int64(a-'A')+1, int64(i+1))
		}
		p := &scriptedPlayer{}
		r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: 5, Permissions: dropPerms})
		sub := &subscriber{}
		join(t, r, sub, "", 0)
		startCued(t, r, p)
		for _, id := range []int64{4, 6, 3, 5} {
			mustAsk(t, r, trackReq(id))
		}
		wantQueue(t, r, sub, "rA4 rB6 rC3 rA5 fB2")
		store.remove(6)
		store.remove(3)
		r.LibraryChanged()
		wantQueue(t, r, sub, "rA4 fD7 rA5 fB2 fE8")
	})
}

func TestRequestBetweenSameArtistRequestsOfAConsecutiveRequesterIsNotReplaced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		consecutive := maps.Clone(dropPerms)
		consecutive[rules.RequestConsecutiveArtistTracks] = true
		r, _, _, sub := joinedRoom(t, Config{Permissions: consecutive})
		if _, e := r.Skip(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.Skip{EntryId: entryOf(t, r, 6)}); e != nil {
			t.Fatal(e)
		}
		wantQueue(t, r, sub, "rA4 rA5 fB2 fC3")
	})
}

func TestRequestBetweenSameArtistRequestsWithConsecutiveArtistsAllowedIsNotReplaced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := joinedRoom(t, Config{})
		r.do(func() { r.cfg.AllowConsecutiveArtists = true })
		if _, e := r.Skip(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.Skip{EntryId: entryOf(t, r, 6)}); e != nil {
			t.Fatal(e)
		}
		wantQueue(t, r, sub, "rA4 rA5 fB2 fC3")
	})
}

func TestTrackDroppedFromTheMiddleOfAnAlbumRequestIsNotReplaced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		store := newMemStore(9, song)
		for i, a := range "XBCABADEF" {
			store.setArtist(int64(a-'A')+1, int64(i+1))
		}
		store.setAlbum(20, 4, 5, 6)
		p := &scriptedPlayer{}
		perms := maps.Clone(dropPerms)
		perms[rules.RequestAlbum] = true
		r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: 4, Permissions: perms})
		sub := &subscriber{}
		join(t, r, sub, "", 0)
		startCued(t, r, p)
		mustAsk(t, r, albumReq(20))
		wantQueue(t, r, sub, "rA4 rB5 rA6 fB2")
		if _, e := r.Skip(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.Skip{EntryId: entryOf(t, r, 5)}); e != nil {
			t.Fatal(e)
		}
		wantQueue(t, r, sub, "rA4 rA6 fB2 fC3")
	})
}

func TestRecoveryPromotionOfARequestBetweenSameArtistRequestsSeparatesThem(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, store, p, sub := joinedRoom(t, Config{})
		p.send(PlayerEvent{Kind: Ended, EntryID: headOf(t, r)})
		stateOf(t, r)
		failNextCommit(store)
		p.send(PlayerEvent{Kind: Started, EntryID: entryOf(t, r, 6)})
		stateOf(t, r)
		if got := queueOf(t, r); !strings.HasPrefix(got, "rA4 f") || strings.HasPrefix(got, "rA4 fA") {
			t.Fatalf("queue %q after recovery, want rA4 separated from rA5", got)
		}
		checkModel(t, r, sub)
	})
}
