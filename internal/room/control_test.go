package room

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"sync"
	"testing"
	"testing/synctest"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/rules"
)

var ctrlPerms = userPerms{
	"amy": {rules.Transport: true, rules.Volume: true, rules.BanUser: true, rules.BanTrack: true, rules.RequestTrack: true,
		rules.RequestAlbum: true, rules.Skip: true, rules.Vote: true},
	"bob": {rules.RequestTrack: true, rules.RequestAlbum: true, rules.Vote: true, rules.Transport: true, rules.BanUser: true},
}

func ctrlRoom(t *testing.T, store *memStore) *pollFixture {
	t.Helper()
	if store == nil {
		store = newMemStore(8, song)
	}
	f := &pollFixture{store: store, p: &scriptedPlayer{}, sub: &subscriber{}}
	f.r, f.cancel = startRoom(t, Config{Store: f.store, Players: f.p.factory(), Upcoming: 3, Permissions: ctrlPerms})
	join(t, f.r, f.sub, "", 0)
	f.head = startCued(t, f.r, f.p)
	return f
}

func (f *pollFixture) trackOf(t *testing.T, key string) int64 {
	t.Helper()
	var id int64
	f.r.do(func() {
		if e := f.r.entry(key); e != nil {
			id = e.Track.ID
		}
	})
	if id == 0 {
		t.Fatalf("no entry %s", key)
	}
	return id
}

func (f *pollFixture) snapshot(t *testing.T) *kookboxv1.Snapshot {
	t.Helper()
	sub := &subscriber{}
	join(t, f.r, sub, "", 0)
	sub.mu.Lock()
	defer sub.mu.Unlock()
	return sub.events[0].GetSnapshot()
}

func userTarget(u string) *kookboxv1.BanTarget {
	return &kookboxv1.BanTarget{Target: &kookboxv1.BanTarget_UserId{UserId: u}}
}

func trackTarget(id int64) *kookboxv1.BanTarget {
	return &kookboxv1.BanTarget{Target: &kookboxv1.BanTarget_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: fmt.Sprint(id)}}}
}

func (f *pollFixture) ban(by string, target *kookboxv1.BanTarget, until time.Duration) *kookboxv1.Error {
	req := &kookboxv1.Ban{Target: target}
	if until != 0 {
		ms := time.Now().Add(until).UnixMilli()
		req.UntilUnixMs = &ms
	}
	_, e := f.r.Ban(context.Background(), auth.Principal{UserID: by}, req)
	return e
}

func (f *pollFixture) requestAs(user string, trackID int64) *kookboxv1.Error {
	_, e := f.r.Request(context.Background(), auth.Principal{UserID: user},
		&kookboxv1.Request{Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: fmt.Sprint(trackID)}}})
	return e
}

func code(e *kookboxv1.Error) kookboxv1.ErrorCode { return e.GetCode() }

const (
	banned   = kookboxv1.ErrorCode_ERROR_CODE_BANNED
	denied   = kookboxv1.ErrorCode_ERROR_CODE_DENIED
	invalid  = kookboxv1.ErrorCode_ERROR_CODE_INVALID
	conflict = kookboxv1.ErrorCode_ERROR_CODE_CONFLICT
)

func TestTransportPausesAndResumesWithAttribution(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, nil)
		set := func(user string, paused bool) *kookboxv1.Error {
			_, e := f.r.SetTransport(context.Background(), auth.Principal{UserID: user}, &kookboxv1.SetTransport{Paused: paused})
			return e
		}
		n := f.mark()
		if e := set("amy", true); e != nil {
			t.Fatal(e)
		}
		if e := set("amy", true); e != nil {
			t.Fatalf("repeat pause: %v", e)
		}
		if paused, _ := f.p.state(); !paused {
			t.Fatal("player not paused")
		}
		if !f.snapshot(t).GetPaused() {
			t.Fatal("snapshot not paused")
		}
		if e := set("", false); code(e) != denied {
			t.Fatalf("anonymous resume: %v", e)
		}
		if e := set("cat", false); code(e) != denied {
			t.Fatalf("resume without permission: %v", e)
		}
		if e := set("bob", false); e != nil {
			t.Fatal(e)
		}
		if paused, _ := f.p.state(); paused {
			t.Fatal("player still paused")
		}
		var got []string
		f.sub.mu.Lock()
		for _, ev := range f.sub.events[n:] {
			if tc := ev.GetTransportChanged(); tc != nil {
				got = append(got, fmt.Sprintf("%v:%s", tc.GetPaused(), tc.GetByUserId()))
			}
		}
		f.sub.mu.Unlock()
		if want := []string{"true:amy", "false:bob"}; !slices.Equal(got, want) {
			t.Fatalf("transport events %v, want %v", got, want)
		}
	})
}

