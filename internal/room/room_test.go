package room

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"strings"
	"testing"
	"testing/synctest"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
)

const song = 3 * time.Minute

func titles(evs []*kookboxv1.Event) []string {
	var out []string
	for _, ev := range evs {
		out = append(out, ev.GetTrackChanged().GetEntry().GetTrack().GetTitle())
	}
	return out
}

func TestTimelinePlaysWholeLibraryWithoutRepeats(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		start := time.Now()
		r, _ := startRoom(t, Config{Store: newMemStore(5, song), Upcoming: 3})
		sub := &subscriber{}
		join(t, r, sub, "", 0)
		time.Sleep(10*song - time.Second)
		synctest.Wait()
		checkModel(t, r, sub)

		tcs := sub.trackChanges()
		var played []string
		for _, ev := range tcs {
			at := time.UnixMilli(ev.GetAtUnixMs()).Sub(start)
			if at%song != 0 {
				t.Fatalf("track changed at %v, want a multiple of %v", at, song)
			}
			played = append(played, ev.GetTrackChanged().GetEntry().GetTrack().GetTitle())
		}
		if st := stateOf(t, r); len(st.upcoming) != 3 {
			t.Fatalf("upcoming %v, want 3 entries", st.upcoming)
		}
		var cycles [][]string
		switch len(played) {
		case 10:
			cycles = [][]string{played[:5], played[5:]}
		case 9:
			cycles = [][]string{played[4:]}
		default:
			t.Fatalf("played %v, want 9 or 10 tracks", played)
		}
		for _, c := range cycles {
			seen := map[string]bool{}
			for _, p := range c {
				if seen[p] {
					t.Fatalf("repeat within a cycle: %v (all %v)", c, played)
				}
				seen[p] = true
			}
		}
	})
}

func TestTimelineRequestPlaysNext(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		store := newMemStore(5, song)
		r, _ := startRoom(t, Config{Store: store, Upcoming: 3})
		sub := &subscriber{}
		join(t, r, sub, "", 0)
		time.Sleep(time.Minute)
		synctest.Wait()

		before := stateOf(t, r)
		id := request(t, r, 5)
		after := stateOf(t, r)
		if after.upcoming[0] != id || after.kinds[0] != Request || len(after.upcoming) != 3 {
			t.Fatalf("after request: %v %v (before %v)", after.upcoming, after.kinds, before.upcoming)
		}
		if slices.Contains(after.upcoming, before.upcoming[2]) {
			t.Fatal("trailing filler was not trimmed")
		}
		second := request(t, r, 4)
		if st := stateOf(t, r); st.upcoming[1] != second || st.kinds[1] != Request {
			t.Fatalf("second request not after the first: %v %v", st.upcoming, st.kinds)
		}
		checkModel(t, r, sub)

		time.Sleep(2 * time.Minute)
		synctest.Wait()
		if st := stateOf(t, r); st.head != id {
			t.Fatalf("now playing %s, want the request %s", st.head, id)
		}
		time.Sleep(song)
		synctest.Wait()
		if st := stateOf(t, r); st.head != second {
			t.Fatalf("now playing %s, want the second request %s", st.head, second)
		}
		checkModel(t, r, sub)
	})
}

func TestTimelineNextSkipsImmediately(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _ := startRoom(t, Config{Store: newMemStore(5, song), Upcoming: 3})
		sub := &subscriber{}
		join(t, r, sub, "", 0)
		time.Sleep(time.Minute)
		synctest.Wait()
		want := stateOf(t, r).upcoming[0]
		skipAt := time.Now()
		if err := r.Next(context.Background(), "dev:amy"); err != nil {
			t.Fatal(err)
		}
		synctest.Wait()
		if st := stateOf(t, r); st.head != want {
			t.Fatalf("now playing %s, want %s", st.head, want)
		}
		tcs := sub.trackChanges()
		if last := tcs[len(tcs)-1]; last.GetAtUnixMs() != skipAt.UnixMilli() {
			t.Fatalf("track changed at %d, want %d", last.GetAtUnixMs(), skipAt.UnixMilli())
		}
		var skipped bool
		for _, ev := range sub.events {
			if q := ev.GetQueueChanged(); q.GetReason() == kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_SKIPPED && q.GetByUserId() == "dev:amy" {
				skipped = true
			}
		}
		if !skipped {
			t.Fatal("no TRACK_SKIPPED queue change")
		}
		checkModel(t, r, sub)
	})
}

func scripted(t *testing.T, n, upcoming int) (*Room, *scriptedPlayer, *memStore, *subscriber) {
	t.Helper()
	p := &scriptedPlayer{}
	store := newMemStore(n, song)
	r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: upcoming})
	sub := &subscriber{}
	join(t, r, sub, "", 0)
	return r, p, store, sub
}

func startCued(t *testing.T, r *Room, p *scriptedPlayer) string {
	t.Helper()
	stateOf(t, r)
	id := p.lastCue()
	p.send(PlayerEvent{Kind: Started, EntryID: id, Pos: 1500 * time.Millisecond, OnStream: true})
	if st := stateOf(t, r); st.head != id {
		t.Fatalf("head %s after starting %s", st.head, id)
	}
	return id
}

func TestHandoffDoesNotFlashEmpty(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, sub := scripted(t, 5, 2)
		first := startCued(t, r, p)
		next := p.lastCue()
		p.send(PlayerEvent{Kind: Ended, EntryID: first})
		p.send(PlayerEvent{Kind: Started, EntryID: next, OnStream: true, Pos: time.Minute})
		time.Sleep(2 * DefaultEndGrace)
		synctest.Wait()
		for _, title := range titles(sub.trackChanges()) {
			if title == "" {
				t.Fatal("empty TrackChanged during a handoff")
			}
		}
		tcs := sub.trackChanges()
		if got := tcs[len(tcs)-1].GetTrackChanged().GetStartsAtStreamPosMs(); got != 60000 {
			t.Fatalf("startsAtStreamPos %d, want 60000", got)
		}
		checkModel(t, r, sub)

		p.send(PlayerEvent{Kind: Ended, EntryID: next})
		synctest.Wait()
		if n := len(sub.trackChanges()); titles(sub.trackChanges())[n-1] == "" {
			t.Fatal("empty TrackChanged before the grace period")
		}
		time.Sleep(DefaultEndGrace)
		synctest.Wait()
		tcs = sub.trackChanges()
		if last := tcs[len(tcs)-1]; last.GetTrackChanged().GetEntry() != nil {
			t.Fatal("no empty TrackChanged after the grace period")
		}
		checkModel(t, r, sub)
	})
}

