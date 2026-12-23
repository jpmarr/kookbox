package room

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"testing"
	"testing/synctest"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
)

type fakeRemote struct {
	store    *memStore
	blocked  string
	away     bool
	gone     bool
	relinked bool
	admits   int
}

func (f *fakeRemote) Admit(_ context.Context, _ int64, source, id string) (int64, error) {
	if f.gone || source != "remote" || (id != "abc" && id != "7") {
		return 0, ErrGone
	}
	if f.blocked != "" {
		return 0, &UnavailableError{Reason: f.blocked}
	}
	f.admits++
	tid := int64(100)
	switch {
	case id == "7":
		tid = 107
	case f.relinked:
		tid = 101
	}
	f.store.add(Track{ID: tid, Source: "remote", SourceRef: id, Title: "Remote", Pending: true})
	return tid, nil
}

func (f *fakeRemote) Playable(_ context.Context, _ int64, source string) error {
	if source == "remote" && f.blocked != "" {
		return &UnavailableError{Reason: f.blocked, Offline: f.away}
	}
	return nil
}

func (f *fakeRemote) Unplayable(context.Context, int64) []string {
	if f.blocked != "" {
		return []string{"remote"}
	}
	return nil
}

func remoteReq(source, id string) *kookboxv1.Request {
	return &kookboxv1.Request{Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: source, Id: id}}}
}

func TestRemoteTracksAreAdmitted(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		remote := &fakeRemote{}
		r, store, sub := artistRoom(t, "ABCD", 2, Config{Remote: remote})
		remote.store = store
		mustAsk(t, r, remoteReq("remote", "abc"))
		wantQueue(t, r, sub, "r@100 fB2")
		if len(store.admitted) != 1 || store.admitted[0] != (Admission{TrackID: 100, By: "dev:amy", Autoplay: true}) {
			t.Fatalf("admitted %+v", store.admitted)
		}
		var ref *kookboxv1.TrackRef
		r.do(func() { ref = r.upcoming[0].proto().GetTrack().GetRef() })
		if ref.GetSource() != "remote" || ref.GetId() != "abc" {
			t.Fatalf("queue ref %v, want the source's own id", ref)
		}

		if _, e := ask(r, remoteReq("remote", "nope")); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
			t.Fatalf("unknown remote track: %v", e)
		}
		if _, e := ask(r, remoteReq("remote", "100")); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
			t.Fatalf("a library id is not a remote ref: %v", e)
		}
		remote.blocked = "Spotify isn't set up in this room"
		if _, e := ask(r, remoteReq("remote", "abc")); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE || e.GetDetail() != remote.blocked {
			t.Fatalf("blocked remote: %v", e)
		}
		if remote.admits != 1 {
			t.Fatalf("a library track was fetched again: %d admits", remote.admits)
		}
		store.mu.Lock()
		store.albums[100] = 9
		store.mu.Unlock()
		album := &kookboxv1.Request{Target: &kookboxv1.Request_Album{Album: &kookboxv1.AlbumRef{Source: "remote", Id: "9"}}}
		if _, e := ask(r, album); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
			t.Fatalf("album of a blocked source: %v", e)
		}
	})
}

func TestNumericRemoteIDIsNotALibraryID(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		remote := &fakeRemote{}
		r, store, sub := artistRoom(t, "ABCDEFGH", 2, Config{Remote: remote})
		remote.store = store
		mustAsk(t, r, remoteReq("remote", "7"))
		wantQueue(t, r, sub, "r@107 fB2")
	})
}

func TestRejectedRequestLeavesTrackPending(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		remote := &fakeRemote{}
		store := newMemStore(4, song)
		store.bans[BanTarget{UserID: "dev:amy"}] = Ban{Target: BanTarget{UserID: "dev:amy"}, By: "owner"}
		remote.store = store
		p := &scriptedPlayer{}
		r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: 2, Remote: remote})
		join(t, r, &subscriber{}, "", 0)
		startCued(t, r, p)
		if _, e := ask(r, remoteReq("remote", "abc")); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_BANNED {
			t.Fatalf("banned requester: %v", e)
		}
		store.mu.Lock()
		if len(store.admitted) != 0 || !store.tracks[100].Pending {
			t.Fatalf("admitted %+v, track %+v", store.admitted, store.tracks[100])
		}
		store.mu.Unlock()
		r.do(func() { delete(r.bans, BanTarget{UserID: "dev:amy"}) })

		remote.blocked = "Remote isn't set up on this server"
		if _, e := ask(r, remoteReq("remote", "abc")); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
			t.Fatalf("pending track of an unavailable source: %v", e)
		}
		remote.blocked = ""
		remote.gone = true
		if _, e := ask(r, remoteReq("remote", "abc")); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
			t.Fatalf("pending track the source no longer has: %v", e)
		}
		remote.gone = false
		remote.relinked = true
		mustAsk(t, r, remoteReq("remote", "abc"))
		if remote.admits != 2 {
			t.Fatalf("pending track fetched %d times, want it fetched again", remote.admits)
		}
		store.mu.Lock()
		defer store.mu.Unlock()
		if len(store.admitted) != 1 || store.admitted[0].TrackID != 101 {
			t.Fatalf("admitted %+v, want the relinked track", store.admitted)
		}
	})
}

