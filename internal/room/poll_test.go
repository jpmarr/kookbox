package room

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"strings"
	"testing"
	"testing/synctest"
	"time"

	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/rules"
)

type userPerms map[string]perms

func (u userPerms) Allows(user string, p rules.Permission) bool {
	if _, known := u[user]; p == rules.Join && (known || user == "dev:test") {
		return true
	}
	return u[user][p]
}

func (u userPerms) Role(user string) (rules.Role, bool) {
	if _, known := u[user]; !known && user != "dev:test" {
		return 0, false
	}
	if u[user][rules.ManageRoom] {
		return rules.RoleOwner, true
	}
	return rules.RoleListener, true
}

func (u userPerms) Spectator(string) bool { return false }

func (u userPerms) Outranks(actor, target string) bool {
	return actor != target && !u[target][rules.ManageRoom]
}

var pollPerms = userPerms{
	"amy": {rules.RequestTrack: true, rules.RequestLocked: true, rules.Skip: true, rules.Vote: true},
	"bob": {rules.RequestTrack: true},
	"cat": {rules.Vote: true},
}

type pollFixture struct {
	r      *Room
	store  *memStore
	p      *scriptedPlayer
	sub    *subscriber
	head   string
	cancel context.CancelFunc
}

func pollRoom(t *testing.T, cfg Config) *pollFixture {
	t.Helper()
	f := &pollFixture{store: newMemStore(8, song), p: &scriptedPlayer{}, sub: &subscriber{}}
	cfg.Store, cfg.Players, cfg.Upcoming, cfg.Permissions = f.store, f.p.factory(), 3, pollPerms
	f.r, f.cancel = startRoom(t, cfg)
	join(t, f.r, f.sub, "", 0)
	f.head = startCued(t, f.r, f.p)
	return f
}

func (f *pollFixture) skip(user, entry string) *kookboxv1.Error {
	_, e := f.r.Skip(context.Background(), auth.Principal{UserID: user}, &kookboxv1.Skip{EntryId: entry})
	return e
}

func (f *pollFixture) vote(user, entry string, c kookboxv1.VoteChoice) (*kookboxv1.VoteResult, *kookboxv1.Error) {
	return f.r.Vote(context.Background(), auth.Principal{UserID: user}, &kookboxv1.Vote{EntryId: entry, Choice: c})
}

func (f *pollFixture) mustVote(t *testing.T, user, entry string, c kookboxv1.VoteChoice) {
	t.Helper()
	if _, e := f.vote(user, entry, c); e != nil {
		t.Fatalf("%s votes %v on %s: %v", user, c, entry, e)
	}
}

func (f *pollFixture) upcoming(t *testing.T, i int) string {
	t.Helper()
	return stateOf(t, f.r).upcoming[i]
}

// settle lets timers fire and the actor drain its mailbox.
func (f *pollFixture) settle(t *testing.T, d time.Duration) {
	t.Helper()
	time.Sleep(d)
	synctest.Wait()
	stateOf(t, f.r)
}

func (f *pollFixture) startCue(t *testing.T) string {
	t.Helper()
	id := f.p.lastCue()
	f.p.send(PlayerEvent{Kind: Started, EntryID: id})
	stateOf(t, f.r)
	return id
}

const (
	keep = kookboxv1.VoteChoice_VOTE_CHOICE_KEEP
	skip = kookboxv1.VoteChoice_VOTE_CHOICE_SKIP
)

