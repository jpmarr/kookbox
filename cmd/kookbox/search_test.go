package main

import (
	"context"
	"errors"
	"slices"
	"sync"
	"testing"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/local"
)

type fakeLibrary struct {
	mu   sync.Mutex
	got  []source.Page
	q    []local.LibraryQuery
	res  source.Results
	err  error
	wait time.Duration

	browsed []local.LibraryBrowse
	listing local.LibraryListing
}

func (f *fakeLibrary) BrowseLibrary(_ context.Context, q local.LibraryBrowse, p source.Page) (local.LibraryListing, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.browsed = append(f.browsed, q)
	f.got = append(f.got, p)
	return f.listing, f.err
}

func (f *fakeLibrary) SearchLibrary(ctx context.Context, q local.LibraryQuery, p source.Page) (source.Results, error) {
	f.mu.Lock()
	f.q = append(f.q, q)
	f.got = append(f.got, p)
	f.mu.Unlock()
	if f.wait > 0 {
		select {
		case <-time.After(f.wait):
		case <-ctx.Done():
			return source.Results{}, ctx.Err()
		}
	}
	return f.res, f.err
}

type fakeSource struct {
	source.MusicSource
	id    string
	mu    sync.Mutex
	got   []source.Page
	calls int
	res   source.Results
	err   error
	wait  time.Duration

	cancellable bool
	browsed     []source.NodeRef
}

func (f *fakeSource) Browse(_ context.Context, n source.NodeRef, _ source.Page) (source.Results, error) {
	f.browsed = append(f.browsed, n)
	return f.res, f.err
}

func (f *fakeSource) ID() string { return f.id }

func (f *fakeSource) Search(ctx context.Context, _ source.Query, p source.Page) (source.Results, error) {
	f.mu.Lock()
	f.got = append(f.got, p)
	f.calls++
	f.mu.Unlock()
	if f.wait > 0 {
		done := ctx.Done()
		if !f.cancellable {
			done = nil
		}
		select {
		case <-time.After(f.wait):
		case <-done:
			return source.Results{}, ctx.Err()
		}
	}
	return f.res, f.err
}

func testSearcher(lib librarySearch, remote ...source.MusicSource) *sourceSearcher {
	return &sourceSearcher{
		lib: lib, cat: newCatalog(nil, discard(), local.New(nil, ""), remote, nil),
		roomID: func(context.Context, string) (int64, error) { return 1, nil },
	}
}

func TestSourceSearcher(t *testing.T) {
	track := source.Track{Ref: source.TrackRef{Source: "local", ID: "7"}, Title: "T", Artist: "A", Album: "B", Duration: 61500 * time.Millisecond}
	cases := []struct {
		name      string
		q         *kookboxv1.Search
		res       source.Results
		err       error
		wantPage  source.Page
		wantTotal uint32
		wantCode  kookboxv1.ErrorCode
		wantTitle string
	}{
		{name: "default page", q: &kookboxv1.Search{Query: " t "}, res: source.Results{Tracks: []source.Track{track}},
			wantPage: source.Page{Offset: 0, Limit: 20}, wantTotal: 1},
		{name: "more on page 2", q: &kookboxv1.Search{Query: "t", Page: 2, PageSize: 10}, res: source.Results{Tracks: []source.Track{track}, More: true},
			wantPage: source.Page{Offset: 20, Limit: 10}, wantTotal: 22},
		{name: "page size capped", q: &kookboxv1.Search{Query: "t", PageSize: 500},
			wantPage: source.Page{Offset: 0, Limit: 50}, wantTotal: 0},
		{name: "explicit library", q: &kookboxv1.Search{Query: "t", Source: "library"}, res: source.Results{Tracks: []source.Track{track}},
			wantPage: source.Page{Limit: 20}, wantTotal: 1},
		{name: "invalid utf-8 replaced", q: &kookboxv1.Search{Query: "t"},
			res:      source.Results{Tracks: []source.Track{{Ref: track.Ref, Title: "a\xffb", Artist: "A", Album: "B", Duration: track.Duration}}},
			wantPage: source.Page{Limit: 20}, wantTotal: 1, wantTitle: "a�b"},
		{name: "empty query", q: &kookboxv1.Search{Query: "  "}, wantCode: kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		{name: "source error", q: &kookboxv1.Search{Query: "t"}, err: errors.New("boom"),
			wantPage: source.Page{Limit: 20}, wantCode: kookboxv1.ErrorCode_ERROR_CODE_INTERNAL},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			lib := &fakeLibrary{res: c.res, err: c.err}
			out, e := testSearcher(lib).Search(t.Context(), auth.Principal{}, "", c.q)
			if c.wantCode != kookboxv1.ErrorCode_ERROR_CODE_UNSPECIFIED {
				if e.GetCode() != c.wantCode || out != nil {
					t.Fatalf("got %v, %v; want code %v", out, e, c.wantCode)
				}
				return
			}
			if e != nil {
				t.Fatalf("error %v", e)
			}
			if len(lib.got) != 1 || lib.got[0] != c.wantPage || lib.q[0].Text != "t" {
				t.Fatalf("library called with %v %+v", lib.got, lib.q)
			}
			if out.GetTotal() != c.wantTotal || out.GetPage() != c.q.GetPage() || len(out.GetTracks()) != len(c.res.Tracks) {
				t.Fatalf("result %v", out)
			}
			if len(out.GetGroups()) != 1 || out.GetGroups()[0].GetSource() != "library" || len(out.GetGroups()[0].GetTracks()) != len(c.res.Tracks) {
				t.Fatalf("groups %v", out.GetGroups())
			}
			if len(c.res.Tracks) > 0 {
				got := out.GetTracks()[0]
				want := c.wantTitle
				if want == "" {
					want = "T"
				}
				if got.GetRef().GetId() != "7" || got.GetRef().GetSource() != "local" || got.GetTitle() != want ||
					got.GetArtist() != "A" || got.GetAlbum() != "B" || got.GetDurationMs() != 61500 {
					t.Fatalf("track %v", got)
				}
			}
		})
	}
}