func TestStaleCueStartIsReconciled(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, sub := scripted(t, 6, 2)
		head := startCued(t, r, p)
		stale := p.lastCue()
		req := request(t, r, 6)
		if p.lastCue() != req {
			t.Fatalf("cue %s, want the request %s", p.lastCue(), req)
		}
		cues := len(p.cues)
		p.send(PlayerEvent{Kind: Ended, EntryID: head})
		p.send(PlayerEvent{Kind: Started, EntryID: stale})
		st := stateOf(t, r)
		if st.head != stale || st.upcoming[0] != req {
			t.Fatalf("head %s upcoming %v; want head %s then request %s", st.head, st.upcoming, stale, req)
		}
		if len(p.cues) != cues {
			t.Fatalf("re-cued %v although the request is still cued", p.cues[cues:])
		}
		checkModel(t, r, sub)

		p.send(PlayerEvent{Kind: Started, EntryID: "999"})
		stateOf(t, r)
		if p.skips != 1 {
			t.Fatalf("skips %d after an unknown entry started, want 1", p.skips)
		}
	})
}

func TestFailuresRemoveEntriesAndBackOff(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, sub := scripted(t, 20, 3)
		for i := range DefaultMaxFailures {
			id := p.lastCue()
			if id == "" {
				t.Fatalf("nothing cued after %d failures", i)
			}
			p.send(PlayerEvent{Kind: Failed, EntryID: id, Err: errors.New("decode")})
			if st := stateOf(t, r); slices.Contains(st.upcoming, id) || st.head == id {
				t.Fatalf("failed entry %s still queued", id)
			}
		}
		if p.lastCue() != "" {
			t.Fatalf("cued %s during backoff", p.lastCue())
		}
		time.Sleep(DefaultFailureBackoff)
		synctest.Wait()
		if p.lastCue() == "" {
			t.Fatal("nothing cued after the backoff")
		}
		checkModel(t, r, sub)
	})
}

func TestJoinSnapshotAndResume(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, sub := scripted(t, 10, 3)
		if sub.result.GetResumed() || sub.snapshotCount() != 1 || sub.result.GetSeq() != sub.events[0].GetSeq() {
			t.Fatalf("fresh join: %v, %d snapshots", sub.result, sub.snapshotCount())
		}
		startCued(t, r, p)
		mark := stateOf(t, r)
		request(t, r, 9)
		request(t, r, 10)
		now := stateOf(t, r)

		resume := &subscriber{budget: 100, lastSeq: mark.seq}
		join(t, r, resume, mark.epoch, mark.seq)
		if !resume.result.GetResumed() || resume.snapshotCount() != 0 {
			t.Fatalf("resume: %v", resume.result)
		}
		if len(resume.myRatings) != 1 || resume.myRatings[0].GetEntryId() != now.head || resume.myRatings[0].GetTrack() == nil {
			t.Fatalf("resume rating: %v, playing %s", resume.myRatings, now.head)
		}
		var seqs []uint64
		for _, ev := range resume.events {
			seqs = append(seqs, ev.GetSeq())
		}
		if len(seqs) != int(now.seq-mark.seq) || seqs[0] != mark.seq+1 || seqs[len(seqs)-1] != now.seq {
			t.Fatalf("replayed %v, want %d..%d", seqs, mark.seq+1, now.seq)
		}

		for name, c := range map[string]struct {
			epoch   string
			lastSeq uint64
			budget  int
		}{
			"over budget":    {now.epoch, mark.seq, 1},
			"other epoch":    {"old", mark.seq, 100},
			"zero last seq":  {now.epoch, 0, 100},
			"seq from ahead": {now.epoch, now.seq + 5, 100},
		} {
			s := &subscriber{budget: c.budget}
			join(t, r, s, c.epoch, c.lastSeq)
			if s.result.GetResumed() || s.snapshotCount() != 1 || len(s.events) != 1 {
				t.Errorf("%s: %v with %d events", name, s.result, len(s.events))
			}
		}
		checkModel(t, r, sub)
	})
}

func TestReplayRingEviction(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		p := &scriptedPlayer{}
		r, _ := startRoom(t, Config{Store: newMemStore(10, song), Players: p.factory(), Upcoming: 3, ReplayRing: 2})
		mark := stateOf(t, r)
		for _, id := range []int64{7, 8, 9} {
			request(t, r, id)
		}
		s := &subscriber{budget: 100}
		join(t, r, s, mark.epoch, mark.seq)
		if s.result.GetResumed() || s.snapshotCount() != 1 {
			t.Fatalf("evicted resume: %v", s.result)
		}
	})
}

func TestSubscribersDropped(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := scripted(t, 10, 3)
		refused := &subscriber{refuse: true}
		join(t, r, refused, "", 0)
		if len(refused.events) != 0 {
			t.Fatal("events delivered after Joined returned false")
		}
		if st := stateOf(t, r); st.subs != 1 {
			t.Fatalf("%d subscribers, want 1", st.subs)
		}
		sub.mu.Lock()
		sub.dead = true
		sub.mu.Unlock()
		request(t, r, 9)
		if st := stateOf(t, r); st.subs != 0 {
			t.Fatalf("%d subscribers after Deliver failed", st.subs)
		}

		again := &subscriber{}
		join(t, r, again, "", 0)
		join(t, r, again, "", 0)
		if st := stateOf(t, r); st.subs != 1 || again.snapshotCount() != 2 {
			t.Fatalf("rejoin: %d subs, %d snapshots", st.subs, again.snapshotCount())
		}
		r.Leave(again)
		if st := stateOf(t, r); st.subs != 0 {
			t.Fatalf("%d subscribers after Leave", st.subs)
		}
	})
}

func TestJoinAndLeaveDoNotBlock(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, _ := scripted(t, 3, 2)
		release := make(chan struct{})
		go r.do(func() { <-release })
		synctest.Wait()
		s := &subscriber{}
		for range 1000 {
			r.Join(s, "", 0)
			r.Leave(s)
		}
		close(release)
		stateOf(t, r)
	})
}

func TestRequestValidation(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, store, _ := scripted(t, 3, 2)
		store.remove(3)
		track := func(src, id string) *kookboxv1.Request {
			return &kookboxv1.Request{Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: src, Id: id}}}
		}
		user := auth.Principal{UserID: "dev:amy"}
		for name, c := range map[string]struct {
			p    auth.Principal
			req  *kookboxv1.Request
			code kookboxv1.ErrorCode
		}{
			"anonymous":     {auth.Principal{}, track("local", "1"), kookboxv1.ErrorCode_ERROR_CODE_DENIED},
			"album":         {user, &kookboxv1.Request{Target: &kookboxv1.Request_Album{Album: &kookboxv1.AlbumRef{Source: "local", Id: "1"}}}, kookboxv1.ErrorCode_ERROR_CODE_INVALID},
			"no target":     {user, &kookboxv1.Request{}, kookboxv1.ErrorCode_ERROR_CODE_INVALID},
			"bad id":        {user, track("local", "abc"), kookboxv1.ErrorCode_ERROR_CODE_INVALID},
			"unknown":       {user, track("local", "99"), kookboxv1.ErrorCode_ERROR_CODE_INVALID},
			"removed":       {user, track("local", "3"), kookboxv1.ErrorCode_ERROR_CODE_INVALID},
			"other source":  {user, track("spotify", "1"), kookboxv1.ErrorCode_ERROR_CODE_INVALID},
			"long greeting": {user, &kookboxv1.Request{Dedication: strings.Repeat("x", maxDedication+1), Target: track("local", "1").Target}, kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		} {
			if _, e := r.Request(context.Background(), c.p, c.req); e.GetCode() != c.code {
				t.Errorf("%s: got %v, want %v", name, e, c.code)
			}
		}
	})
}