func TestVolumeIsValidatedAttributedAndPersisted(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		store := newMemStore(8, song)
		store.volume = 20
		f := ctrlRoom(t, store)
		if _, v := f.p.state(); v != 20 {
			t.Fatalf("player volume at load %d, want 20", v)
		}
		set := func(user string, v uint32) *kookboxv1.Error {
			_, e := f.r.SetVolume(context.Background(), auth.Principal{UserID: user}, &kookboxv1.SetVolume{Volume: v})
			return e
		}
		if e := set("amy", 101); code(e) != invalid {
			t.Fatalf("volume 101: %v", e)
		}
		if e := set("bob", 30); code(e) != denied {
			t.Fatalf("volume without permission: %v", e)
		}
		n := f.mark()
		if e := set("amy", 0); e != nil {
			t.Fatal(e)
		}
		if _, v := f.p.state(); v != 0 || store.volume != 0 {
			t.Fatalf("player %d store %d, want 0", v, store.volume)
		}
		if s := f.snapshot(t); s.Volume == nil || s.GetVolume() != 0 {
			t.Fatalf("snapshot volume %v", s.Volume)
		}
		f.sub.mu.Lock()
		vc := f.sub.events[n].GetVolumeChanged()
		f.sub.mu.Unlock()
		if vc.GetVolume() != 0 || vc.GetByUserId() != "amy" {
			t.Fatalf("VolumeChanged %v", vc)
		}
	})
}

func TestUserBanBlocksCommandsUntilItExpires(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, nil)
		if e := f.ban("amy", userTarget("bob"), time.Minute); e != nil {
			t.Fatal(e)
		}
		until := time.Now().Add(time.Minute).UnixMilli()
		e := f.requestAs("bob", 8)
		if code(e) != banned || e.GetRetryAtUnixMs() != until {
			t.Fatalf("banned request: %v", e)
		}
		if _, e := f.vote("bob", f.upcoming(t, 0), skip); code(e) != banned {
			t.Fatalf("banned vote: %v", e)
		}
		if _, e := f.r.SetTransport(context.Background(), auth.Principal{UserID: "bob"}, &kookboxv1.SetTransport{Paused: true}); code(e) != banned {
			t.Fatalf("banned transport: %v", e)
		}
		if e := f.ban("bob", userTarget("amy"), 0); code(e) != banned {
			t.Fatalf("banned user banning: %v", e)
		}
		if bans := f.snapshot(t).GetBans(); len(bans) != 1 || bans[0].GetTarget().GetUserId() != "bob" || bans[0].GetUntilUnixMs() != until {
			t.Fatalf("snapshot bans %v", bans)
		}
		n := f.mark()
		f.settle(t, time.Minute)
		f.sub.mu.Lock()
		var ub *kookboxv1.Unbanned
		for _, ev := range f.sub.events[n:] {
			if u := ev.GetUnbanned(); u != nil {
				ub = u
			}
		}
		f.sub.mu.Unlock()
		if ub.GetTarget().GetUserId() != "bob" || ub.GetByUserId() != "" {
			t.Fatalf("expiry Unbanned %v", ub)
		}
		if e := f.requestAs("bob", 8); e != nil {
			t.Fatalf("request after expiry: %v", e)
		}
		if len(f.snapshot(t).GetBans()) != 0 {
			t.Fatal("expired ban still in snapshot")
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestPermanentBanLastsUntilLifted(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, nil)
		if e := f.ban("amy", userTarget("bob"), 0); e != nil {
			t.Fatal(e)
		}
		f.settle(t, 24*time.Hour)
		e := f.requestAs("bob", 8)
		if code(e) != banned || e.RetryAtUnixMs != nil {
			t.Fatalf("permanent ban: %v", e)
		}
		unban := func(by string) *kookboxv1.Error {
			_, e := f.r.Unban(context.Background(), auth.Principal{UserID: by}, &kookboxv1.Unban{Target: userTarget("bob")})
			return e
		}
		if e := unban("amy"); e != nil {
			t.Fatal(e)
		}
		if e := unban("amy"); code(e) != conflict {
			t.Fatalf("unban twice: %v", e)
		}
		if e := f.requestAs("bob", 8); e != nil {
			t.Fatalf("request after unban: %v", e)
		}
	})
}