func describe(ev *kookboxv1.Event) string {
	switch b := ev.GetBody().(type) {
	case *kookboxv1.Event_QueueChanged:
		return fmt.Sprintf("Queue:%s:%s", strings.TrimPrefix(b.QueueChanged.GetReason().String(), "QUEUE_CHANGE_REASON_"), b.QueueChanged.GetByUserId())
	case *kookboxv1.Event_TrackChanged:
		return "Track:" + b.TrackChanged.GetEntry().GetId()
	case *kookboxv1.Event_PollStarted:
		return "PollStarted:" + b.PollStarted.GetEntryId()
	case *kookboxv1.Event_PollVote:
		return fmt.Sprintf("PollVote:%s:%s", b.PollVote.GetEntryId(), b.PollVote.GetUserId())
	case *kookboxv1.Event_PollEnded:
		return fmt.Sprintf("PollEnded:%s:%s", b.PollEnded.GetEntryId(), strings.TrimPrefix(b.PollEnded.GetPoll().GetOutcome().String(), "POLL_OUTCOME_"))
	case *kookboxv1.Event_PollCancelled:
		return "PollCancelled:" + b.PollCancelled.GetEntryId()
	case *kookboxv1.Event_Snapshot:
		return "Snapshot"
	}
	return fmt.Sprintf("%T", ev.GetBody())
}

// eventsSince describes the events after the first n, skipping filler top-ups.
func (f *pollFixture) eventsSince(n int) []string {
	f.sub.mu.Lock()
	defer f.sub.mu.Unlock()
	var out []string
	for _, ev := range f.sub.events[n:] {
		if d := describe(ev); d != "Queue:FILLER:" {
			out = append(out, d)
		}
	}
	return out
}

func (f *pollFixture) mark() int {
	f.sub.mu.Lock()
	defer f.sub.mu.Unlock()
	return len(f.sub.events)
}

func wantEvents(t *testing.T, got []string, want ...string) {
	t.Helper()
	if !slices.Equal(got, want) {
		t.Fatalf("events %q, want %q", got, want)
	}
}

func wantCode(t *testing.T, e *kookboxv1.Error, code kookboxv1.ErrorCode) {
	t.Helper()
	if e.GetCode() != code {
		t.Fatalf("error %v, want %v", e, code)
	}
}

// livePolls replays the subscriber's events into the polls a client would show for the entries still queued.
func livePolls(sub *subscriber) map[string]*kookboxv1.Poll {
	sub.mu.Lock()
	defer sub.mu.Unlock()
	polls := map[string]*kookboxv1.Poll{}
	set := func(qe *kookboxv1.QueueEntry) {
		if qe.GetPoll() != nil {
			polls[qe.GetId()] = proto.Clone(qe.GetPoll()).(*kookboxv1.Poll)
		}
	}
	for _, ev := range sub.events {
		switch b := ev.GetBody().(type) {
		case *kookboxv1.Event_Snapshot:
			clear(polls)
			set(b.Snapshot.GetNowPlaying())
			for _, qe := range b.Snapshot.GetQueue() {
				set(qe)
			}
		case *kookboxv1.Event_TrackChanged:
			set(b.TrackChanged.GetEntry())
		case *kookboxv1.Event_QueueChanged:
			for _, op := range b.QueueChanged.GetOps() {
				set(op.GetInsert().GetEntry())
				set(op.GetUpdate().GetEntry())
			}
		case *kookboxv1.Event_PollStarted:
			polls[b.PollStarted.GetEntryId()] = proto.Clone(b.PollStarted.GetPoll()).(*kookboxv1.Poll)
		case *kookboxv1.Event_PollVote:
			p := polls[b.PollVote.GetEntryId()]
			if b.PollVote.GetChoice() == keep {
				p.KeepUserIds = append(p.KeepUserIds, b.PollVote.GetUserId())
			} else {
				p.SkipUserIds = append(p.SkipUserIds, b.PollVote.GetUserId())
			}
		case *kookboxv1.Event_PollEnded:
			polls[b.PollEnded.GetEntryId()] = proto.Clone(b.PollEnded.GetPoll()).(*kookboxv1.Poll)
		case *kookboxv1.Event_PollCancelled:
			delete(polls, b.PollCancelled.GetEntryId())
		}
	}
	present := map[string]bool{sub.nowID: true}
	for _, id := range sub.queue {
		present[id] = true
	}
	for id := range polls {
		if !present[id] {
			delete(polls, id)
		}
	}
	return polls
}