func TestLibraryRemovalPrunesAndRefills(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, store, sub := scripted(t, 10, 3)
		startCued(t, r, p)
		var gone *Entry
		r.do(func() { gone = r.upcoming[1] })
		store.remove(gone.Track.ID)
		r.LibraryChanged()
		st := stateOf(t, r)
		if slices.Contains(st.upcoming, gone.key()) || len(st.upcoming) != 3 {
			t.Fatalf("upcoming %v after removing %s", st.upcoming, gone.key())
		}
		checkModel(t, r, sub)
	})
}

func TestPanicIsRecovered(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, store, sub := scripted(t, 10, 3)
		before := stateOf(t, r)
		store.mu.Lock()
		store.panicOn = "commit"
		store.mu.Unlock()
		_, e := r.Request(context.Background(), auth.Principal{UserID: "dev:amy"},
			&kookboxv1.Request{Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: "9"}}})
		if e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INTERNAL {
			t.Fatalf("got %v, want INTERNAL", e)
		}
		after := stateOf(t, r)
		if after.epoch == before.epoch || sub.snapshotCount() != 2 {
			t.Fatalf("no resync after panic: epoch %s→%s, %d snapshots", before.epoch, after.epoch, sub.snapshotCount())
		}
		request(t, r, 9)
		checkModel(t, r, sub)
	})
}

func TestPanicLoopClosesRoom(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, _ := scripted(t, 3, 2)
		for range maxPanics {
			r.do(func() { panic("boom") })
		}
		<-r.Done()
		s := &subscriber{}
		r.Join(s, "", 0)
		if s.err.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
			t.Fatalf("join on a closed room: %v", s.err)
		}
	})
}

func TestStoppingRoomDoesNotRecoverFromCancelledWork(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		var logs bytes.Buffer
		store := newMemStore(10, song)
		p := &scriptedPlayer{}
		r, cancel := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: 3,
			Logger: slog.New(slog.NewTextHandler(&logs, nil))})
		sub := &subscriber{}
		join(t, r, sub, "", 0)
		store.mu.Lock()
		store.onCommit = func() error {
			cancel()
			return context.Canceled
		}
		store.mu.Unlock()
		_, e := r.Request(context.Background(), auth.Principal{UserID: "dev:amy"},
			&kookboxv1.Request{Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: "9"}}})
		if e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
			t.Fatalf("got %v, want UNAVAILABLE", e)
		}
		<-r.Done()
		if strings.Contains(logs.String(), "level=ERROR") {
			t.Fatalf("stopping room logged an error:\n%s", logs.String())
		}
		if n := sub.snapshotCount(); n != 1 {
			t.Fatalf("%d snapshots, want no resync while stopping", n)
		}
	})
}

func TestRestartResumesQueue(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	addTracks(t, st, 6, song)
	cfg := func(p *scriptedPlayer) Config {
		return Config{ID: roomID, Slug: "r", Store: NewSQLStore(st), Players: p.factory(), Upcoming: 3}
	}

	p1 := &scriptedPlayer{}
	r1, stop := startRoom(t, cfg(p1))
	startCued(t, r1, p1)
	req := request(t, r1, notPlaying(t, r1, 5, 6))
	s1 := stateOf(t, r1)
	stop()
	<-r1.Done()

	p2 := &scriptedPlayer{}
	r2, _ := startRoom(t, cfg(p2))
	s2 := stateOf(t, r2)
	if s2.head != s1.head || !slices.Equal(s2.upcoming, s1.upcoming) || !slices.Equal(s2.kinds, s1.kinds) {
		t.Fatalf("restored head %s %v %v, want %s %v %v", s2.head, s2.upcoming, s2.kinds, s1.head, s1.upcoming, s1.kinds)
	}
	if s2.upcoming[0] != req || s2.epoch == s1.epoch {
		t.Fatalf("request %s not first or epoch unchanged", req)
	}
	if p2.lastCue() != s1.head {
		t.Fatalf("restart cued %s, want the restored head %s", p2.lastCue(), s1.head)
	}
	sub := &subscriber{}
	join(t, r2, sub, "", 0)
	startCued(t, r2, p2)
	if p2.lastCue() != req {
		t.Fatalf("after the restored head started, cued %s, want %s", p2.lastCue(), req)
	}
	checkModel(t, r2, sub)
}

func TestTimelineOneTrackLibraryKeepsPlaying(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _ := startRoom(t, Config{Store: newMemStore(1, song), Upcoming: 3})
		sub := &subscriber{}
		join(t, r, sub, "", 0)
		time.Sleep(4*song - time.Second)
		synctest.Wait()
		if st := stateOf(t, r); st.head == "" {
			t.Fatal("one-track library went silent")
		}
		for _, title := range titles(sub.trackChanges()) {
			if title == "" {
				t.Fatal("empty TrackChanged with a one-track library")
			}
		}
		if n := len(sub.trackChanges()); n < 3 {
			t.Fatalf("%d track changes in 4 songs", n)
		}
		checkModel(t, r, sub)
	})
}

func TestExpiredRequestIsNotQueued(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, _ := scripted(t, 5, 2)
		release := make(chan struct{})
		go r.do(func() { <-release })
		synctest.Wait()
		ctx, cancel := context.WithTimeout(context.Background(), time.Second)
		defer cancel()
		_, e := r.Request(ctx, auth.Principal{UserID: "dev:amy"},
			&kookboxv1.Request{Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: "5"}}})
		if e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
			t.Fatalf("got %v, want UNAVAILABLE", e)
		}
		close(release)
		if st := stateOf(t, r); slices.Contains(st.kinds, Request) {
			t.Fatalf("expired request was queued: %v", st.kinds)
		}
	})
}

func TestClosingRoomAnswersPendingMessages(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, _ := scripted(t, 3, 2)
		release := make(chan struct{})
		go r.do(func() { <-release })
		synctest.Wait()
		for range maxPanics {
			go r.do(func() { panic("boom") })
			synctest.Wait()
		}
		s := &subscriber{}
		r.Join(s, "", 0)
		next := make(chan error, 1)
		go func() { next <- r.Next(context.Background(), "dev:amy") }()
		synctest.Wait()
		close(release)
		<-r.Done()
		if s.err.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
			t.Fatalf("pending join: %v %v", s.result, s.err)
		}
		if err := <-next; !errors.Is(err, ErrClosed) {
			t.Fatalf("pending Next: %v", err)
		}
	})
}