func TestAdmissionTellsOtherRooms(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		remote := &fakeRemote{}
		changed := make(chan struct{}, 4)
		r, store, _ := artistRoom(t, "ABCD", 2, Config{Remote: remote, LibraryChanged: func() { changed <- struct{}{} }})
		remote.store = store
		req := remoteReq("remote", "7")
		req.NonAutoplay = true
		mustAsk(t, r, req)
		synctest.Wait()
		if len(changed) != 0 {
			t.Fatal("a non-autoplay admission changed background play")
		}
		mustAsk(t, r, remoteReq("remote", "abc"))
		synctest.Wait()
		if len(changed) != 1 {
			t.Fatalf("%d library notifications", len(changed))
		}
	})
}

func TestNonAutoplayRequestAdmitsOutOfBackgroundPlay(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		remote := &fakeRemote{}
		r, store, _ := artistRoom(t, "ABCD", 2, Config{Remote: remote})
		remote.store = store
		req := remoteReq("remote", "abc")
		req.NonAutoplay = true
		mustAsk(t, r, req)
		if len(store.admitted) != 1 || store.admitted[0].Autoplay {
			t.Fatalf("admitted %+v", store.admitted)
		}
	})
}

func TestBanNeverFetchesARemoteTrack(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		remote := &fakeRemote{}
		f := &pollFixture{store: newMemStore(8, song), p: &scriptedPlayer{}, sub: &subscriber{}}
		remote.store = f.store
		f.r, f.cancel = startRoom(t, Config{Store: f.store, Players: f.p.factory(), Upcoming: 3, Permissions: ctrlPerms, Remote: remote})
		join(t, f.r, f.sub, "", 0)
		startCued(t, f.r, f.p)
		target := &kookboxv1.BanTarget{Target: &kookboxv1.BanTarget_Track{Track: &kookboxv1.TrackRef{Source: "remote", Id: "abc"}}}
		if e := f.ban("amy", target, 0); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
			t.Fatalf("ban of an unknown remote track: %v", e)
		}
		if remote.admits != 0 {
			t.Fatal("ban fetched the track")
		}
		f.store.add(Track{ID: 50, Source: "remote", SourceRef: "abc", Title: "Remote"})
		remote.blocked = "Spotify isn't set up in this room"
		if e := f.ban("amy", target, 0); e != nil {
			t.Fatalf("ban of a library track from an unavailable source: %v", e)
		}
		var info *kookboxv1.BanInfo
		f.r.do(func() { info = f.r.banInfo(f.r.bans[BanTarget{TrackID: 50}]) })
		if got := info.GetTarget().GetTrack(); got.GetSource() != "remote" || got.GetId() != "abc" {
			t.Fatalf("ban info ref %v", got)
		}
		if _, e := f.r.Unban(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.Unban{Target: target}); e != nil {
			t.Fatalf("unban by source ref: %v", e)
		}
	})
}

func TestUnplayableSourceLeavesBackgroundPlay(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		store := newMemStore(8, song)
		for _, id := range []int64{2, 4} {
			store.add(Track{ID: id, Source: "remote", SourceRef: fmt.Sprint(id), Duration: song})
		}
		remote := &fakeRemote{store: store}
		p := &scriptedPlayer{}
		r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: 3, Remote: remote})
		join(t, r, &subscriber{}, "", 0)
		startCued(t, r, p)
		mustAsk(t, r, remoteReq("remote", "abc"))
		if got := upcoming(r); !slices.Contains(got, "f2") {
			t.Fatalf("queue %v: a playable remote track wasn't drawn", got)
		}

		remote.blocked = "Spotify is resting"
		r.LibraryChanged()
		synctest.Wait()
		got := upcoming(r)
		if !slices.Contains(got, "r100") || slices.Contains(got, "f2") || slices.Contains(got, "f4") || len(got) < 3 {
			t.Fatalf("queue %v: want the remote request kept and remote fillers replaced", got)
		}
	})
}

func upcoming(r *Room) []string {
	var out []string
	r.do(func() {
		for _, e := range r.upcoming {
			out = append(out, fmt.Sprintf("%c%d", e.Kind[0], e.Track.ID))
		}
	})
	return out
}