func TestBanValidation(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, nil)
		for _, c := range []struct {
			name  string
			by    string
			t     *kookboxv1.BanTarget
			until time.Duration
			want  kookboxv1.ErrorCode
		}{
			{"self", "amy", userTarget("amy"), 0, invalid},
			{"past", "amy", userTarget("bob"), -time.Second, invalid},
			{"no target", "amy", &kookboxv1.BanTarget{}, 0, invalid},
			{"unknown track", "amy", trackTarget(99), 0, invalid},
			{"track without permission", "bob", trackTarget(1), 0, denied},
			{"user without permission", "cat", userTarget("bob"), 0, denied},
			{"anonymous", "", userTarget("bob"), 0, denied},
		} {
			if e := f.ban(c.by, c.t, c.until); code(e) != c.want {
				t.Errorf("%s: %v, want %v", c.name, e, c.want)
			}
		}
	})
}

func TestTrackBanRemovesQueuedCopiesButNotThePlayingTrack(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, nil)
		playing := f.trackOf(t, f.head)
		if e := f.ban("amy", trackTarget(playing), 0); e != nil {
			t.Fatal(e)
		}
		if st := stateOf(t, f.r); st.head != f.head {
			t.Fatal("banning the playing track stopped it")
		}
		target := f.upcoming(t, 1)
		track := f.trackOf(t, target)
		if _, e := f.vote("amy", target, skip); e != nil {
			t.Fatal(e)
		}
		n := f.mark()
		if e := f.ban("amy", trackTarget(track), 0); e != nil {
			t.Fatal(e)
		}
		stateOf(t, f.r)
		got := f.eventsSince(n)
		want := []string{"*kookboxv1.Event_Banned", "PollCancelled:" + target, "Queue:TRACK_BANNED:amy"}
		if !slices.Equal(got, want) {
			t.Fatalf("events %v, want %v", got, want)
		}
		if st := stateOf(t, f.r); slices.Contains(st.upcoming, target) || len(st.upcoming) != 3 {
			t.Fatalf("queue after ban %v", st.upcoming)
		}
		if e := f.requestAs("amy", track); code(e) != banned {
			t.Fatalf("request banned track: %v", e)
		}
		if e := f.requestAs("amy", playing); code(e) != banned {
			t.Fatalf("banned beats playing conflict: %v", e)
		}
		for range 6 {
			f.startCue(t)
		}
		f.r.do(func() {
			for _, e := range withHead(f.r.head, f.r.upcoming) {
				if e.Track.ID == track || e.Track.ID == playing && e.key() != f.head {
					t.Errorf("banned track %d drawn again", e.Track.ID)
				}
			}
		})
		checkModel(t, f.r, f.sub)
	})
}

func TestAlbumRequestDropsBannedTracks(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		store := newMemStore(12, song)
		store.setAlbum(7, 9, 10, 11)
		f := ctrlRoom(t, store)
		album := func() (*kookboxv1.RequestResult, *kookboxv1.Error) {
			return f.r.Request(context.Background(), auth.Principal{UserID: "amy"},
				&kookboxv1.Request{Target: &kookboxv1.Request_Album{Album: &kookboxv1.AlbumRef{Source: "local", Id: "7"}}})
		}
		for _, b := range []struct {
			id    int64
			until time.Duration
		}{{9, 0}, {10, 2 * time.Minute}, {11, time.Minute}} {
			if e := f.ban("amy", trackTarget(b.id), b.until); e != nil {
				t.Fatal(e)
			}
		}
		_, e := album()
		if code(e) != banned || e.GetRetryAtUnixMs() != time.Now().Add(time.Minute).UnixMilli() {
			t.Fatalf("all-banned album: %v", e)
		}
		f.settle(t, time.Minute)
		res, e := album()
		if e != nil || len(res.GetEntryIds()) != 1 || f.trackOf(t, res.GetEntryIds()[0]) != 11 {
			t.Fatalf("album after one ban lapsed: %v %v", res, e)
		}
	})
}