func checkPolls(t *testing.T, f *pollFixture) map[string]*kookboxv1.Poll {
	t.Helper()
	checkModel(t, f.r, f.sub)
	fresh := &subscriber{}
	join(t, f.r, fresh, "", 0)
	f.r.Leave(fresh)
	live, snap := livePolls(f.sub), livePolls(fresh)
	if len(live) != len(snap) {
		t.Fatalf("live polls %v, snapshot polls %v", live, snap)
	}
	for id, p := range snap {
		if !proto.Equal(p, live[id]) {
			t.Fatalf("poll on %s: live %v, snapshot %v", id, live[id], p)
		}
	}
	return snap
}

func TestSkipUpcoming(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		target := f.upcoming(t, 1)
		n := f.mark()
		if e := f.skip("amy", target); e != nil {
			t.Fatal(e)
		}
		stateOf(t, f.r)
		wantEvents(t, f.eventsSince(n), "Queue:UPCOMING_TRACK_SKIPPED:amy")
		st := stateOf(t, f.r)
		if slices.Contains(st.upcoming, target) || len(st.upcoming) != 3 {
			t.Fatalf("queue %v after skipping %s", st.upcoming, target)
		}
		f.store.mu.Lock()
		drawn := f.store.drawn[3]
		f.store.mu.Unlock()
		if !drawn {
			t.Fatal("a skipped track must count as played")
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestSkipCurrentOnce(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		if e := f.skip("amy", f.head); e != nil {
			t.Fatal(e)
		}
		if e := f.skip("amy", f.head); e != nil {
			t.Fatalf("second skip: %v", e)
		}
		if err := f.r.Next(context.Background(), "dev:other"); err != nil {
			t.Fatal(err)
		}
		if !slices.Equal(f.p.skipped, []string{f.head}) {
			t.Fatalf("player skips %v, want one of %s", f.p.skipped, f.head)
		}
		n := f.mark()
		f.p.send(PlayerEvent{Kind: Ended, EntryID: f.head})
		next := f.startCue(t)
		wantEvents(t, f.eventsSince(n), "Track:"+next, "Queue:TRACK_SKIPPED:amy")
		checkModel(t, f.r, f.sub)
	})
}

func TestSkipRefusals(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		wantCode(t, f.skip("", f.head), kookboxv1.ErrorCode_ERROR_CODE_DENIED)
		wantCode(t, f.skip("cat", f.head), kookboxv1.ErrorCode_ERROR_CODE_DENIED)
		wantCode(t, f.skip("amy", ""), kookboxv1.ErrorCode_ERROR_CODE_INVALID)
		wantCode(t, f.skip("amy", "999"), kookboxv1.ErrorCode_ERROR_CODE_CONFLICT)
		if len(f.p.skipped) != 0 {
			t.Fatalf("player skipped %v", f.p.skipped)
		}
	})
}

func TestSkipLockedRequest(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		res, e := f.r.Request(context.Background(), auth.Principal{UserID: "amy"},
			&kookboxv1.Request{Locked: true, Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: "8"}}})
		if e != nil {
			t.Fatal(e)
		}
		id := res.GetEntryIds()[0]
		_, e = f.vote("amy", id, skip)
		wantCode(t, e, kookboxv1.ErrorCode_ERROR_CODE_DENIED)
		if e := f.skip("amy", id); e != nil {
			t.Fatalf("skipping a locked request: %v", e)
		}
		if slices.Contains(stateOf(t, f.r).upcoming, id) {
			t.Fatal("locked request still queued after a skip")
		}
	})
}