func TestRestoredQueueDropsUnplayableFillers(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		store := newMemStore(4, song)
		store.add(Track{ID: 2, Source: "remote", SourceRef: "2", Duration: song})
		order := []*Entry{{Track: store.tracks[2], Kind: Filler}, {Track: store.tracks[3], Kind: Filler}}
		if err := store.Commit(t.Context(), 1, Change{Order: order}, time.Now()); err != nil {
			t.Fatal(err)
		}
		remote := &fakeRemote{store: store, blocked: "Spotify is resting"}
		p := &scriptedPlayer{}
		r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: 2, Remote: remote})
		join(t, r, &subscriber{}, "", 0)
		synctest.Wait()
		p.mu.Lock()
		cues := slices.Clone(p.cues)
		p.mu.Unlock()
		if len(cues) == 0 || cues[0] != order[1].key() {
			t.Fatalf("cues %v, want the local filler %s first", cues, order[1].key())
		}
		if got := upcoming(r); slices.Contains(got, "f2") {
			t.Fatalf("queue %v kept the unplayable filler", got)
		}
	})
}

const away = "the device is offline"

func (s *subscriber) held() (reasons []string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	for _, ev := range s.events {
		if h := ev.GetHeldChanged(); h != nil {
			reasons = append(reasons, h.GetReason())
		}
	}
	return reasons
}

func failAway(p *scriptedPlayer, id string) {
	p.send(PlayerEvent{Kind: Failed, EntryID: id, Err: errors.Join(errors.New("404"), &UnavailableError{Reason: away, Offline: true})})
}

func remoteQueueRoom(t *testing.T) (*Room, *fakeRemote, *scriptedPlayer, *subscriber) {
	t.Helper()
	store := newMemStore(4, song)
	var order []*Entry
	for id := int64(1); id <= 3; id++ {
		store.add(Track{ID: id, Source: "remote", SourceRef: fmt.Sprint(id), Duration: song})
		order = append(order, &Entry{Track: store.tracks[id], Kind: Filler})
	}
	order[1].Kind, order[1].RequestedBy = Request, "dev:amy"
	if err := store.Commit(t.Context(), 1, Change{Order: order}, time.Now()); err != nil {
		t.Fatal(err)
	}
	remote, p, sub := &fakeRemote{store: store}, &scriptedPlayer{}, &subscriber{}
	r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: 2, Remote: remote, Permissions: ctrlPerms})
	join(t, r, sub, "", 0)
	return r, remote, p, sub
}

func TestOfflinePlayerHoldsTheQueue(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, remote, p, sub := remoteQueueRoom(t)
		before := stateOf(t, r)
		remote.blocked, remote.away = away, true
		r.LibraryChanged()
		for i := range 2 * DefaultMaxFailures {
			if got := p.lastCue(); got != before.head {
				t.Fatalf("try %d cued %q, want %s", i, got, before.head)
			}
			failAway(p, before.head)
			if st := stateOf(t, r); st.head != before.head || !slices.Equal(st.upcoming, before.upcoming) {
				t.Fatalf("try %d left %s %v, want %s %v", i, st.head, st.upcoming, before.head, before.upcoming)
			}
			if got := p.lastCue(); got != "" {
				t.Fatalf("cued %s while waiting", got)
			}
			time.Sleep(DefaultFailureBackoff)
			synctest.Wait()
		}
		late := &subscriber{}
		join(t, r, late, "", 0)
		if got := late.firstSnapshot().GetHeld(); got != away {
			t.Fatalf("snapshot held %q", got)
		}

		failAway(p, before.head)
		remote.blocked, remote.away = "", false
		r.LibraryChanged()
		if startCued(t, r, p) != before.head {
			t.Fatal("a different entry started once the player was back")
		}
		if got := sub.held(); !slices.Equal(got, []string{away, ""}) {
			t.Fatalf("held events %q", got)
		}
		checkModel(t, r, sub)
	})
}

func TestHoldEndsWhenTheSourceIsTurnedOff(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, p, sub := remoteQueueRoom(t)
		head := stateOf(t, r).head
		failAway(p, head)
		r.LibraryChanged()
		stateOf(t, r)
		p.send(PlayerEvent{Kind: Failed, EntryID: head, Err: &UnavailableError{Reason: "turned off"}})
		if st := stateOf(t, r); st.head == head {
			t.Fatal("kept an entry whose source was turned off")
		}
		if got := sub.held(); !slices.Equal(got, []string{away, ""}) {
			t.Fatalf("held events %q", got)
		}
	})
}