func TestBanningTheCuedHeadRecues(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		store := newMemStore(8, song)
		first := ctrlRoom(t, store)
		first.cancel()
		<-first.r.Done()

		p := &scriptedPlayer{}
		r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: 3, Permissions: ctrlPerms})
		f := &pollFixture{r: r, store: store, p: p, sub: &subscriber{}}
		join(t, r, f.sub, "", 0)
		head := stateOf(t, r).head
		if head == "" || p.lastCue() != head {
			t.Fatalf("restored head %q cue %q", head, p.lastCue())
		}
		if e := f.ban("amy", trackTarget(f.trackOf(t, head)), 0); e != nil {
			t.Fatal(e)
		}
		st := stateOf(t, r)
		if st.head != "" || p.lastCue() == head || p.lastCue() != st.upcoming[0] {
			t.Fatalf("head %q cue %q upcoming %v", st.head, p.lastCue(), st.upcoming)
		}
		p.send(PlayerEvent{Kind: Started, EntryID: head})
		stateOf(t, r)
		if !slices.Contains(p.skipped, head) {
			t.Fatal("late start of the banned head was not skipped")
		}
		checkModel(t, r, f.sub)
	})
}

func TestBanExpiryRefillsAnEmptyQueue(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, newMemStore(4, song))
		for id := int64(1); id <= 4; id++ {
			if e := f.ban("amy", trackTarget(id), time.Minute); e != nil {
				t.Fatal(e)
			}
		}
		if st := stateOf(t, f.r); len(st.upcoming) != 0 {
			t.Fatalf("queue with every track banned %v", st.upcoming)
		}
		f.settle(t, time.Minute)
		if st := stateOf(t, f.r); len(st.upcoming) != 3 || f.p.lastCue() != st.upcoming[0] {
			t.Fatalf("after expiry queue %v cue %q", st.upcoming, f.p.lastCue())
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestBansSurviveARestart(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		store := newMemStore(8, song)
		f := ctrlRoom(t, store)
		if e := f.ban("amy", userTarget("bob"), 0); e != nil {
			t.Fatal(e)
		}
		if e := f.ban("amy", userTarget("cat"), time.Minute); e != nil {
			t.Fatal(e)
		}
		f.cancel()
		<-f.r.Done()
		time.Sleep(2 * time.Minute)

		g := ctrlRoom(t, store)
		bans := g.snapshot(t).GetBans()
		if len(bans) != 1 || bans[0].GetTarget().GetUserId() != "bob" || bans[0].GetByUserId() != "amy" {
			t.Fatalf("bans after restart %v", bans)
		}
		if len(store.bans) != 1 {
			t.Fatalf("expired ban still stored: %v", store.bans)
		}
		if e := g.requestAs("bob", 8); code(e) != banned {
			t.Fatalf("bob after restart: %v", e)
		}
	})
}

func TestStallIsSurfacedAndCleared(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, nil)
		n := f.mark()
		f.p.send(PlayerEvent{Kind: Stalled, EntryID: f.upcoming(t, 0)})
		f.p.send(PlayerEvent{Kind: Stalled, EntryID: f.head, Pos: 2 * time.Second, OnStream: true})
		f.p.send(PlayerEvent{Kind: Stalled, EntryID: f.head})
		stateOf(t, f.r)
		if !f.snapshot(t).GetStalled() {
			t.Fatal("snapshot not stalled")
		}
		f.p.send(PlayerEvent{Kind: Ended, EntryID: f.head})
		stateOf(t, f.r)
		if f.snapshot(t).GetStalled() {
			t.Fatal("stall outlived its track")
		}
		var got []string
		f.sub.mu.Lock()
		for _, ev := range f.sub.events[n:] {
			if s := ev.GetStallChanged(); s != nil {
				got = append(got, fmt.Sprintf("%s:%v:%d", s.GetEntryId(), s.GetStalled(), s.GetAtStreamPosMs()))
			}
		}
		f.sub.mu.Unlock()
		if want := []string{f.head + ":true:2000", f.head + ":false:0"}; !slices.Equal(got, want) {
			t.Fatalf("stall events %v, want %v", got, want)
		}
	})
}

