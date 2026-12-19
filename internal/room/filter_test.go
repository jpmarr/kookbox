package room

import (
	"context"
	"slices"
	"testing"
	"testing/synctest"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
)

func tagged(tag string, ids ...int64) func(*memStore) {
	return func(m *memStore) {
		for _, id := range ids {
			m.tags[id] = append(m.tags[id], tag)
		}
	}
}

func (f *pollFixture) setFilter(t *testing.T, only, never []string) *kookboxv1.RoomTagFilterResult {
	t.Helper()
	res, e := f.r.SetRoomTagFilter(context.Background(), auth.Principal{UserID: "own"}, &kookboxv1.SetRoomTagFilter{Only: only, Never: never})
	if e != nil {
		t.Fatal(e)
	}
	synctest.Wait()
	return res
}

func (f *pollFixture) request(t *testing.T, id string) {
	t.Helper()
	if _, e := f.r.Request(context.Background(), auth.Principal{UserID: "own"},
		&kookboxv1.Request{Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: id}}}); e != nil {
		t.Fatal(e)
	}
}

func TestTagFilterReplacesQueuedFillerButNotRequests(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, tagged("kids", 6, 7, 8))
		f.request(t, "2")
		res := f.setFilter(t, []string{"kids"}, nil)
		if res.GetMatching() != 3 || !slices.Equal(res.GetOnly(), []string{"kids"}) {
			t.Fatalf("result %v", res)
		}
		up := f.upcomingTracks(t)
		if len(up) == 0 || up[0] != 2 {
			t.Fatalf("the request was dropped: %v", up)
		}
		for _, id := range up[1:] {
			if id < 6 {
				t.Fatalf("filler %d outside the filter is still queued: %v", id, up)
			}
		}
		got, e := f.r.GetRoomTagFilter(context.Background(), auth.Principal{UserID: "own"}, &kookboxv1.GetRoomTagFilter{})
		if e != nil || !slices.Equal(got.GetOnly(), []string{"kids"}) || got.GetMatching() != 3 {
			t.Fatalf("get %v %v", got, e)
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestTagFilterRemovesAFilteredSeparator(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoomN(t, func(m *memStore) {
			m.remove(7)
			m.remove(8)
			m.setArtist(9, 5, 6)
			tagged("loud", 2, 3, 4)(m)
		}, 5)
		f.request(t, "5")
		f.request(t, "6")
		if up := f.upcomingTracks(t); !slices.Equal(up, []int64{5, 2, 6, 3, 4}) {
			t.Fatalf("before the filter %v", up)
		}
		f.setFilter(t, nil, []string{"loud"})
		if up := f.upcomingTracks(t); !slices.Equal(up, []int64{5, 6}) {
			t.Fatalf("after the filter %v, want the requests alone", up)
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestTagFilterMatchingNothingPlaysOnlyRequests(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		if res := f.setFilter(t, []string{"none"}, nil); res.GetMatching() != 0 {
			t.Fatalf("matching %d", res.GetMatching())
		}
		if up := f.upcomingTracks(t); len(up) != 0 {
			t.Fatalf("queue %v with nothing matching", up)
		}
		f.request(t, "3")
		after(time.Second)
		if up := f.upcomingTracks(t); !slices.Equal(up, []int64{3}) {
			t.Fatalf("queue %v, want the request", up)
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestTagFilterChecks(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, func(m *memStore) { m.known = map[string]bool{"rock": true, "jazz": true} })
		ctx := context.Background()
		if _, e := f.r.SetRoomTagFilter(ctx, auth.Principal{UserID: "amy"}, &kookboxv1.SetRoomTagFilter{Only: []string{"rock"}}); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_DENIED {
			t.Fatalf("listener set: %v", e)
		}
		if _, e := f.r.GetRoomTagFilter(ctx, auth.Principal{UserID: "amy"}, &kookboxv1.GetRoomTagFilter{}); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_DENIED {
			t.Fatalf("listener get: %v", e)
		}
		for name, req := range map[string]*kookboxv1.SetRoomTagFilter{
			"both lists": {Only: []string{"rock"}, Never: []string{"rock"}},
			"twice":      {Only: []string{"rock", "rock"}},
			"bad slug":   {Never: []string{"Rock"}},
			"unknown":    {Only: []string{"polka"}},
		} {
			if _, e := f.r.SetRoomTagFilter(ctx, auth.Principal{UserID: "own"}, req); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
				t.Errorf("%s: %v", name, e)
			}
		}
		if res := f.setFilter(t, []string{"rock"}, []string{"jazz"}); !slices.Equal(res.GetNever(), []string{"jazz"}) {
			t.Fatalf("result %v", res)
		}
	})
}

func TestRetaggingPrunesFillerOutsideTheFilter(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, tagged("kids", 2, 3, 4, 5, 6, 7, 8))
		f.setFilter(t, []string{"kids"}, nil)
		up := f.upcomingTracks(t)
		if len(up) != 3 {
			t.Fatalf("queue %v", up)
		}
		f.store.mu.Lock()
		f.store.tags[up[0]] = nil
		f.store.mu.Unlock()
		f.r.TagsChanged()
		synctest.Wait()
		if now := f.upcomingTracks(t); slices.Contains(now, up[0]) || len(now) != 3 {
			t.Fatalf("untagged filler %d still queued: %v", up[0], now)
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestWidens(t *testing.T) {
	for _, c := range []struct {
		old, next TagFilter
		want      bool
	}{
		{TagFilter{}, TagFilter{}, false},
		{TagFilter{}, TagFilter{Only: []string{"a"}}, false},
		{TagFilter{Only: []string{"a"}}, TagFilter{}, true},
		{TagFilter{Only: []string{"a"}}, TagFilter{Only: []string{"a", "b"}}, true},
		{TagFilter{Only: []string{"a", "b"}}, TagFilter{Only: []string{"a"}}, false},
		{TagFilter{Never: []string{"a"}}, TagFilter{}, true},
		{TagFilter{}, TagFilter{Never: []string{"a"}}, false},
	} {
		if got := widens(c.old, c.next); got != c.want {
			t.Errorf("widens(%v, %v) = %v", c.old, c.next, got)
		}
	}
}

func TestNarrowingTagFilterKeepsFillerThatStillFits(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoomN(t, nil, 5)
		up, before := f.upcomingTracks(t), stateOf(t, f.r).upcoming
		f.setFilter(t, nil, nil)
		if now := stateOf(t, f.r).upcoming; !slices.Equal(now, before) {
			t.Fatalf("an unchanged filter redrew the queue: %v -> %v", before, now)
		}
		f.store.mu.Lock()
		f.store.tags[up[4]] = []string{"loud"}
		f.store.mu.Unlock()
		f.setFilter(t, nil, []string{"loud"})
		now := stateOf(t, f.r).upcoming
		if !slices.Equal(now[:4], before[:4]) || slices.Contains(f.upcomingTracks(t), up[4]) {
			t.Fatalf("narrowing touched filler that still fits or kept the excluded one: %v -> %v", before, now)
		}
		checkModel(t, f.r, f.sub)
	})
}