func TestVoteStartAndJoin(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		target := f.upcoming(t, 0)
		_, e := f.vote("", target, skip)
		wantCode(t, e, kookboxv1.ErrorCode_ERROR_CODE_DENIED)
		_, e = f.vote("amy", target, kookboxv1.VoteChoice_VOTE_CHOICE_UNSPECIFIED)
		wantCode(t, e, kookboxv1.ErrorCode_ERROR_CODE_INVALID)
		_, e = f.vote("bob", target, skip)
		wantCode(t, e, kookboxv1.ErrorCode_ERROR_CODE_DENIED)
		_, e = f.vote("amy", target, keep)
		wantCode(t, e, kookboxv1.ErrorCode_ERROR_CODE_INVALID)
		_, e = f.vote("amy", "999", skip)
		wantCode(t, e, kookboxv1.ErrorCode_ERROR_CODE_CONFLICT)

		n := f.mark()
		res, e := f.vote("amy", target, skip)
		if e != nil || !res.GetStarted() {
			t.Fatalf("start: %v %v", res, e)
		}
		res, e = f.vote("bob", target, keep)
		if e != nil || res.GetStarted() {
			t.Fatalf("bob joins without the Vote permission: %v %v", res, e)
		}
		_, e = f.vote("amy", target, keep)
		wantCode(t, e, kookboxv1.ErrorCode_ERROR_CODE_CONFLICT)
		wantEvents(t, f.eventsSince(n), "PollStarted:"+target, "PollVote:"+target+":bob")

		p := checkPolls(t, f)[target]
		if p.GetStartedByUserId() != "amy" || !slices.Equal(p.GetSkipUserIds(), []string{"amy"}) || !slices.Equal(p.GetKeepUserIds(), []string{"bob"}) ||
			p.GetDurationMs() != 30000 || p.GetOutcome() != kookboxv1.PollOutcome_POLL_OUTCOME_UNSPECIFIED {
			t.Fatalf("poll %v", p)
		}
	})
}

func TestLoneSkipVotesOffAFiller(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		target := f.upcoming(t, 0)
		f.mustVote(t, "cat", target, skip)
		n := f.mark()
		f.settle(t, 29*time.Second)
		wantEvents(t, f.eventsSince(n))
		f.settle(t, time.Second)
		wantEvents(t, f.eventsSince(n), "PollEnded:"+target+":VOTED_OFF", "Queue:UPCOMING_TRACK_VOTED:cat")
		if slices.Contains(stateOf(t, f.r).upcoming, target) {
			t.Fatal("voted-off filler still queued")
		}
		f.store.mu.Lock()
		drawn := f.store.drawn[2]
		f.store.mu.Unlock()
		if !drawn {
			t.Fatal("a voted-off track must count as played")
		}
		checkPolls(t, f)
	})
}

func TestLoneObjectionToARequestTies(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		res, e := f.r.Request(context.Background(), auth.Principal{UserID: "bob"}, trackReq(7))
		if e != nil {
			t.Fatal(e)
		}
		target := res.GetEntryIds()[0]
		f.mustVote(t, "cat", target, skip)
		f.settle(t, 30*time.Second)
		if !slices.Contains(stateOf(t, f.r).upcoming, target) {
			t.Fatal("a tied poll removed the request")
		}
		p := checkPolls(t, f)[target]
		if p.GetOutcome() != kookboxv1.PollOutcome_POLL_OUTCOME_TIED {
			t.Fatalf("outcome %v", p.GetOutcome())
		}
		_, e = f.vote("amy", target, skip)
		wantCode(t, e, kookboxv1.ErrorCode_ERROR_CODE_CONFLICT)
	})
}

func TestRequesterIsOutvoted(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{PollDuration: 5 * time.Second})
		res, e := f.r.Request(context.Background(), auth.Principal{UserID: "bob"}, trackReq(7))
		if e != nil {
			t.Fatal(e)
		}
		target := res.GetEntryIds()[0]
		f.mustVote(t, "cat", target, skip)
		f.mustVote(t, "amy", target, skip)
		f.settle(t, 5*time.Second)
		if slices.Contains(stateOf(t, f.r).upcoming, target) {
			t.Fatal("two votes against the requester did not vote it off")
		}
	})
}

func TestVoteOffCurrent(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		f.mustVote(t, "cat", f.head, skip)
		f.settle(t, 30*time.Second)
		if e := f.skip("amy", f.head); e != nil {
			t.Fatal(e)
		}
		if !slices.Equal(f.p.skipped, []string{f.head}) {
			t.Fatalf("player skips %v", f.p.skipped)
		}
		n := f.mark()
		f.p.send(PlayerEvent{Kind: Ended, EntryID: f.head})
		next := f.startCue(t)
		wantEvents(t, f.eventsSince(n), "Track:"+next, "Queue:TRACK_VOTED:cat")
		checkPolls(t, f)
	})
}

