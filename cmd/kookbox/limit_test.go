package main

import (
	"slices"
	"testing"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/theme"
)

func TestSearchFollowsTheRoomsLimit(t *testing.T) {
	lib, nav := &fakeLibrary{}, &fakeSource{id: "subsonic:home"}
	s := testSearcher(lib, nav)
	limit := theme.ActiveLimit{Limit: theme.Limit{Filter: theme.TagFilter{Only: []string{"xmas"}, Never: []string{"loud"}}, Library: true, SearchOnly: true}, SearchEvent: "Christmas"}
	s.limits = func(slug string) theme.ActiveLimit {
		if slug != "main" {
			t.Errorf("limit of room %q", slug)
		}
		return limit
	}
	merged := &kookboxv1.Search{Query: "x", Merged: true}
	out, e := s.Search(t.Context(), auth.Principal{}, "main", merged)
	if got := groupSummary(out); e != nil || !slices.Equal(got, []string{"library:OK"}) {
		t.Fatalf("groups %v %v", got, e)
	}
	if w := lib.q[0].Within; !slices.Equal(w.Only, []string{"xmas"}) || !slices.Equal(w.Never, []string{"loud"}) {
		t.Fatalf("library searched within %v", w)
	}
	_, e = s.Search(t.Context(), auth.Principal{}, "main", &kookboxv1.Search{Query: "x", Source: "subsonic:home", Page: 1})
	if e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_DENIED || nav.calls != 0 {
		t.Fatalf("paging a hidden source: %v, %d calls", e, nav.calls)
	}
	album := &kookboxv1.Browse{Source: "subsonic:home", Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ALBUM, Id: "a"}}
	if _, e := s.Browse(t.Context(), auth.Principal{}, "main", album); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_DENIED || len(nav.browsed) != 0 {
		t.Fatalf("opening a hidden source's album: %v %v", nav.browsed, e)
	}
	if _, e := s.Browse(t.Context(), auth.Principal{}, "main", &kookboxv1.Browse{}); e != nil || !slices.Equal(lib.browsed[0].Within.Only, []string{"xmas"}) {
		t.Fatalf("browsed %v %v", lib.browsed, e)
	}

	limit.Library, limit.SearchOnly = false, false
	out, e = s.Search(t.Context(), auth.Principal{}, "main", merged)
	if got := groupSummary(out); e != nil || len(got) != 2 || len(lib.q[1].Within.Only) != 0 {
		t.Fatalf("after the event: groups %v %v, within %v", got, e, lib.q[1].Within)
	}
}