func groupSummary(out *kookboxv1.SearchResult) []string {
	var s []string
	for _, g := range out.GetGroups() {
		item := g.GetSource() + ":" + g.GetStatus().String()[len("SEARCH_GROUP_STATUS_"):]
		for _, t := range g.GetTracks() {
			item += " " + t.GetRef().GetId()
		}
		s = append(s, item)
	}
	return s
}

func TestMergedSearchGroupsLibraryFirst(t *testing.T) {
	lib := &fakeLibrary{res: source.Results{Tracks: []source.Track{
		{Ref: source.TrackRef{Source: "local", ID: "1"}, Title: "Local", ISRC: "GB-ABC-12-00001"},
		{Ref: source.TrackRef{Source: "subsonic:home", ID: "n1"}, Title: "Admitted"},
	}}}
	nav := &fakeSource{id: "subsonic:home", res: source.Results{More: true, Tracks: []source.Track{
		{Ref: source.TrackRef{Source: "subsonic:home", ID: "n1"}, Title: "Admitted", Art: &source.ArtRef{Source: "subsonic:home", ID: "a1"}},
		{Ref: source.TrackRef{Source: "subsonic:home", ID: "n2"}, Title: "Same recording", ISRC: "GBABC1200001"},
	}}}
	down := &fakeSource{id: "subsonic:down", err: source.ErrUnavailable}
	s := testSearcher(lib, nav, down)
	out, e := s.Search(t.Context(), auth.Principal{}, "main", &kookboxv1.Search{Query: "x", Merged: true})
	if e != nil {
		t.Fatal(e)
	}
	want := []string{"library:OK 1 n1", "subsonic:home:OK n2", "subsonic:down:UNAVAILABLE"}
	if got := groupSummary(out); !slices.Equal(got, want) {
		t.Fatalf("groups %v, want %v", got, want)
	}
	if g := out.Groups[1]; !g.GetMore() || g.GetLabel() != "home" {
		t.Errorf("navidrome group %v", g)
	}
	if got := out.Groups[0].Tracks[0].GetAlsoOn(); !slices.Equal(got, []string{"home"}) {
		t.Errorf("local also on %v", got)
	}
	if got := out.Groups[1].Tracks[0].GetAlsoOn(); !slices.Equal(got, []string{"Local files"}) {
		t.Errorf("navidrome also on %v", got)
	}
	if out.Groups[2].GetDetail() != "down isn't answering right now" {
		t.Errorf("detail %q", out.Groups[2].GetDetail())
	}
	if nav.got[0] != (source.Page{Limit: 10}) || lib.got[0] != (source.Page{Limit: 20}) {
		t.Errorf("pages: navidrome %v library %v", nav.got, lib.got)
	}
	if srcs := lib.q[0].Sources; !slices.Equal(srcs, []string{"local", "subsonic:down", "subsonic:home"}) {
		t.Errorf("library sources %v", srcs)
	}
	if len(out.GetTracks()) != 0 {
		t.Errorf("merged result filled flat tracks")
	}
	if len(nav.res.Tracks) != 2 {
		t.Errorf("dedupe changed the source's own results")
	}
	if got := out.Groups[0].Tracks[1].GetArtUrl(); got != "/art/subsonic:home/a1" {
		t.Errorf("library copy art %q", got)
	}
}