func TestTrackChangeCancelsThePoll(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		next := f.upcoming(t, 0)
		f.mustVote(t, "cat", f.head, skip)
		f.mustVote(t, "amy", next, skip)
		n := f.mark()
		f.p.send(PlayerEvent{Kind: Ended, EntryID: f.head})
		f.startCue(t)
		wantEvents(t, f.eventsSince(n), "PollCancelled:"+f.head, "Track:"+next, "Queue:TRACK_PLAYING_CHANGED:")
		if checkPolls(t, f)[next] == nil {
			t.Fatal("the poll on the new current track was lost")
		}
		n = f.mark()
		f.settle(t, 30*time.Second)
		wantEvents(t, f.eventsSince(n), "PollEnded:"+next+":VOTED_OFF")
		if !slices.Equal(f.p.skipped, []string{next}) {
			t.Fatalf("player skips %v", f.p.skipped)
		}
	})
}

func TestManualSkipCancelsThePoll(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		target := f.upcoming(t, 0)
		f.mustVote(t, "cat", target, skip)
		n := f.mark()
		if e := f.skip("amy", target); e != nil {
			t.Fatal(e)
		}
		f.settle(t, 30*time.Second)
		wantEvents(t, f.eventsSince(n), "PollCancelled:"+target, "Queue:UPCOMING_TRACK_SKIPPED:amy")
	})
}

func TestRequestingAPolledFillerCancelsThePoll(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		target := f.upcoming(t, 1)
		f.mustVote(t, "cat", target, skip)
		n := f.mark()
		res, e := f.r.Request(context.Background(), auth.Principal{UserID: "bob"}, trackReq(3))
		if e != nil || res.GetEntryIds()[0] != target {
			t.Fatalf("request: %v %v (want entry %s)", res, e, target)
		}
		f.settle(t, 30*time.Second)
		wantEvents(t, f.eventsSince(n), "PollCancelled:"+target,
			"Queue:UPCOMING_REPLACED_WITH_REQUEST:bob", "Queue:TRACK_REQUESTED:bob")
		res2, e := f.vote("cat", target, skip)
		if e != nil || !res2.GetStarted() {
			t.Fatalf("a new poll on the request: %v %v", res2, e)
		}
		if p := checkPolls(t, f)[target]; !slices.Equal(p.GetKeepUserIds(), []string{"bob"}) {
			t.Fatalf("poll %v: want the requester's keep vote", p)
		}
	})
}

func TestSimultaneousPolls(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		a, b := f.upcoming(t, 0), f.upcoming(t, 1)
		f.mustVote(t, "cat", a, skip)
		f.settle(t, 10*time.Second)
		f.mustVote(t, "amy", b, skip)
		f.mustVote(t, "bob", b, keep)
		n := f.mark()
		f.settle(t, 20*time.Second)
		wantEvents(t, f.eventsSince(n), "PollEnded:"+a+":VOTED_OFF", "Queue:UPCOMING_TRACK_VOTED:cat")
		f.settle(t, 10*time.Second)
		wantEvents(t, f.eventsSince(n), "PollEnded:"+a+":VOTED_OFF", "Queue:UPCOMING_TRACK_VOTED:cat", "PollEnded:"+b+":TIED")
		checkPolls(t, f)
	})
}

func TestVotesCloseAtTheDeadline(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		target := f.upcoming(t, 0)
		f.mustVote(t, "cat", target, skip)
		f.r.do(func() { f.r.polls[target].timer.Stop() })
		f.settle(t, 30*time.Second)
		_, e := f.vote("amy", target, keep)
		wantCode(t, e, kookboxv1.ErrorCode_ERROR_CODE_CONFLICT)
	})
}

