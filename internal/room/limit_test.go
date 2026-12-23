package room

import (
	"context"
	"slices"
	"strings"
	"testing"
	"testing/synctest"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/theme"
)

func limitEvent(id string, priority int32, from, until time.Duration, only ...string) *kookboxv1.RoomEvent {
	ev := onceEvent(id, priority, from, until, `{}`)
	ev.OnlyTags = only
	return ev
}

func (f *pollFixture) ask(id string) *kookboxv1.Error {
	_, e := f.r.Request(context.Background(), auth.Principal{UserID: "own"},
		&kookboxv1.Request{Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: id}}})
	return e
}

func TestEventFilterReplacesTheRoomsOnlyListWhileActive(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, func(m *memStore) {
			tagged("party", 2, 3, 4)(m)
			seasonal("xmas", 5, 6, 7)(m)
			tagged("loud", 7)(m)
		})
		f.setFilter(t, []string{"party"}, []string{"loud"})
		f.request(t, "8")
		f.mustPutEvent(t, limitEvent("xmas", 0, 10*time.Minute, 20*time.Minute, "xmas"))

		after(10*time.Minute + time.Second)
		if up := f.upcomingTracks(t); !slices.Equal(up, []int64{8, 5, 6}) {
			t.Fatalf("during the event %v, want the request then xmas filler that isn't loud", up)
		}
		if f.lastThemeLimit(t) != nil {
			t.Fatal("a filler-only event told guests the library is limited")
		}
		res, e := f.r.GetRoomTagFilter(context.Background(), auth.Principal{UserID: "own"}, &kookboxv1.GetRoomTagFilter{})
		if e != nil || res.GetMatching() != 2 || !slices.Equal(res.GetOnly(), []string{"party"}) {
			t.Fatalf("filter during the event %v %v", res, e)
		}
		if e := f.ask("2"); e != nil {
			t.Fatalf("a filler-only event refused a request: %v", e)
		}

		after(10 * time.Minute)
		up := f.upcomingTracks(t)
		for _, id := range up[2:] {
			if id > 4 {
				t.Fatalf("after the event %v, want party filler again", up)
			}
		}
		if !slices.Equal(up[:2], []int64{8, 2}) || len(up) < 3 {
			t.Fatalf("after the event %v, want the requests kept", up)
		}
		checkModel(t, f.r, f.sub)
	})
}

func (f *pollFixture) lastThemeLimit(t *testing.T) *kookboxv1.LibraryLimit {
	t.Helper()
	return f.snapshot(t).GetTheme().GetLibraryLimit()
}

func TestDisablingOrEditingAnEventMovesTheFillerAtOnce(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, func(m *memStore) {
			tagged("rock", 2, 3)(m)
			tagged("jazz", 4, 5)(m)
		})
		ev := limitEvent("night", 0, -time.Minute, time.Hour, "rock")
		f.mustPutEvent(t, ev)
		synctest.Wait()
		if up := f.upcomingTracks(t); !slices.Equal(up, []int64{2, 3}) {
			t.Fatalf("rock %v", up)
		}
		ev.OnlyTags = []string{"jazz"}
		f.mustPutEvent(t, ev)
		synctest.Wait()
		if up := f.upcomingTracks(t); !slices.Equal(up, []int64{4, 5}) {
			t.Fatalf("jazz %v", up)
		}
		ev.Enabled = false
		f.mustPutEvent(t, ev)
		synctest.Wait()
		if up := f.upcomingTracks(t); len(up) != 3 {
			t.Fatalf("disabled %v", up)
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestLibraryLimitRefusesRequestsUntilTheEventEnds(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, func(m *memStore) {
			tagged("xmas", 5, 6)(m)
			m.setAlbum(9, 4, 5)
			m.setAlbum(10, 2, 3)
		})
		ev := limitEvent("xmas", 0, 10*time.Minute, 20*time.Minute, "xmas")
		ev.LimitLibrary = true
		f.mustPutEvent(t, ev)
		after(10*time.Minute + time.Second)
		if l := f.lastTheme(t).GetLibraryLimit(); l.GetEventName() != "xmas" || !slices.Equal(l.GetOnlyTags(), []string{"xmas"}) {
			t.Fatalf("limit %v", l)
		}
		if e := f.ask("2"); code(e) != denied || e.GetDetail() != "xmas is on: the library is limited to tracks tagged xmas" {
			t.Fatalf("untagged request: %v", e)
		}
		own := auth.Principal{UserID: "own"}
		if _, e := f.r.Request(context.Background(), own, albumReq(10)); code(e) != denied {
			t.Fatalf("untagged album: %v", e)
		}
		if res, e := f.r.Request(context.Background(), own, albumReq(9)); e != nil || len(res.GetEntryIds()) != 1 {
			t.Fatalf("mixed album %v %v, want its tagged track", res, e)
		}
		after(10 * time.Minute)
		if l := f.lastTheme(t).GetLibraryLimit(); l != nil {
			t.Fatalf("limit %v after the event", l)
		}
		if e := f.ask("2"); e != nil {
			t.Fatalf("after the event: %v", e)
		}
		checkModel(t, f.r, f.sub)
	})
}