func TestHoldEndsWithAnEmptyQueue(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, remote, p, sub := remoteQueueRoom(t)
		failAway(p, stateOf(t, r).head)
		stateOf(t, r)
		r.do(func() { r.head, r.upcoming, r.cfg.Upcoming = nil, nil, 0 })
		remote.blocked = "turned off"
		r.LibraryChanged()
		stateOf(t, r)
		if got := sub.held(); !slices.Equal(got, []string{away, ""}) {
			t.Fatalf("held events %q", got)
		}
	})
}

func TestSkippingAHeldEntryCuesTheNextAtOnce(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, remote, p, sub := remoteQueueRoom(t)
		r.do(func() { r.upcoming[0].Track.Source = "local" })
		st := stateOf(t, r)
		remote.blocked, remote.away = away, true
		failAway(p, st.head)
		stateOf(t, r)
		r.do(func() {
			if _, _, err := r.removeEntry(t.Context(), r.head, nil); err != nil {
				t.Error(err)
			}
			r.recue()
		})
		if got := p.lastCue(); got != st.upcoming[0] {
			t.Fatalf("cued %q, want %s", got, st.upcoming[0])
		}
		if got := sub.held(); !slices.Equal(got, []string{away, ""}) {
			t.Fatalf("held events %q", got)
		}
	})
}

func TestHoldEndsInAPausedRoom(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, remote, p, sub := remoteQueueRoom(t)
		remote.blocked, remote.away = away, true
		failAway(p, stateOf(t, r).head)
		r.LibraryChanged()
		stateOf(t, r)
		if got := sub.held(); !slices.Equal(got, []string{away}) {
			t.Fatalf("held events %q while still offline", got)
		}
		r.do(func() { r.paused = true })
		remote.blocked, remote.away = "", false
		r.LibraryChanged()
		stateOf(t, r)
		if got := sub.held(); !slices.Equal(got, []string{away, ""}) {
			t.Fatalf("held events %q after the player came back", got)
		}
	})
}

func TestOfflineDeviceHoldsThePlayingEntry(t *testing.T) {
	setup := func(t *testing.T) (*Room, *fakeRemote, *scriptedPlayer, *subscriber, string) {
		r, remote, p, sub := remoteQueueRoom(t)
		head := startCued(t, r, p)
		play := func(paused bool) {
			if _, e := r.SetTransport(t.Context(), auth.Principal{UserID: "amy"}, &kookboxv1.SetTransport{Paused: paused}); e != nil {
				t.Fatal(e)
			}
		}
		play(true)
		time.Sleep(time.Hour)
		play(false)
		p.takeCalls()
		remote.blocked, remote.away = away, true
		p.send(PlayerEvent{Kind: HeldExternally, EntryID: head, Elapsed: time.Second, Err: &UnavailableError{Reason: away, Offline: true}})
		r.LibraryChanged()
		failAway(p, stateOf(t, r).upcoming[0])
		if st := stateOf(t, r); st.head != head {
			t.Fatalf("head %s, want %s kept", st.head, head)
		}
		late := &subscriber{}
		join(t, r, late, "", 0)
		if s := late.firstSnapshot(); !s.GetPaused() || s.GetHeld() != away {
			t.Fatalf("paused %v held %q", s.GetPaused(), s.GetHeld())
		}
		if got := p.takeCalls(); !slices.Equal(got, []string{"follow true"}) {
			t.Fatalf("player calls %v", got)
		}
		return r, remote, p, sub, head
	}
	ends := map[string]func(*testing.T, *Room, *fakeRemote, *scriptedPlayer, string){
		"device back": func(t *testing.T, r *Room, remote *fakeRemote, _ *scriptedPlayer, head string) {
			remote.blocked, remote.away = "", false
			r.LibraryChanged()
			if st := stateOf(t, r); st.head != head {
				t.Fatalf("head %s, want %s", st.head, head)
			}
			r.do(func() {
				if !r.paused {
					t.Error("playing without anyone pressing play")
				}
			})
		},
		"play": func(t *testing.T, r *Room, _ *fakeRemote, p *scriptedPlayer, _ string) {
			if _, e := r.SetTransport(t.Context(), auth.Principal{UserID: "amy"}, &kookboxv1.SetTransport{Paused: false}); e != nil {
				t.Fatal(e)
			}
			if p.lastCue() == "" {
				t.Fatal("nothing cued after the hold")
			}
		},
		"song over": func(_ *testing.T, _ *Room, _ *fakeRemote, p *scriptedPlayer, head string) {
			p.send(PlayerEvent{Kind: Ended, EntryID: head})
		},
	}
	for name, end := range ends {
		t.Run(name, func(t *testing.T) {
			synctest.Test(t, func(t *testing.T) {
				r, remote, p, sub, head := setup(t)
				end(t, r, remote, p, head)
				stateOf(t, r)
				if got := sub.held(); !slices.Equal(got, []string{away, ""}) {
					t.Fatalf("held events %q", got)
				}
			})
		})
	}
}
