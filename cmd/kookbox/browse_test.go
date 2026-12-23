package main

import (
	"errors"
	"testing"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/local"
)

func TestSourceSearcherBrowse(t *testing.T) {
	now := time.UnixMilli(10 * 24 * 3600 * 1000)
	artist := func(id string) *kookboxv1.BrowseNode {
		return &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ARTIST, Id: id}
	}
	cases := []struct {
		name     string
		q        *kookboxv1.Browse
		want     local.LibraryBrowse
		wantPage source.Page
		wantCode kookboxv1.ErrorCode
	}{
		{name: "root default page", q: &kookboxv1.Browse{}, want: local.LibraryBrowse{Level: local.LibraryArtists}, wantPage: source.Page{Limit: 100}},
		{name: "seek", q: &kookboxv1.Browse{Seek: " ab ", Offset: 7, Limit: 500},
			want: local.LibraryBrowse{Level: local.LibraryArtists, Seek: "ab"}, wantPage: source.Page{Offset: 7, Limit: 200}},
		{name: "recently added", q: &kookboxv1.Browse{Filter: kookboxv1.SearchFilter_SEARCH_FILTER_RECENTLY_ADDED},
			want: local.LibraryBrowse{Level: local.LibraryArtists, AddedSince: now.Add(-recentlyAdded)}, wantPage: source.Page{Limit: 100}},
		{name: "artist", q: &kookboxv1.Browse{Node: artist("12"), Offset: 3, Limit: 20},
			want: local.LibraryBrowse{Level: local.LibraryArtist, ID: 12}, wantPage: source.Page{Offset: 3, Limit: 20}},
		{name: "unknown artist", q: &kookboxv1.Browse{Node: artist("")}, want: local.LibraryBrowse{Level: local.LibraryArtist}, wantPage: source.Page{Limit: 100}},
		{name: "loose", q: &kookboxv1.Browse{Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_LOOSE, Id: "4"}},
			want: local.LibraryBrowse{Level: local.LibraryLoose, ID: 4}, wantPage: source.Page{Limit: 100}},
		{name: "album", q: &kookboxv1.Browse{Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ALBUM, Id: "9"}},
			want: local.LibraryBrowse{Level: local.LibraryAlbum, ID: 9}, wantPage: source.Page{Limit: 100}},
		{name: "album without id", q: &kookboxv1.Browse{Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ALBUM}},
			wantCode: kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		{name: "bad id", q: &kookboxv1.Browse{Node: artist("x")}, wantCode: kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		{name: "negative id", q: &kookboxv1.Browse{Node: artist("-1")}, wantCode: kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		{name: "seek below the root", q: &kookboxv1.Browse{Node: artist("1"), Seek: "a"}, wantCode: kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		{name: "unknown kind", q: &kookboxv1.Browse{Node: &kookboxv1.BrowseNode{Kind: 99}}, wantCode: kookboxv1.ErrorCode_ERROR_CODE_INVALID},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			lib := &fakeLibrary{}
			s := testSearcher(lib)
			s.now = func() time.Time { return now }
			out, e := s.Browse(t.Context(), auth.Principal{}, "", c.q)
			if c.wantCode != kookboxv1.ErrorCode_ERROR_CODE_UNSPECIFIED {
				if e.GetCode() != c.wantCode || out != nil || len(lib.browsed) != 0 {
					t.Fatalf("got %v, %v; want code %v", out, e, c.wantCode)
				}
				return
			}
			if e != nil || len(lib.browsed) != 1 {
				t.Fatalf("error %v, calls %v", e, lib.browsed)
			}
			got := lib.browsed[0]
			if got.Level != c.want.Level || got.ID != c.want.ID || got.Seek != c.want.Seek || !got.AddedSince.Equal(c.want.AddedSince) ||
				len(got.Sources) != 1 || got.Sources[0] != "local" || lib.got[0] != c.wantPage {
				t.Fatalf("browsed %+v page %v", got, lib.got[0])
			}
		})
	}
}