func TestFailedVoteOffCancelsThePoll(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		target := f.upcoming(t, 0)
		f.mustVote(t, "cat", target, skip)
		f.store.mu.Lock()
		f.store.panicOn = "commit"
		f.store.mu.Unlock()
		n := f.mark()
		f.settle(t, 30*time.Second)
		got := f.eventsSince(n)
		if len(got) == 0 || got[0] != "PollCancelled:"+target || slices.ContainsFunc(got, func(s string) bool { return strings.HasPrefix(s, "PollEnded") || strings.Contains(s, "VOTED") }) {
			t.Fatalf("events %q: want a cancellation and no vote-off", got)
		}
		if !slices.Contains(stateOf(t, f.r).upcoming, target) {
			t.Fatal("entry removed although the commit failed")
		}
		f.r.do(func() {
			if len(f.r.polls) != 0 {
				t.Errorf("polls left: %v", f.r.polls)
			}
		})
	})
}

func TestSkipAndVoteOnAClosedRoom(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		target := f.upcoming(t, 0)
		f.mustVote(t, "cat", target, skip)
		f.cancel()
		<-f.r.Done()
		wantCode(t, f.skip("amy", target), kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE)
		_, e := f.vote("amy", target, keep)
		wantCode(t, e, kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE)
		time.Sleep(time.Minute)
		synctest.Wait()
	})
}

func TestSkipTheUnstartedHead(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		store, p, sub := newMemStore(8, song), &scriptedPlayer{}, &subscriber{}
		store.queue = []*Entry{{ID: 1, Track: store.tracks[5], Kind: Filler}}
		store.nextID = 1
		r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: 3, Permissions: pollPerms})
		join(t, r, sub, "", 0)
		if st := stateOf(t, r); st.head != "1" || p.lastCue() != "1" {
			t.Fatalf("head %s cue %s: want the restored head cued", st.head, p.lastCue())
		}
		if _, e := r.Skip(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.Skip{EntryId: "1"}); e != nil {
			t.Fatal(e)
		}
		st := stateOf(t, r)
		if st.head != "" || p.lastCue() != st.upcoming[0] || len(p.skipped) != 0 {
			t.Fatalf("head %q cue %s skips %v; want no head and the next entry cued", st.head, p.lastCue(), p.skipped)
		}
		store.mu.Lock()
		drawn := store.drawn[5]
		store.mu.Unlock()
		if !drawn {
			t.Fatal("a skipped head must count as played")
		}
		checkModel(t, r, sub)
	})
}

func TestNoVoteWhileTheTrackIsBeingSkipped(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		if e := f.skip("amy", f.head); e != nil {
			t.Fatal(e)
		}
		_, e := f.vote("cat", f.head, skip)
		wantCode(t, e, kookboxv1.ErrorCode_ERROR_CODE_CONFLICT)
	})
}

func TestFailedSkipKeepsThePoll(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		target := f.upcoming(t, 0)
		f.mustVote(t, "cat", target, skip)
		f.store.mu.Lock()
		f.store.panicOn = "commit"
		f.store.mu.Unlock()
		wantCode(t, f.skip("amy", target), kookboxv1.ErrorCode_ERROR_CODE_INTERNAL)
		if checkPolls(t, f)[target] == nil {
			t.Fatal("a failed skip dropped the poll")
		}
		f.settle(t, 30*time.Second)
		if slices.Contains(stateOf(t, f.r).upcoming, target) {
			t.Fatal("the surviving poll did not vote the filler off")
		}
	})
}

func TestVotedOffHeadIsNotReplayedAfterRecovery(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		f.mustVote(t, "cat", f.head, skip)
		f.settle(t, 30*time.Second)
		if e := f.skip("amy", f.head); e != nil {
			t.Fatal(e)
		}
		f.store.mu.Lock()
		f.store.panicOn = "commit"
		delete(f.store.drawn, 1)
		f.store.mu.Unlock()
		f.p.send(PlayerEvent{Kind: Ended, EntryID: f.head})
		st := stateOf(t, f.r)
		f.store.mu.Lock()
		redrawn := f.store.drawn[1]
		f.store.mu.Unlock()
		if redrawn {
			t.Fatal("recovery marked the voted-off track played a second time")
		}
		if st.head == f.head || f.p.lastCue() == f.head {
			t.Fatalf("head %s cue %s: the voted-off track is back", st.head, f.p.lastCue())
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestEndGraceSnapshotKeepsTheOutcome(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{EndGrace: time.Minute})
		f.mustVote(t, "cat", f.head, skip)
		f.settle(t, 30*time.Second)
		f.p.send(PlayerEvent{Kind: Ended, EntryID: f.head})
		stateOf(t, f.r)
		fresh := &subscriber{}
		join(t, f.r, fresh, "", 0)
		snap, live := livePolls(fresh)[f.head], livePolls(f.sub)[f.head]
		if snap.GetOutcome() != kookboxv1.PollOutcome_POLL_OUTCOME_VOTED_OFF || !proto.Equal(snap, live) {
			t.Fatalf("during end grace: snapshot poll %v, live poll %v", snap, live)
		}
	})
}