type eventLog struct {
	mu  sync.Mutex
	evs []string
}

func (l *eventLog) add(ev PlayerEvent) {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.evs = append(l.evs, fmt.Sprintf("%d:%s", ev.Kind, ev.EntryID))
}

func (l *eventLog) get() []string {
	l.mu.Lock()
	defer l.mu.Unlock()
	return slices.Clone(l.evs)
}

func TestTimerPlayerPauseKeepsTheRemainder(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		rec := &eventLog{}
		p := NewTimerPlayer(rec.add)
		defer p.Stop()
		p.Cue(&Item{EntryID: "a", Track: Track{Duration: time.Minute}})
		time.Sleep(20 * time.Second)
		p.Pause()
		p.Cue(&Item{EntryID: "b", Track: Track{Duration: time.Minute}})
		time.Sleep(time.Hour)
		p.Resume()
		time.Sleep(39 * time.Second)
		synctest.Wait()
		if evs := rec.get(); len(evs) != 3 {
			t.Fatalf("a ended early: %v", evs)
		}
		time.Sleep(time.Second)
		synctest.Wait()
		if evs, want := rec.get(), []string{"1:a", "6:a", "7:a", "2:a", "1:b"}; !slices.Equal(evs, want) {
			t.Fatalf("events %v, want %v", evs, want)
		}
	})
}

func TestTimerPlayerSkipWhilePausedHoldsTheCue(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		rec := &eventLog{}
		p := NewTimerPlayer(rec.add)
		defer p.Stop()
		p.Cue(&Item{EntryID: "a", Track: Track{Duration: time.Minute}})
		p.Cue(&Item{EntryID: "b", Track: Track{Duration: time.Minute}})
		p.Pause()
		p.Skip("a")
		p.Skip("a")
		time.Sleep(time.Hour)
		synctest.Wait()
		if evs, want := rec.get(), []string{"1:a", "6:a", "2:a"}; !slices.Equal(evs, want) {
			t.Fatalf("while paused %v, want %v", evs, want)
		}
		p.Resume()
		time.Sleep(time.Minute)
		synctest.Wait()
		if evs, want := rec.get(), []string{"1:a", "6:a", "2:a", "7:", "1:b", "2:b"}; !slices.Equal(evs, want) {
			t.Fatalf("after resume %v, want %v", evs, want)
		}
	})
}

func TestUnbanMatchesTheTrackSource(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, nil)
		if e := f.ban("amy", trackTarget(8), 0); e != nil {
			t.Fatal(e)
		}
		unban := func(source string) *kookboxv1.Error {
			_, e := f.r.Unban(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.Unban{Target: &kookboxv1.BanTarget{
				Target: &kookboxv1.BanTarget_Track{Track: &kookboxv1.TrackRef{Source: source, Id: "8"}},
			}})
			return e
		}
		if e := unban("spotify"); code(e) != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
			t.Fatalf("unban from another source: %v", e)
		}
		if e := unban("local"); e != nil {
			t.Fatal(e)
		}
	})
}

func TestBanThatLapsesInTheMailboxChangesNothing(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, nil)
		before := stateOf(t, f.r).upcoming
		track := f.trackOf(t, before[0])
		release := make(chan struct{})
		go f.r.do(func() { <-release })
		synctest.Wait()
		done := make(chan *kookboxv1.Error)
		go func() { done <- f.ban("amy", trackTarget(track), time.Second) }()
		synctest.Wait()
		time.Sleep(2 * time.Second)
		close(release)
		if e := <-done; code(e) != invalid {
			t.Fatalf("lapsed ban: %v", e)
		}
		if st := stateOf(t, f.r); !slices.Equal(st.upcoming, before) || len(f.store.bans) != 0 {
			t.Fatalf("queue %v -> %v, bans %v", before, st.upcoming, f.store.bans)
		}
	})
}