func TestMergedSearchOutsideARoomIsLibraryOnly(t *testing.T) {
	nav := &fakeSource{id: "subsonic:home"}
	s := testSearcher(&fakeLibrary{}, nav)
	out, e := s.Search(t.Context(), auth.Principal{}, "", &kookboxv1.Search{Query: "x", Merged: true})
	if got := groupSummary(out); e != nil || !slices.Equal(got, []string{"library:OK"}) || nav.calls != 0 {
		t.Fatalf("groups %v %v, navidrome called %d times", got, e, nav.calls)
	}
}

func TestMergedSearchReturnsPartialResultsAtTheDeadline(t *testing.T) {
	lib := &fakeLibrary{res: source.Results{Tracks: []source.Track{{Ref: source.TrackRef{Source: "local", ID: "1"}}}}}
	slow := &fakeSource{id: "subsonic:slow", wait: time.Second, res: source.Results{Tracks: []source.Track{{Ref: source.TrackRef{Source: "subsonic:slow", ID: "s"}}}}}
	fast := &fakeSource{id: "subsonic:fast", res: source.Results{Tracks: []source.Track{{Ref: source.TrackRef{Source: "subsonic:fast", ID: "f"}}}}}
	s := testSearcher(lib, slow, fast)
	s.budget = 100 * time.Millisecond
	start := time.Now()
	out, e := s.Search(t.Context(), auth.Principal{}, "main", &kookboxv1.Search{Query: "x", Merged: true})
	if took := time.Since(start); took > 400*time.Millisecond {
		t.Fatalf("took %v", took)
	}
	want := []string{"library:OK 1", "subsonic:slow:TIMED_OUT", "subsonic:fast:OK f"}
	if got := groupSummary(out); e != nil || !slices.Equal(got, want) {
		t.Fatalf("groups %v %v, want %v", got, e, want)
	}
}

func TestMergedSearchAcceptanceBudget(t *testing.T) {
	lib := &fakeLibrary{res: source.Results{Tracks: []source.Track{{Ref: source.TrackRef{Source: "local", ID: "1"}}}}}
	slow := &fakeSource{id: "subsonic:home", wait: 3 * time.Second}
	start := time.Now()
	out, _ := testSearcher(lib, slow).Search(t.Context(), auth.Principal{}, "main", &kookboxv1.Search{Query: "x", Merged: true})
	if took := time.Since(start); took < searchBudget || took > searchBudget+300*time.Millisecond {
		t.Fatalf("answered after %v, want the %v budget", took, searchBudget)
	}
	if got := groupSummary(out); !slices.Equal(got, []string{"library:OK 1", "subsonic:home:TIMED_OUT"}) {
		t.Fatalf("groups %v", got)
	}
}

func TestLibrarySearchIsNotCutOffByTheRemoteBudget(t *testing.T) {
	lib := &fakeLibrary{wait: 200 * time.Millisecond, res: source.Results{Tracks: []source.Track{{Ref: source.TrackRef{Source: "local", ID: "1"}}}}}
	s := testSearcher(lib)
	s.budget = 50 * time.Millisecond
	for _, src := range []string{"", "library", "local"} {
		out, e := s.Search(t.Context(), auth.Principal{}, "main", &kookboxv1.Search{Query: "x", Source: src})
		if e != nil || len(out.GetTracks()) != 1 {
			t.Fatalf("source %q: %v %v", src, out, e)
		}
	}
}

func TestCancelledLibrarySearchIsNotInternal(t *testing.T) {
	ctx, cancel := context.WithTimeout(t.Context(), 50*time.Millisecond)
	defer cancel()
	_, e := testSearcher(&fakeLibrary{wait: time.Second}).Search(ctx, auth.Principal{}, "main", &kookboxv1.Search{Query: "x"})
	if e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
		t.Fatalf("error %v, want UNAVAILABLE", e)
	}
}

func TestRemoteSearchKeepsTheBudget(t *testing.T) {
	slow := &fakeSource{id: "subsonic:slow", wait: time.Second, cancellable: true}
	s := testSearcher(&fakeLibrary{}, slow)
	s.budget = 50 * time.Millisecond
	start := time.Now()
	_, e := s.Search(t.Context(), auth.Principal{}, "main", &kookboxv1.Search{Query: "x", Source: "subsonic:slow"})
	if took := time.Since(start); took > 400*time.Millisecond || e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
		t.Fatalf("took %v, error %v", took, e)
	}
}