func TestPartialDecodeFailuresBackOff(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, _ := scripted(t, 20, 3)
		for range DefaultMaxFailures {
			id := startCued(t, r, p)
			p.send(PlayerEvent{Kind: Ended, EntryID: id, Err: errors.New("corrupt")})
			stateOf(t, r)
		}
		if p.lastCue() != "" {
			t.Fatalf("cued %s after %d failed plays", p.lastCue(), DefaultMaxFailures)
		}
	})
}

func TestLibraryUpdateRefreshesQueuedMetadata(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, store, sub := scripted(t, 5, 3)
		startCued(t, r, p)
		var e *Entry
		r.do(func() { e = r.upcoming[1] })
		updated := e.Track
		updated.Duration = 4 * time.Minute
		store.add(updated)
		r.LibraryChanged()
		var got *Entry
		r.do(func() { got = r.upcoming[1] })
		if got.Track.Duration != 4*time.Minute {
			t.Fatalf("duration %v after the library update", got.Track.Duration)
		}
		var update *kookboxv1.QueueUpdate
		for _, ev := range sub.events {
			for _, op := range ev.GetQueueChanged().GetOps() {
				if u := op.GetUpdate(); u != nil {
					update = u
				}
			}
		}
		if update.GetEntry().GetId() != e.key() || update.GetEntry().GetTrack().GetDurationMs() != 240000 {
			t.Fatalf("update %v", update)
		}
		checkModel(t, r, sub)
	})
}

func TestLibraryUpdateRefreshesThePlayingDuration(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		p := &scriptedPlayer{}
		store := newMemStore(5, 0)
		r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: 3})
		sub := &subscriber{}
		join(t, r, sub, "", 0)
		head := startCued(t, r, p)
		var track Track
		r.do(func() { track = r.head.Track })
		tracks, cues := len(sub.trackChanges()), len(p.cueLog())
		track.Duration = 4 * time.Minute
		store.add(track)
		r.LibraryChanged()

		var snap *kookboxv1.Snapshot
		r.do(func() { snap = r.snapshot().GetSnapshot() })
		if got := snap.GetNowPlaying().GetTrack().GetDurationMs(); got != 240000 {
			t.Fatalf("snapshot now-playing duration %d", got)
		}
		if update := lastUpdate(sub, head); update.GetEntry().GetTrack().GetDurationMs() != 240000 {
			t.Fatalf("head update %v", update)
		}
		if n := len(sub.trackChanges()); n != tracks {
			t.Fatalf("%d TrackChanged after the refresh, want %d", n, tracks)
		}
		if got := p.cueLog()[cues:]; slices.Contains(got, head) {
			t.Fatalf("re-cued the playing head: %v", got)
		}
		checkModel(t, r, sub)
	})
}

func TestRescanAwaitingProbeKeepsThePlayingDuration(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, store, sub := scripted(t, 5, 3)
		head := startCued(t, r, p)
		var track Track
		r.do(func() { track = r.head.Track })
		track.Title, track.Duration = "Retagged", 0
		store.add(track)
		r.LibraryChanged()
		stateOf(t, r)

		update := lastUpdate(sub, head).GetEntry().GetTrack()
		if update.GetTitle() != "Retagged" || update.GetDurationMs() != uint32(song.Milliseconds()) {
			t.Fatalf("head update %v", update)
		}
	})
}

func TestLibraryUpdateSkipsADroppedHead(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		store := newMemStore(4, song)
		store.add(Track{ID: 2, Source: "remote", SourceRef: "2", Duration: song})
		order := []*Entry{{Track: store.tracks[2], Kind: Filler}, {Track: store.tracks[3], Kind: Filler}}
		if err := store.Commit(t.Context(), 1, Change{Order: order}, time.Now()); err != nil {
			t.Fatal(err)
		}
		remote := &fakeRemote{store: store}
		p := &scriptedPlayer{}
		r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: 2, Remote: remote})
		sub := &subscriber{}
		join(t, r, sub, "", 0)
		head := stateOf(t, r).head
		if head == "" || p.lastCue() != head {
			t.Fatalf("restored head %q cue %q", head, p.lastCue())
		}
		retagged := store.tracks[2]
		retagged.Title = "Retagged"
		store.add(retagged)
		remote.blocked = "Spotify is resting"
		r.LibraryChanged()

		if st := stateOf(t, r); st.head == head {
			t.Fatalf("unplayable head %s kept", head)
		}
		if update := lastUpdate(sub, head); update != nil {
			t.Fatalf("update for the dropped head: %v", update)
		}
		checkModel(t, r, sub)
	})
}

func lastUpdate(sub *subscriber, id string) *kookboxv1.QueueUpdate {
	sub.mu.Lock()
	defer sub.mu.Unlock()
	var out *kookboxv1.QueueUpdate
	for _, ev := range sub.events {
		for _, op := range ev.GetQueueChanged().GetOps() {
			if u := op.GetUpdate(); u.GetEntry().GetId() == id {
				out = u
			}
		}
	}
	return out
}

func TestRecoveryKeepsStreamPositionAndCue(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, store, sub := scripted(t, 10, 3)
		startCued(t, r, p)
		failing := p.lastCue()
		store.mu.Lock()
		store.panicOn = "commit"
		store.mu.Unlock()
		p.send(PlayerEvent{Kind: Failed, EntryID: failing})
		stateOf(t, r)
		if p.lastCue() == "" {
			t.Fatal("nothing cued after recovering from a failed handler")
		}
		var snap *kookboxv1.Snapshot
		for _, ev := range sub.events {
			if s := ev.GetSnapshot(); s != nil {
				snap = s
			}
		}
		if snap.NowPlayingStartsAtStreamPosMs == nil || snap.GetNowPlayingStartsAtStreamPosMs() != 1500 {
			t.Fatalf("resync snapshot lost the stream position: %v", snap)
		}
	})
}

func TestSnapshotCarriesOutputLatency(t *testing.T) {
	r := New(Config{Slug: "x", Store: newMemStore(3, song), Players: (&scriptedPlayer{}).factory(),
		Logger: slog.New(slog.DiscardHandler), OutputLatency: 4 * time.Second})
	if got := r.snapshot().GetSnapshot().GetOutputLatencyMs(); got != 4000 {
		t.Fatalf("output latency %d ms, want 4000", got)
	}
}

func TestOutputLatencyChangesReachListeners(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := scripted(t, 10, 3)
		snapshots := func() (n int, last uint32) {
			stateOf(t, r)
			for _, ev := range sub.events {
				if s := ev.GetSnapshot(); s != nil {
					n, last = n+1, s.GetOutputLatencyMs()
				}
			}
			return n, last
		}
		before, _ := snapshots()
		r.SetOutputLatency(4 * time.Second)
		r.SetOutputLatency(4 * time.Second)
		if n, ms := snapshots(); n != before+1 || ms != 4000 {
			t.Fatalf("%d new snapshots, latency %d ms; want 1 and 4000", n-before, ms)
		}
	})
}