func (f *pollFixture) transportEvents(from int) []string {
	f.sub.mu.Lock()
	defer f.sub.mu.Unlock()
	var got []string
	for _, ev := range f.sub.events[from:] {
		if tc := ev.GetTransportChanged(); tc != nil {
			got = append(got, fmt.Sprintf("%v:%s:%s", tc.GetPaused(), tc.GetByUserId(), tc.GetVia()))
		}
	}
	return got
}

func TestDeviceTransportIsFollowedWithoutEcho(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, nil)
		f.p.takeCalls()
		n := f.mark()
		f.p.send(PlayerEvent{Kind: HeldExternally, EntryID: f.head, Via: "spotify"})
		f.p.send(PlayerEvent{Kind: HeldExternally, EntryID: f.head, Via: "spotify"})
		f.p.send(PlayerEvent{Kind: ReleasedExternally, EntryID: "other", Via: "spotify"})
		if !f.snapshot(t).GetPaused() {
			t.Fatal("room not paused by the device")
		}
		f.p.send(PlayerEvent{Kind: ReleasedExternally, EntryID: f.head, Via: "spotify"})
		if f.snapshot(t).GetPaused() {
			t.Fatal("room still paused after the device played")
		}
		if got, want := f.transportEvents(n), []string{"true::spotify", "false::spotify"}; !slices.Equal(got, want) {
			t.Fatalf("transport events %v, want %v", got, want)
		}
		if got, want := f.p.takeCalls(), []string{"follow true", "follow false"}; !slices.Equal(got, want) {
			t.Fatalf("player calls %v, want %v", got, want)
		}
	})
}

func TestDeviceReportJustAfterARoomCommandIsOverruled(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, nil)
		if _, e := f.r.SetTransport(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.SetTransport{Paused: true}); e != nil {
			t.Fatal(e)
		}
		f.p.takeCalls()
		n := f.mark()
		f.p.send(PlayerEvent{Kind: ReleasedExternally, EntryID: f.head, Via: "spotify"})
		if !f.snapshot(t).GetPaused() {
			t.Fatal("a stale device report undid the room's pause")
		}
		if got := f.p.takeCalls(); !slices.Equal(got, []string{"pause"}) {
			t.Fatalf("player calls %v, want the pause sent again", got)
		}
		time.Sleep(DefaultExternalSettle)
		f.p.send(PlayerEvent{Kind: ReleasedExternally, EntryID: f.head, Via: "spotify"})
		if f.snapshot(t).GetPaused() {
			t.Fatal("device play after the settle window was ignored")
		}
		if got, want := f.transportEvents(n), []string{"false::spotify"}; !slices.Equal(got, want) {
			t.Fatalf("transport events %v, want %v", got, want)
		}
	})
}

func TestTakeoverOnTheDevicePausesTheRoom(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, nil)
		next := f.p.lastCue()
		f.p.send(PlayerEvent{Kind: Ended, EntryID: f.head, Err: errors.New("corrupt")})
		f.head = f.startCue(t)
		f.p.takeCalls()
		n := f.mark()
		f.p.send(PlayerEvent{Kind: Ended, EntryID: f.head, Err: fmt.Errorf("device: %w", ErrTakenOver), Via: "spotify"})
		if !f.snapshot(t).GetPaused() {
			t.Fatal("room not paused after the host took the device over")
		}
		var failures int
		f.r.do(func() { failures = f.r.failures })
		if failures != 1 {
			t.Fatalf("failures %d, want the earlier error alone", failures)
		}
		if got, want := f.transportEvents(n), []string{"true::spotify"}; !slices.Equal(got, want) {
			t.Fatalf("transport events %v, want %v", got, want)
		}
		if got, want := f.p.takeCalls(), []string{"follow true"}; !slices.Equal(got, want) {
			t.Fatalf("player calls %v, want %v", got, want)
		}
		if f.p.lastCue() == "" || f.p.lastCue() == next {
			t.Fatalf("cue %q after the takeover", f.p.lastCue())
		}
		ended := f.head
		if _, e := f.r.SetTransport(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.SetTransport{Paused: false}); e != nil {
			t.Fatal(e)
		}
		f.startCue(t)
		var end *kookboxv1.TrackEnding
		for _, ev := range f.sub.trackChanges() {
			if prev := ev.GetTrackChanged().GetPrevious(); prev.GetEntryId() == ended {
				end = prev
			}
		}
		if end.GetReason() != kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_PLAYING_CHANGED {
			t.Fatalf("ending %v", end)
		}
	})
}