func TestRecentlyAddedFilter(t *testing.T) {
	lib := &fakeLibrary{}
	nav := &fakeSource{id: "subsonic:home"}
	s := testSearcher(lib, nav)
	now := time.Date(2026, 12, 17, 12, 0, 0, 0, time.UTC)
	s.now = func() time.Time { return now }
	out, e := s.Search(t.Context(), auth.Principal{}, "main", &kookboxv1.Search{Merged: true, Filter: kookboxv1.SearchFilter_SEARCH_FILTER_RECENTLY_ADDED})
	if e != nil || len(out.GetGroups()) != 1 || nav.calls != 0 {
		t.Fatalf("filtered search: %v %v, navidrome called %d times", out, e, nav.calls)
	}
	if got := lib.q[0].AddedSince; !got.Equal(now.Add(-7*24*time.Hour)) || lib.q[0].Text != "" {
		t.Fatalf("query %+v", lib.q[0])
	}
	remote := &kookboxv1.Search{Source: "subsonic:home", Query: "x", Filter: kookboxv1.SearchFilter_SEARCH_FILTER_RECENTLY_ADDED}
	if _, e := s.Search(t.Context(), auth.Principal{}, "main", remote); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
		t.Fatalf("filter on a remote source: %v", e)
	}
}

func TestRemoteGroupPagesAndCaches(t *testing.T) {
	nav := &fakeSource{id: "subsonic:home", res: source.Results{Tracks: []source.Track{{Ref: source.TrackRef{Source: "subsonic:home", ID: "n"}}}, More: true}}
	s := testSearcher(&fakeLibrary{}, nav)
	s.cache = newSearchCache()
	q := &kookboxv1.Search{Query: "x", Source: "subsonic:home", Page: 1}
	for range 2 {
		out, e := s.Search(t.Context(), auth.Principal{}, "main", q)
		if e != nil || out.GetTotal() != 12 || len(out.GetGroups()) != 1 || out.Groups[0].GetSource() != "subsonic:home" {
			t.Fatalf("page: %v %v", out, e)
		}
	}
	if nav.calls != 1 || nav.got[0] != (source.Page{Offset: 10, Limit: 10}) {
		t.Fatalf("source called %d times with %v", nav.calls, nav.got)
	}
	s.cache.now = func() time.Time { return time.Now().Add(searchCacheTTL) }
	if _, e := s.Search(t.Context(), auth.Principal{}, "main", q); e != nil || nav.calls != 2 {
		t.Fatalf("expired cache: %v, %d calls", e, nav.calls)
	}
	if _, e := s.Search(t.Context(), auth.Principal{}, "", q); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_DENIED {
		t.Fatalf("remote search outside a room: %v", e)
	}
	if _, e := s.Search(t.Context(), auth.Principal{}, "main", &kookboxv1.Search{Query: "x", Source: "subsonic:gone"}); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
		t.Fatalf("unconfigured source: %v", e)
	}
}

func TestSearchCacheEvicts(t *testing.T) {
	c := newSearchCache()
	src := &fakeSource{id: "s"}
	for i := range searchCacheSize + 5 {
		if _, err := c.search(t.Context(), src, "q", source.Page{Offset: i, Limit: 1}); err != nil {
			t.Fatal(err)
		}
	}
	if len(c.entries) > searchCacheSize {
		t.Fatalf("%d entries", len(c.entries))
	}
}

func TestCatalogPlayable(t *testing.T) {
	cat := newCatalog(nil, discard(), local.New(nil, ""), []source.MusicSource{&fakeSource{id: "subsonic:home"}}, nil)
	var ue *room.UnavailableError
	for src, ok := range map[string]bool{"local": true, "subsonic:home": true, "subsonic:old": false, "spotify": false} {
		err := cat.Playable(t.Context(), 1, src)
		if (err == nil) != ok || (!ok && !errors.As(err, &ue)) {
			t.Errorf("%s: %v", src, err)
		}
	}
	if !slices.Equal(cat.Configured(), []string{"local", "subsonic:home"}) {
		t.Errorf("configured %v", cat.Configured())
	}
	if _, err := cat.Admit(t.Context(), 1, "subsonic:old", "x"); !errors.As(err, &ue) {
		t.Errorf("admit from an unconfigured source: %v", err)
	}
	if _, err := cat.Admit(t.Context(), 1, "local", "1"); !errors.Is(err, room.ErrGone) {
		t.Errorf("admit a local track: %v", err)
	}
}