func TestPanickingEligibleClosesRoomWithoutCrashing(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r := New(Config{Slug: "x", Store: newMemStore(3, song), Players: (&scriptedPlayer{}).factory(),
			Eligible: func(int64, time.Time) bool { panic("boom") }, Logger: slog.New(slog.DiscardHandler)})
		if err := r.Run(context.Background()); err == nil {
			t.Fatal("want a load error")
		}
		if err := r.Next(context.Background(), "dev:amy"); !errors.Is(err, ErrClosed) {
			t.Fatalf("Next on a closed room: %v", err)
		}
	})
}

func TestRecoveryRepersistsHeadDraw(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, store, _ := scripted(t, 10, 3)
		stateOf(t, r)
		id := p.lastCue()
		var track int64
		r.do(func() { track = r.upcoming[0].Track.ID })
		store.mu.Lock()
		store.panicOn = "commit"
		store.mu.Unlock()
		p.send(PlayerEvent{Kind: Started, EntryID: id, Pos: time.Second, OnStream: true})
		if st := stateOf(t, r); st.head != id {
			t.Fatalf("head %s, want %s", st.head, id)
		}
		store.mu.Lock()
		drawn := store.drawn[track]
		store.mu.Unlock()
		if !drawn {
			t.Fatal("the playing track was not marked played after recovery")
		}
	})
}

func TestMetadataChangeRecuesTheCuedEntry(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, store, _ := scripted(t, 5, 3)
		startCued(t, r, p)
		cued := p.lastCue()
		var tr Track
		r.do(func() { tr = r.upcoming[0].Track })
		before := len(p.cues)
		tr.Duration = time.Second
		store.add(tr)
		r.LibraryChanged()
		stateOf(t, r)
		if len(p.cues) != before+1 || p.lastCue() != cued {
			t.Fatalf("cues %v, want %s re-cued once", p.cues[before:], cued)
		}
	})
}

func failNextCommit(s *memStore) {
	s.mu.Lock()
	s.panicOn = "commit"
	s.mu.Unlock()
}

func TestRecoveryPromotesThePlayingEntry(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, store, sub := scripted(t, 6, 2)
		head := startCued(t, r, p)
		stale := p.lastCue()
		req := request(t, r, 6)
		p.send(PlayerEvent{Kind: Ended, EntryID: head})
		stateOf(t, r)
		failNextCommit(store)
		p.send(PlayerEvent{Kind: Started, EntryID: stale, Pos: 7 * time.Second, OnStream: true})
		st := stateOf(t, r)
		if st.head != stale || len(st.upcoming) == 0 || st.upcoming[0] != req {
			t.Fatalf("head %s upcoming %v; want %s then %s", st.head, st.upcoming, stale, req)
		}
		var snap *kookboxv1.Snapshot
		for _, ev := range sub.events {
			if s := ev.GetSnapshot(); s != nil {
				snap = s
			}
		}
		if snap.GetNowPlaying().GetId() != stale || snap.GetNowPlayingStartsAtStreamPosMs() != 7000 {
			t.Fatalf("resync snapshot %v", snap)
		}
	})
}

func TestSnapshotDuringEndGraceShowsEndedTrack(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, _ := scripted(t, 6, 2)
		head := startCued(t, r, p)
		p.send(PlayerEvent{Kind: Ended, EntryID: head})
		stateOf(t, r)
		fresh := &subscriber{}
		join(t, r, fresh, "", 0)
		if got := fresh.events[0].GetSnapshot().GetNowPlaying().GetId(); got != head {
			t.Fatalf("snapshot during grace shows %q, want the ended track %s", got, head)
		}
	})
}

func TestExpiredNextDoesNotSkip(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, _ := scripted(t, 6, 2)
		startCued(t, r, p)
		release := make(chan struct{})
		go r.do(func() { <-release })
		synctest.Wait()
		ctx, cancel := context.WithTimeout(context.Background(), time.Second)
		defer cancel()
		if err := r.Next(ctx, "dev:amy"); !errors.Is(err, context.DeadlineExceeded) {
			t.Fatalf("Next: %v", err)
		}
		close(release)
		stateOf(t, r)
		if p.skips != 0 {
			t.Fatal("an expired Next still skipped")
		}
	})
}

func TestRecoveryClearsSkipAttribution(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, store, sub := scripted(t, 6, 2)
		head := startCued(t, r, p)
		next := p.lastCue()
		if err := r.Next(context.Background(), "dev:amy"); err != nil {
			t.Fatal(err)
		}
		p.send(PlayerEvent{Kind: Ended, EntryID: head})
		failNextCommit(store)
		p.send(PlayerEvent{Kind: Started, EntryID: next})
		stateOf(t, r)
		after := p.lastCue()
		p.send(PlayerEvent{Kind: Ended, EntryID: next})
		p.send(PlayerEvent{Kind: Started, EntryID: after})
		stateOf(t, r)
		for _, ev := range sub.events {
			if q := ev.GetQueueChanged(); q.GetReason() == kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_SKIPPED {
				t.Fatalf("natural advance reported as skipped by %q", q.GetByUserId())
			}
		}
	})
}

func progressEvents(sub *subscriber) []string {
	sub.mu.Lock()
	defer sub.mu.Unlock()
	var out []string
	for _, ev := range sub.events {
		if p := ev.GetProgressChanged(); p != nil {
			g := p.GetProgress()
			out = append(out, fmt.Sprintf("%s@%d:%d:%v", p.GetEntryId(), g.GetAtStreamPosMs(), g.GetElapsedMs(), g.GetRunning()))
		}
	}
	return out
}

func TestProgressFollowsTheStream(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, sub := scripted(t, 5, 2)
		sub.progress = true
		id := startCued(t, r, p)
		ev := func(k PlayerEventKind, entry string, pos, elapsed time.Duration) {
			p.send(PlayerEvent{Kind: k, EntryID: entry, Pos: pos, Elapsed: elapsed, OnStream: true})
		}
		ev(Paused, id, 11500*time.Millisecond, 10*time.Second)
		ev(Stalled, "other", 12*time.Second, 0)
		ev(Resumed, id, 41500*time.Millisecond, 10*time.Second)
		ev(Stalled, id, 50*time.Second, 18500*time.Millisecond)
		ev(Unstalled, id, 52*time.Second, 18500*time.Millisecond)
		ev(Paused, "", 60*time.Second, 0)
		stateOf(t, r)

		want := []string{
			id + "@1500:0:true",
			id + "@11500:10000:false",
			id + "@41500:10000:true",
			id + "@50000:18500:false",
			id + "@52000:18500:true",
		}
		if got := progressEvents(sub); !slices.Equal(got, want) {
			t.Fatalf("progress events %v, want %v", got, want)
		}

		late := &subscriber{}
		join(t, r, late, "", 0)
		snap := late.events[0].GetSnapshot()
		if g := snap.GetNowPlayingProgress(); g.GetAtStreamPosMs() != 52000 || g.GetElapsedMs() != 18500 || !g.GetRunning() {
			t.Fatalf("snapshot progress %v", g)
		}
		if at, now := snap.GetNowPlayingProgress().GetAtUnixMs(), time.Now().UnixMilli(); at <= 0 || at > now {
			t.Fatalf("snapshot progress taken at %d, now %d", at, now)
		}
		checkModel(t, r, sub)
	})
}