func TestSourceSearcherBrowseRenders(t *testing.T) {
	added := time.UnixMilli(5000)
	lib := &fakeLibrary{listing: local.LibraryListing{
		Nodes: []local.LibraryNode{
			{Level: local.LibraryArtist, Title: "Unknown artist", NewestAdded: added},
			{Level: local.LibraryLoose, ID: 3, Title: "Other tracks"},
			{Level: local.LibraryAlbum, ID: 8, Title: "Gold", Year: 1992, AlbumSource: "local"},
			{Level: local.LibraryAlbum, ID: 9, Title: "Mixed"},
		},
		Tracks:  []source.Track{{Ref: source.TrackRef{Source: "spotify", ID: "abc"}, Title: "a\xffb", AddedAt: added}},
		More:    true,
		Offset:  40,
		Matched: true,
	}}
	out, e := testSearcher(lib).Browse(t.Context(), auth.Principal{}, "", &kookboxv1.Browse{})
	if e != nil {
		t.Fatal(e)
	}
	if !out.GetMore() || out.GetOffset() != 40 || !out.GetMatched() || len(out.GetNodes()) != 4 {
		t.Fatalf("result %v", out)
	}
	n := out.GetNodes()
	if n[0].GetRef().GetKind() != kookboxv1.BrowseKind_BROWSE_KIND_ARTIST || n[0].GetRef().GetId() != "" || n[0].GetNewestAddedUnixMs() != 5000 {
		t.Errorf("unknown artist %v", n[0])
	}
	if n[1].GetRef().GetKind() != kookboxv1.BrowseKind_BROWSE_KIND_LOOSE || n[1].GetRef().GetId() != "3" || n[1].GetAlbum() != nil {
		t.Errorf("loose %v", n[1])
	}
	if a := n[2].GetAlbum(); a.GetSource() != "local" || a.GetId() != "8" || n[2].GetYear() != 1992 {
		t.Errorf("album %v", n[2])
	}
	if n[3].GetAlbum() != nil {
		t.Errorf("mixed album must not be requestable whole: %v", n[3])
	}
	tr := out.GetTracks()[0]
	if tr.GetTitle() != "a�b" || tr.GetAddedUnixMs() != 5000 || tr.GetLink() != "https://open.spotify.com/track/abc" {
		t.Errorf("track %v", tr)
	}
}

func TestSourceSearcherBrowseFailure(t *testing.T) {
	_, e := testSearcher(&fakeLibrary{err: errors.New("boom")}).Browse(t.Context(), auth.Principal{}, "", &kookboxv1.Browse{})
	if e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INTERNAL {
		t.Fatalf("error %v", e)
	}
}

func TestBrowseSource(t *testing.T) {
	node := func(kind kookboxv1.BrowseKind) *kookboxv1.BrowseNode {
		return &kookboxv1.BrowseNode{Kind: kind, Id: "x"}
	}
	album := node(kookboxv1.BrowseKind_BROWSE_KIND_ALBUM)
	art := &source.ArtRef{Source: "subsonic:home", ID: "c"}
	cases := []struct {
		name     string
		q        *kookboxv1.Browse
		err      error
		wantCode kookboxv1.ErrorCode
		want     string
	}{
		{name: "artist", q: &kookboxv1.Browse{Source: "subsonic:home", Node: node(kookboxv1.BrowseKind_BROWSE_KIND_ARTIST)}},
		{name: "unknown source", q: &kookboxv1.Browse{Source: "nope", Node: album}, wantCode: kookboxv1.ErrorCode_ERROR_CODE_INVALID, want: "unknown source"},
		{name: "no node", q: &kookboxv1.Browse{Source: "subsonic:home"}, wantCode: kookboxv1.ErrorCode_ERROR_CODE_INVALID, want: "name an artist or album to open"},
		{name: "gone", q: &kookboxv1.Browse{Source: "subsonic:home", Node: album}, err: source.ErrNotFound,
			wantCode: kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, want: "home no longer has that"},
		{name: "down", q: &kookboxv1.Browse{Source: "subsonic:home", Node: album}, err: source.ErrUnavailable,
			wantCode: kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, want: "home isn't answering right now"},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			src := &fakeSource{id: "subsonic:home", err: c.err, res: source.Results{More: true, Nodes: []source.Node{
				{Ref: source.NodeRef{Source: "subsonic:home", Kind: source.NodeAlbum, ID: "a"}, Title: "Gold", Year: 1992, Subtitle: "Single", Art: art},
			}}}
			s := testSearcher(&fakeLibrary{}, src)
			s.cache = newSearchCache()
			out, e := s.Browse(t.Context(), auth.Principal{}, "main", c.q)
			if e.GetCode() != c.wantCode || e.GetDetail() != c.want {
				t.Fatalf("error %v", e)
			}
			if e != nil {
				return
			}
			n := out.GetNodes()[0]
			if !out.GetMore() || n.GetTitle() != "Gold" || n.GetSubtitle() != "Single" || n.GetArtUrl() != art.Path() || n.GetRef().GetId() != "a" {
				t.Fatalf("result %v", out)
			}
			if _, e := s.Browse(t.Context(), auth.Principal{}, "main", c.q); e != nil || len(src.browsed) != 1 {
				t.Fatalf("a repeat asked the source again: %v %v", src.browsed, e)
			}
		})
	}
}