func TestRepeatedTakeoversNeverBackOff(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, nil)
		for range DefaultMaxFailures {
			f.p.send(PlayerEvent{Kind: Ended, EntryID: f.head, Err: ErrTakenOver, Via: "spotify"})
			if _, e := f.r.SetTransport(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.SetTransport{Paused: false}); e != nil {
				t.Fatal(e)
			}
			f.head = f.startCue(t)
		}
		var backoff bool
		f.r.do(func() { backoff = f.r.backoff })
		if backoff || f.p.lastCue() == "" {
			t.Fatalf("backoff %v, cue %q after %d takeovers", backoff, f.p.lastCue(), DefaultMaxFailures)
		}
	})
}

func TestTakeoverJustAfterARoomPlayStillPauses(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := ctrlRoom(t, nil)
		if _, e := f.r.SetTransport(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.SetTransport{Paused: true}); e != nil {
			t.Fatal(e)
		}
		time.Sleep(DefaultExternalSettle)
		if _, e := f.r.SetTransport(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.SetTransport{Paused: false}); e != nil {
			t.Fatal(e)
		}
		f.p.takeCalls()
		f.p.send(PlayerEvent{Kind: Ended, EntryID: f.head, Err: ErrTakenOver, Via: "spotify"})
		if !f.snapshot(t).GetPaused() {
			t.Fatal("room playing while the device holds for the host")
		}
		if got := f.p.takeCalls(); !slices.Equal(got, []string{"follow true"}) {
			t.Fatalf("player calls %v", got)
		}
	})
}

func TestDeviceVolumeIsFollowedAndPersisted(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		store := newMemStore(8, song)
		store.volume = 20
		f := ctrlRoom(t, store)
		f.p.takeCalls()
		n := f.mark()
		f.p.send(PlayerEvent{Kind: VolumeReported, EntryID: f.head, Volume: 35, Via: "spotify"})
		if s := f.snapshot(t); s.GetVolume() != 35 || store.volume != 35 {
			t.Fatalf("snapshot volume %d store %d, want 35", s.GetVolume(), store.volume)
		}
		if got := f.p.takeCalls(); !slices.Equal(got, []string{"follow volume 35"}) {
			t.Fatalf("player calls %v", got)
		}
		f.sub.mu.Lock()
		vc := f.sub.events[n].GetVolumeChanged()
		f.sub.mu.Unlock()
		if vc.GetVolume() != 35 || vc.GetByUserId() != "" || vc.GetVia() != "spotify" {
			t.Fatalf("VolumeChanged %v", vc)
		}

		if _, e := f.r.SetVolume(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.SetVolume{Volume: 50}); e != nil {
			t.Fatal(e)
		}
		f.p.takeCalls()
		f.p.send(PlayerEvent{Kind: VolumeReported, EntryID: f.head, Volume: 35, Via: "spotify"})
		if s := f.snapshot(t); s.GetVolume() != 50 || store.volume != 50 {
			t.Fatalf("stale device volume applied: snapshot %d store %d", s.GetVolume(), store.volume)
		}
		if got := f.p.takeCalls(); !slices.Equal(got, []string{"volume 50"}) {
			t.Fatalf("player calls %v, want the room's volume sent again", got)
		}
	})
}

func TestSpeakerVolumeIsAlwaysTakenOn(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		store := newMemStore(8, song)
		f := ctrlRoom(t, store)
		if _, e := f.r.SetVolume(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.SetVolume{Volume: 80}); e != nil {
			t.Fatal(e)
		}
		f.p.takeCalls()
		for range 2 {
			f.p.send(PlayerEvent{Kind: VolumeReported, Volume: 20, Via: "sonos"})
		}
		if s := f.snapshot(t); s.GetVolume() != 20 || store.volume != 20 {
			t.Fatalf("snapshot volume %d store %d, want the speaker's 20", s.GetVolume(), store.volume)
		}
		if got := f.p.takeCalls(); !slices.Equal(got, []string{"volume 20"}) {
			t.Fatalf("player calls %v", got)
		}
	})
}