func lastEnding(t *testing.T, sub *subscriber) *kookboxv1.TrackEnding {
	t.Helper()
	tcs := sub.trackChanges()
	if len(tcs) == 0 {
		t.Fatal("no TrackChanged")
	}
	return tcs[len(tcs)-1].GetTrackChanged().GetPrevious()
}

func TestTrackEndingSaysHowTheLastTrackLeft(t *testing.T) {
	names := func(id string) string { return map[string]string{"amy": "Amy"}[id] }
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{Names: names})
		first := f.head
		f.p.send(PlayerEvent{Kind: Ended, EntryID: first, Elapsed: 3 * time.Minute, OnStream: true, Pos: 4 * time.Minute})
		second := f.startCue(t)
		end := lastEnding(t, f.sub)
		if end.GetEntryId() != first || end.GetReason() != kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_PLAYING_CHANGED ||
			end.GetByUserId() != "" || end.GetElapsedMs() != 180000 {
			t.Fatalf("played out: %v", end)
		}

		if e := f.skip("amy", second); e != nil {
			t.Fatal(e)
		}
		f.p.send(PlayerEvent{Kind: Ended, EntryID: second, Elapsed: 42 * time.Second, OnStream: true, Pos: 5 * time.Minute})
		f.startCue(t)
		end = lastEnding(t, f.sub)
		if end.GetEntryId() != second || end.GetReason() != kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_SKIPPED ||
			end.GetByUserId() != "amy" || end.GetByName() != "Amy" || end.GetElapsedMs() != 42000 {
			t.Fatalf("skipped: %v", end)
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestTrackEndingSurvivesGoingIdle(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		if e := f.skip("amy", f.head); e != nil {
			t.Fatal(e)
		}
		f.p.send(PlayerEvent{Kind: Ended, EntryID: f.head})
		f.settle(t, 2*DefaultEndGrace)
		end := lastEnding(t, f.sub)
		tcs := f.sub.trackChanges()
		if tcs[len(tcs)-1].GetTrackChanged().GetEntry() != nil {
			t.Fatal("expected an empty TrackChanged")
		}
		if end.GetEntryId() != f.head || end.GetReason() != kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_SKIPPED ||
			end.GetByUserId() != "amy" || end.ElapsedMs != nil {
			t.Fatalf("idle after a skip: %v", end)
		}
	})
}

func TestTrackEndingReportsAFailedTrack(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := pollRoom(t, Config{})
		first := f.head
		f.p.send(PlayerEvent{Kind: Ended, EntryID: first, Elapsed: 10 * time.Second, OnStream: true, Pos: time.Minute, Err: errors.New("decode")})
		f.startCue(t)
		end := lastEnding(t, f.sub)
		if end.GetEntryId() != first || end.GetReason() != kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_ERRORED || end.GetElapsedMs() != 10000 {
			t.Fatalf("failed: %v", end)
		}
	})
}

func TestHeadReasonNamesThePlayingSlot(t *testing.T) {
	for in, want := range map[kookboxv1.QueueChangeReason]kookboxv1.QueueChangeReason{
		kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UPCOMING_TRACK_SKIPPED: kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_SKIPPED,
		kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UPCOMING_TRACK_VOTED:   kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_VOTED,
		kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_BANNED:           kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_BANNED,
	} {
		if got := headReason(in); got != want {
			t.Errorf("headReason(%v) = %v, want %v", in, got, want)
		}
	}
}