func limitedRemoteRoom(t *testing.T, l theme.Limit) (*Room, *memStore, *fakeRemote) {
	t.Helper()
	remote := &fakeRemote{}
	r, store, _ := artistRoom(t, "ABCD", 2, Config{Remote: remote})
	remote.store = store
	store.mu.Lock()
	store.tags[2] = []string{"xmas"}
	store.tracks[50] = Track{ID: 50, Source: "remote", SourceRef: "old", Title: "In the library"}
	store.events = []StoredEvent{{ID: "e", Name: "Christmas", Enabled: true, Patch: []byte(`{}`), Limit: l,
		Schedule: theme.Schedule{From: time.Now().Add(-time.Hour), Until: time.Now().Add(time.Hour)}}}
	store.mu.Unlock()
	r.TagsChanged()
	synctest.Wait()
	return r, store, remote
}

func TestSearchOnlyRefusesTracksOutsideTheLibrary(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, store, remote := limitedRemoteRoom(t, theme.Limit{SearchOnly: true})
		store.add(Track{ID: 60, Source: "remote", SourceRef: "waiting", Pending: true})
		for _, id := range []string{"abc", "waiting"} {
			if _, e := ask(r, remoteReq("remote", id)); code(e) != denied || !strings.Contains(e.GetDetail(), "Christmas is on") {
				t.Fatalf("%s: %v", id, e)
			}
		}
		if remote.admits != 0 {
			t.Fatalf("%d fetches for refused requests", remote.admits)
		}
		mustAsk(t, r, remoteReq("remote", "old"))
		mustAsk(t, r, trackReq(3))
	})
}

func TestLibraryLimitLeavesASearchableSourceOpen(t *testing.T) {
	filter := theme.TagFilter{Only: []string{"xmas"}}
	synctest.Test(t, func(t *testing.T) {
		r, _, _ := limitedRemoteRoom(t, theme.Limit{Filter: filter, Library: true})
		if _, e := ask(r, trackReq(3)); code(e) != denied {
			t.Fatalf("untagged local track: %v", e)
		}
		mustAsk(t, r, remoteReq("remote", "old"))
		mustAsk(t, r, remoteReq("remote", "abc"))
	})
	synctest.Test(t, func(t *testing.T) {
		r, _, _ := limitedRemoteRoom(t, theme.Limit{Filter: filter, Library: true, SearchOnly: true})
		if _, e := ask(r, remoteReq("remote", "old")); code(e) != denied {
			t.Fatalf("untagged remote track with search closed: %v", e)
		}
	})
}

func TestEventLimitValidation(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, func(m *memStore) { m.known = map[string]bool{"rock": true} })
		for name, ev := range map[string]*kookboxv1.RoomEvent{
			"both lists":  {OnlyTags: []string{"rock"}, NeverTags: []string{"rock"}},
			"bad slug":    {NeverTags: []string{"Rock"}},
			"unknown tag": {OnlyTags: []string{"polka"}},
			"no tags":     {LimitLibrary: true},
		} {
			ev.Id, ev.Schedule = "e", yearly(1, 1, 1, 2)
			if e := f.putEvent("own", ev); code(e) != invalid {
				t.Errorf("%s: %v", name, e)
			}
		}
	})
}