func TestProgressAfterPausedStart(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, sub := scripted(t, 5, 2)
		sub.progress = true
		p.send(PlayerEvent{Kind: Paused, Pos: time.Second, OnStream: true})
		id := startCued(t, r, p)
		late := &subscriber{}
		join(t, r, late, "", 0)
		if g := late.events[0].GetSnapshot().GetNowPlayingProgress(); g.GetAtStreamPosMs() != 1500 || g.GetRunning() {
			t.Fatalf("snapshot progress %v", g)
		}
		p.send(PlayerEvent{Kind: Ended, EntryID: id, Pos: 9 * time.Second, Elapsed: 0, OnStream: true})
		stateOf(t, r)
		if got := progressEvents(sub); !slices.Equal(got, []string{id + "@1500:0:false", id + "@9000:0:false"}) {
			t.Fatalf("progress events %v", got)
		}
	})
}

func TestProgressOffTheStreamFollowsTheClock(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, sub := scripted(t, 5, 2)
		sub.progress = true
		stateOf(t, r)
		id := p.lastCue()
		p.send(PlayerEvent{Kind: Started, EntryID: id, Elapsed: 2 * time.Second})
		time.Sleep(3 * time.Second)
		p.send(PlayerEvent{Kind: HeldExternally, EntryID: id, Elapsed: 5 * time.Second})
		time.Sleep(10 * time.Second)
		p.send(PlayerEvent{Kind: Paused, Pos: 60 * time.Second, OnStream: true})
		p.send(PlayerEvent{Kind: ReleasedExternally, EntryID: id, Elapsed: 5 * time.Second})
		time.Sleep(4 * time.Second)
		p.send(PlayerEvent{Kind: Stalled, EntryID: id})
		p.send(PlayerEvent{Kind: Unstalled, EntryID: "other", Elapsed: time.Minute})
		time.Sleep(5 * time.Second)
		p.send(PlayerEvent{Kind: Unstalled, EntryID: id, Elapsed: 8 * time.Second})
		time.Sleep(time.Second)
		p.send(PlayerEvent{Kind: Stalled, EntryID: id})
		stateOf(t, r)

		want := []string{
			id + "@0:2000:true",
			id + "@0:5000:false",
			id + "@0:5000:true",
			id + "@0:9000:false",
			id + "@0:8000:true",
			id + "@0:9000:false",
		}
		if got := progressEvents(sub); !slices.Equal(got, want) {
			t.Fatalf("progress events %v, want %v", got, want)
		}
		late := &subscriber{}
		join(t, r, late, "", 0)
		if g := late.events[0].GetSnapshot().GetNowPlayingProgress(); g.GetElapsedMs() != 9000 || g.GetRunning() || g.GetAtUnixMs() != time.Now().UnixMilli() {
			t.Fatalf("snapshot progress %v", g)
		}
	})
}

func TestIdleTrackChangedCarriesTheEndPosition(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, sub := scripted(t, 1, 0)
		id := startCued(t, r, p)
		p.send(PlayerEvent{Kind: Ended, EntryID: id, Pos: 70 * time.Second, OnStream: true})
		time.Sleep(2 * DefaultEndGrace)
		synctest.Wait()
		tcs := sub.trackChanges()
		last := tcs[len(tcs)-1].GetTrackChanged()
		if last.Entry != nil || last.GetStartsAtStreamPosMs() != 70000 {
			t.Fatalf("idle TrackChanged %v", last)
		}
	})
}

func TestProgressIsOptInAndResentOnResume(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, old := scripted(t, 5, 2)
		id := startCued(t, r, p)
		p.send(PlayerEvent{Kind: Paused, EntryID: id, Pos: 5 * time.Second, Elapsed: 3500 * time.Millisecond, OnStream: true})
		stateOf(t, r)
		if progressEvents(old) != nil {
			t.Fatal("progress sent to a client that did not ask for it")
		}
		checkModel(t, r, old)

		st := stateOf(t, r)
		back := &subscriber{progress: true, budget: 100}
		join(t, r, back, st.epoch, st.seq)
		if got := progressEvents(back); !slices.Equal(got, []string{id + "@5000:3500:false"}) {
			t.Fatalf("progress on resume %v", got)
		}
	})
}

func timelineOf(sub *subscriber) []string {
	sub.mu.Lock()
	defer sub.mu.Unlock()
	var out []string
	for _, ev := range sub.events {
		if p := ev.GetProgressChanged(); p != nil {
			out = append(out, fmt.Sprintf("P %s@%d", p.GetEntryId(), p.GetProgress().GetAtStreamPosMs()))
		} else if tc := ev.GetTrackChanged(); tc != nil {
			out = append(out, fmt.Sprintf("T %s@%d", tc.GetEntry().GetId(), tc.GetStartsAtStreamPosMs()))
		}
	}
	return out
}

func TestResumeReplaysProgressAmongTheEvents(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, _ := scripted(t, 5, 2)
		x := startCued(t, r, p)
		mark := stateOf(t, r)
		p.send(PlayerEvent{Kind: Paused, EntryID: x, Pos: 5 * time.Second, Elapsed: 3500 * time.Millisecond, OnStream: true})
		p.send(PlayerEvent{Kind: Resumed, EntryID: x, Pos: 8 * time.Second, Elapsed: 3500 * time.Millisecond, OnStream: true})
		stateOf(t, r)
		y := p.lastCue()
		p.send(PlayerEvent{Kind: Ended, EntryID: x, Pos: 10 * time.Second, Elapsed: 5500 * time.Millisecond, OnStream: true})
		p.send(PlayerEvent{Kind: Started, EntryID: y, Pos: 10 * time.Second, OnStream: true})
		stateOf(t, r)

		back := &subscriber{progress: true, budget: 100}
		join(t, r, back, mark.epoch, mark.seq)
		want := []string{"P " + x + "@5000", "P " + x + "@8000", "P " + x + "@10000", "T " + y + "@10000", "P " + y + "@10000"}
		if got := timelineOf(back); !back.result.GetResumed() || !slices.Equal(got, want) {
			t.Fatalf("resumed %v: %v, want %v", back.result.GetResumed(), got, want)
		}

		plain := &subscriber{budget: 100}
		join(t, r, plain, mark.epoch, mark.seq)
		if got := progressEvents(plain); got != nil {
			t.Fatalf("progress for a client that did not ask: %v", got)
		}

		tight := &subscriber{progress: true, budget: len(back.events) - 4}
		join(t, r, tight, mark.epoch, mark.seq)
		if tight.result.GetResumed() {
			t.Fatal("checkpoints not counted against the replay budget")
		}
	})
}

