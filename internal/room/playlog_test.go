package room

import (
	"context"
	"fmt"
	"slices"
	"testing"
	"testing/synctest"
	"time"

	"github.com/jpmarr/kookbox/internal/auth"
)

func (f *pollFixture) line(t *testing.T, kind EventKind, key, by, subject string) string {
	t.Helper()
	var id int64
	if _, err := fmt.Sscan(key, &id); err != nil {
		t.Fatal(err)
	}
	return logLine(PlayEvent{Kind: kind, Entry: &Entry{ID: id, Track: Track{ID: f.trackOf(t, key)}}, UserID: by, Subject: subject})
}

func wantLog(t *testing.T, got []string, want ...string) {
	t.Helper()
	if !slices.Equal(got, want) {
		t.Fatalf("play log %q, want %q", got, want)
	}
}

func TestPlayLogRecordsEachStartOnce(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		first := f.line(t, EventPlayed, f.head, "", "")
		f.p.send(PlayerEvent{Kind: Ended, EntryID: f.head})
		next := f.startCue(t)
		wantLog(t, f.store.log(EventPlayed), first, f.line(t, EventPlayed, next, "", ""))
		wantLog(t, f.store.log(EventSkipped))
	})
}

func TestPlayLogRequestsKeepTheirEntryIDs(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		filler := f.upcoming(t, 1)
		copied := f.trackOf(t, filler)
		res, e := f.r.Request(context.Background(), auth.Principal{UserID: "bob"}, trackReq(copied))
		if e != nil {
			t.Fatal(e)
		}
		fresh, e := f.r.Request(context.Background(), auth.Principal{UserID: "bob"}, trackReq(8))
		if e != nil {
			t.Fatal(e)
		}
		stateOf(t, f.r)
		wantLog(t, f.store.log(EventRequested),
			f.line(t, EventRequested, res.GetEntryIds()[0], "bob", "bob"),
			f.line(t, EventRequested, fresh.GetEntryIds()[0], "bob", "bob"))
		if res.GetEntryIds()[0] != filler {
			t.Fatalf("request took entry %s, want the filler's %s", res.GetEntryIds()[0], filler)
		}
	})
}

func TestPlayLogSkipUpcomingNamesTheRequester(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		res, e := f.r.Request(context.Background(), auth.Principal{UserID: "bob"}, trackReq(7))
		if e != nil {
			t.Fatal(e)
		}
		target := res.GetEntryIds()[0]
		want := f.line(t, EventSkipped, target, "amy", "bob")
		if e := f.skip("amy", target); e != nil {
			t.Fatal(e)
		}
		stateOf(t, f.r)
		wantLog(t, f.store.log(EventSkipped), want)
	})
}

func TestPlayLogCurrentSkipIsLoggedWhenTheTrackLeaves(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		want := f.line(t, EventSkipped, f.head, "amy", "")
		if e := f.skip("amy", f.head); e != nil {
			t.Fatal(e)
		}
		stateOf(t, f.r)
		wantLog(t, f.store.log(EventSkipped))
		f.p.send(PlayerEvent{Kind: Ended, EntryID: f.head})
		f.startCue(t)
		wantLog(t, f.store.log(EventSkipped), want)
	})
}

func TestPlayLogCurrentSkipWhenTheNextTrackStartsFirst(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		want := f.line(t, EventSkipped, f.head, "amy", "")
		if e := f.skip("amy", f.head); e != nil {
			t.Fatal(e)
		}
		f.startCue(t)
		wantLog(t, f.store.log(EventSkipped), want)
	})
}

func TestPlayLogVoteOffs(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		target := f.upcoming(t, 0)
		upcoming := f.line(t, EventVotedOff, target, "cat", "")
		f.mustVote(t, "cat", target, skip)
		f.settle(t, 30*time.Second)
		wantLog(t, f.store.log(EventVotedOff), upcoming)

		current := f.line(t, EventVotedOff, f.head, "cat", "")
		f.mustVote(t, "cat", f.head, skip)
		f.settle(t, 30*time.Second)
		wantLog(t, f.store.log(EventVotedOff), upcoming)
		f.p.send(PlayerEvent{Kind: Ended, EntryID: f.head})
		f.startCue(t)
		wantLog(t, f.store.log(EventVotedOff), upcoming, current)
		wantLog(t, f.store.log(EventSkipped))
	})
}

func TestPlayLogVoteOffSurvivesRecoveryOnce(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		want := f.line(t, EventVotedOff, f.head, "cat", "")
		f.mustVote(t, "cat", f.head, skip)
		f.settle(t, 30*time.Second)
		failNextCommit(f.store)
		f.p.send(PlayerEvent{Kind: Ended, EntryID: f.head})
		stateOf(t, f.r)
		wantLog(t, f.store.log(EventVotedOff), want)
	})
}

func TestPlayLogSkipSurvivesRecoveryOnce(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		want := f.line(t, EventSkipped, f.head, "amy", "")
		if e := f.skip("amy", f.head); e != nil {
			t.Fatal(e)
		}
		failNextCommit(f.store)
		f.p.send(PlayerEvent{Kind: Ended, EntryID: f.head})
		if st := stateOf(t, f.r); st.head == f.head || f.p.lastCue() == f.head {
			t.Fatalf("head %s cue %s: the skipped track is back", st.head, f.p.lastCue())
		}
		f.startCue(t)
		wantLog(t, f.store.log(EventSkipped), want)
		checkModel(t, f.r, f.sub)
	})
}

func TestPlayLogRecoveredStartIsLoggedOnce(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, store, _ := scripted(t, 10, 3)
		stateOf(t, r)
		id := p.lastCue()
		failNextCommit(store)
		p.send(PlayerEvent{Kind: Started, EntryID: id, Pos: time.Second, OnStream: true})
		stateOf(t, r)
		if got := store.log(EventPlayed); len(got) != 1 {
			t.Fatalf("played %q, want one row", got)
		}
	})
}

func TestPlayLogBans(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, nil)
		playing := f.trackOf(t, f.head)
		if e := f.ban("amy", trackTarget(playing), 0); e != nil {
			t.Fatal(e)
		}
		stateOf(t, f.r)
		wantLog(t, f.store.log(EventBanned), logLine(PlayEvent{Kind: EventBanned, TrackID: playing, UserID: "amy"}))
	})
}