func TestCheckpointsKeepAMinuteOfTheStream(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, _ := scripted(t, 5, 2)
		x := startCued(t, r, p)
		for s := 10; s <= 100; s += 10 {
			kind := Paused
			if s%20 == 0 {
				kind = Resumed
			}
			p.send(PlayerEvent{Kind: kind, EntryID: x, Pos: time.Duration(s) * time.Second, Elapsed: time.Duration(s) * time.Second, OnStream: true})
		}
		var kept []uint64
		r.do(func() {
			for _, c := range r.checkpoints {
				kept = append(kept, c.progress.AtStreamPosMs)
			}
		})
		if want := []uint64{40000, 50000, 60000, 70000, 80000, 90000, 100000}; !slices.Equal(kept, want) {
			t.Fatalf("kept %v, want %v", kept, want)
		}
		r.do(r.resync)
		r.do(func() { kept = []uint64{uint64(len(r.checkpoints))} })
		if kept[0] != 0 {
			t.Fatalf("%d checkpoints survived a resync", kept[0])
		}
	})
}

func TestResumeNeedsEveryCheckpointItMissed(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, _ := scripted(t, 5, 2)
		x := startCued(t, r, p)
		mark := stateOf(t, r)
		for i := range maxCheckpoints + 2 {
			kind := Paused
			if i%2 == 1 {
				kind = Resumed
			}
			pos := time.Duration(2000+10*i) * time.Millisecond
			p.send(PlayerEvent{Kind: kind, EntryID: x, Pos: pos, Elapsed: pos, OnStream: true})
		}
		stateOf(t, r)

		withProgress := &subscriber{progress: true, budget: 1000}
		join(t, r, withProgress, mark.epoch, mark.seq)
		if withProgress.result.GetResumed() {
			t.Fatal("resumed without checkpoints the cap dropped")
		}
		plain := &subscriber{budget: 1000}
		join(t, r, plain, mark.epoch, mark.seq)
		if !plain.result.GetResumed() {
			t.Fatal("a client without progress could not resume")
		}

		p.send(PlayerEvent{Kind: Paused, EntryID: x, Pos: 100 * time.Second, Elapsed: 90 * time.Second, OnStream: true})
		p.send(PlayerEvent{Kind: Resumed, EntryID: x, Pos: 130 * time.Second, Elapsed: 90 * time.Second, OnStream: true})
		stateOf(t, r)
		later := &subscriber{progress: true, budget: 1000}
		join(t, r, later, mark.epoch, mark.seq)
		if !later.result.GetResumed() {
			t.Fatal("still refused once the dropped checkpoints aged out of the minute")
		}
	})
}

func TestIdleSnapshotSaysWhereTheStreamWentIdle(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, sub := scripted(t, 1, 0)
		id := startCued(t, r, p)
		playing := &subscriber{}
		join(t, r, playing, "", 0)
		if s := playing.firstSnapshot(); s.Idle != nil {
			t.Fatalf("idle position while playing: %v", s)
		}
		p.send(PlayerEvent{Kind: Ended, EntryID: id, Pos: 6 * time.Second, OnStream: true})
		stateOf(t, r)
		grace := &subscriber{}
		join(t, r, grace, "", 0)
		if s := grace.firstSnapshot(); s.Idle != nil {
			t.Fatalf("idle position during the end grace: %v", s)
		}
		time.Sleep(2 * DefaultEndGrace)
		synctest.Wait()
		tcs := sub.trackChanges()
		idle := tcs[len(tcs)-1].GetTrackChanged()
		late := &subscriber{}
		join(t, r, late, "", 0)
		b := late.firstSnapshot().GetIdle()
		if idle.Entry != nil || b == nil || b.GetAtStreamPosMs() != idle.GetStartsAtStreamPosMs() || b.GetEnding().GetEntryId() != id ||
			b.GetEntry().GetId() != id || b.GetProgress().GetAtStreamPosMs() != 6000 {
			t.Fatalf("idle boundary %v after %v", b, idle)
		}
	})
}

func TestFinalProgressSurvivesTheHandoffGrace(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, sub := scripted(t, 1, 0)
		sub.progress = true
		id := startCued(t, r, p)
		p.send(PlayerEvent{Kind: Paused, EntryID: id, Pos: 5 * time.Second, Elapsed: 3500 * time.Millisecond, OnStream: true})
		p.send(PlayerEvent{Kind: Ended, EntryID: id, Pos: 6 * time.Second, Elapsed: 3500 * time.Millisecond, OnStream: true})
		st := stateOf(t, r)

		late := &subscriber{}
		join(t, r, late, "", 0)
		g := late.events[0].GetSnapshot().GetNowPlayingProgress()
		if late.events[0].GetSnapshot().GetNowPlaying().GetId() != id || g.GetAtStreamPosMs() != 6000 || g.GetElapsedMs() != 3500 || g.GetRunning() {
			t.Fatalf("snapshot during the grace: %v", late.events[0].GetSnapshot())
		}
		back := &subscriber{progress: true}
		join(t, r, back, st.epoch, st.seq)
		if got := progressEvents(back); !slices.Equal(got, []string{id + "@6000:3500:false"}) {
			t.Fatalf("resumed join during the grace %v", got)
		}

		time.Sleep(2 * DefaultEndGrace)
		synctest.Wait()
		again := &subscriber{progress: true}
		st = stateOf(t, r)
		join(t, r, again, st.epoch, st.seq)
		if got := progressEvents(again); got != nil {
			t.Fatalf("progress after going idle %v", got)
		}
	})
}

func TestGraceKeepsTheEndedTrackState(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, sub := scripted(t, 1, 0)
		sub.progress = true
		id := startCued(t, r, p)
		p.send(PlayerEvent{Kind: Paused, EntryID: id, Pos: 5 * time.Second, Elapsed: 3500 * time.Millisecond, OnStream: true})
		p.send(PlayerEvent{Kind: Ended, EntryID: id, Pos: 6 * time.Second, Elapsed: 3500 * time.Millisecond, OnStream: true})
		p.send(PlayerEvent{Kind: Resumed, Pos: 7 * time.Second, OnStream: true})
		p.send(PlayerEvent{Kind: Started, EntryID: "ghost", Pos: 7 * time.Second, OnStream: true})
		stateOf(t, r)

		late := &subscriber{}
		join(t, r, late, "", 0)
		if g := late.events[0].GetSnapshot().GetNowPlayingProgress(); g.GetAtStreamPosMs() != 6000 || g.GetRunning() {
			t.Fatalf("snapshot progress %v", g)
		}
		want := []string{id + "@1500:0:true", id + "@5000:3500:false", id + "@6000:3500:false"}
		if got := progressEvents(sub); !slices.Equal(got, want) {
			t.Fatalf("progress events %v, want %v", got, want)
		}
		p.send(PlayerEvent{Kind: Ended, EntryID: "ghost", Pos: 7 * time.Second, OnStream: true})
		time.Sleep(2 * DefaultEndGrace)
		synctest.Wait()
		tcs := sub.trackChanges()
		if last := tcs[len(tcs)-1].GetTrackChanged(); last.Entry != nil || last.GetStartsAtStreamPosMs() != 6000 {
			t.Fatalf("idle TrackChanged %v", last)
		}
		if end := lastEnding(t, sub); end.GetEntryId() != id || end.GetElapsedMs() != 3500 {
			t.Fatalf("ending %v, want %s after 3500 ms", end, id)
		}
	})
}

func TestOffStreamProgressFollowsSeeksAndTheRoomsTransport(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		p := &scriptedPlayer{}
		r, _ := startRoom(t, Config{Store: newMemStore(5, song), Players: p.factory(), Upcoming: 2, Permissions: ctrlPerms})
		sub := &subscriber{progress: true}
		join(t, r, sub, "", 0)
		stateOf(t, r)
		id := p.lastCue()
		p.send(PlayerEvent{Kind: Started, EntryID: id, Elapsed: 2 * time.Second})
		time.Sleep(3 * time.Second)
		p.send(PlayerEvent{Kind: Seeked, EntryID: id})
		time.Sleep(4 * time.Second)
		if _, e := r.SetTransport(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.SetTransport{Paused: true}); e != nil {
			t.Fatal(e)
		}
		time.Sleep(5 * time.Second)
		p.send(PlayerEvent{Kind: Seeked, EntryID: id, Elapsed: 30 * time.Second})
		stateOf(t, r)

		want := []string{id + "@0:2000:true", id + "@0:0:true", id + "@0:4000:false", id + "@0:30000:false"}
		if got := progressEvents(sub); !slices.Equal(got, want) {
			t.Fatalf("progress events %v, want %v", got, want)
		}
	})
}

func scriptedCueGrace(t *testing.T, grace time.Duration) (*Room, *scriptedPlayer, *subscriber) {
	t.Helper()
	p := &scriptedPlayer{}
	r, _ := startRoom(t, Config{Store: newMemStore(6, song), Players: p.factory(), Upcoming: 2, CueGrace: grace})
	sub := &subscriber{}
	join(t, r, sub, "", 0)
	return r, p, sub
}

func emptyTrackChanges(sub *subscriber) int {
	n := 0
	for _, title := range titles(sub.trackChanges()) {
		if title == "" {
			n++
		}
	}
	return n
}

func TestCueGraceKeepsASlowStartsSkipAttribution(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, sub := scriptedCueGrace(t, 10*time.Second)
		head := startCued(t, r, p)
		next := p.lastCue()
		if err := r.Next(context.Background(), "dev:amy"); err != nil {
			t.Fatal(err)
		}
		p.send(PlayerEvent{Kind: Ended, EntryID: head})
		time.Sleep(3 * DefaultEndGrace)
		synctest.Wait()
		if n := emptyTrackChanges(sub); n != 0 {
			t.Fatalf("%d empty TrackChanged while the next item was still starting", n)
		}
		p.send(PlayerEvent{Kind: Started, EntryID: next})
		stateOf(t, r)
		skipped := false
		for _, ev := range sub.events {
			if q := ev.GetQueueChanged(); q.GetReason() == kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_SKIPPED && q.GetByUserId() == "dev:amy" {
				skipped = true
			}
		}
		if !skipped {
			t.Fatal("the slow start lost the skip attribution")
		}
		checkModel(t, r, sub)
	})
}

func TestCueGraceRunsOut(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, sub := scriptedCueGrace(t, 5*time.Second)
		head := startCued(t, r, p)
		p.send(PlayerEvent{Kind: Ended, EntryID: head})
		time.Sleep(DefaultEndGrace + 4*time.Second)
		synctest.Wait()
		if n := emptyTrackChanges(sub); n != 0 {
			t.Fatalf("%d empty TrackChanged inside the cue grace", n)
		}
		time.Sleep(2 * time.Second)
		synctest.Wait()
		if n := emptyTrackChanges(sub); n != 1 {
			t.Fatalf("%d empty TrackChanged after the cue grace, want 1", n)
		}
	})
}

func TestUpcomingStaysFullAcrossCycles(t *testing.T) {
	for _, tc := range []struct{ library, upcoming int }{{7, 3}, {5, 3}, {2, 3}, {12, 5}} {
		t.Run(fmt.Sprintf("L%d-N%d", tc.library, tc.upcoming), func(t *testing.T) {
			st := openStore(t)
			roomID := createRoom(t, st, "r")
			ids := addTracks(t, st, tc.library, song)
			p := &scriptedPlayer{}
			r, _ := startRoom(t, Config{ID: roomID, Slug: "r", Store: NewSQLStore(st), Players: p.factory(), Upcoming: tc.upcoming})
			want := min(tc.upcoming, tc.library-1)
			const cycles = 5
			var played []int64
			for range cycles * tc.library {
				id := startCued(t, r, p)
				var head int64
				var upcoming int
				r.do(func() { head, upcoming = r.head.Track.ID, len(r.upcoming) })
				if upcoming != want {
					t.Fatalf("play %d: %d upcoming, want %d", len(played), upcoming, want)
				}
				played = append(played, head)
				p.send(PlayerEvent{Kind: Ended, EntryID: id})
			}
			window := min(tc.upcoming+1, tc.library)
			for i := range played {
				if j := slices.Index(played[i+1:min(i+window, len(played))], played[i]); j >= 0 {
					t.Fatalf("track %d repeated after %d plays: %v", played[i], j+1, played)
				}
			}
			counts := map[int64]int{}
			for _, id := range played {
				counts[id]++
			}
			for _, id := range ids {
				if n := counts[id]; n < cycles-1 || n > cycles+1 {
					t.Fatalf("track %d played %d times in %d plays, want about %d: %v", id, n, len(played), cycles, played)
				}
			}
			if c := cycleOf(t, st, roomID); c > cycles+2 {
				t.Fatalf("cycle %d after %d plays of a %d-track library", c, len(played), tc.library)
			}
		})
	}
}

func TestSkippedTrackIsNotRequeuedAtCycleEnd(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	addTracks(t, st, 3, song)
	p := &scriptedPlayer{}
	r, _ := startRoom(t, Config{ID: roomID, Slug: "r", Store: NewSQLStore(st), Players: p.factory(), Upcoming: 2, Permissions: dropPerms})
	startCued(t, r, p)
	var skipped int64
	r.do(func() { skipped = r.upcoming[1].Track.ID })
	if _, e := r.Skip(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.Skip{EntryId: entryOf(t, r, skipped)}); e != nil {
		t.Fatal(e)
	}
	var up []int64
	r.do(func() {
		for _, e := range r.upcoming {
			up = append(up, e.Track.ID)
		}
	})
	if slices.Contains(up, skipped) {
		t.Fatalf("skipped track %d queued again: %v", skipped, up)
	}
}
