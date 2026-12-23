package spotify

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"net/url"
	"testing"

	"github.com/jpmarr/kookbox/internal/source"
)

func fakeAlbum(i int, kind string) map[string]any {
	return map[string]any{
		"id": fmt.Sprintf("%022d", i), "name": fmt.Sprintf("Album %d", i), "album_type": kind, "release_date": "2001-03-12",
		"artists": []any{map[string]any{"name": "A"}},
		"images":  []any{map[string]any{"url": "https://i.scdn.co/image/" + fmt.Sprintf("%040x", i), "width": 640}},
	}
}

func TestSearchFindsArtistsAndAlbumsInOneCall(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	var types []string
	fx.f.handle("GET /search", func(w http.ResponseWriter, r *http.Request) {
		types = append(types, r.URL.Query().Get("type"))
		body := map[string]any{"tracks": map[string]any{"items": []any{fakeTrack(1)}}}
		if len(types) == 1 {
			body["artists"] = map[string]any{"items": []any{map[string]any{"id": fmt.Sprintf("%022d", 5), "name": "A"}}}
			body["albums"] = map[string]any{"items": []any{fakeAlbum(6, "album")}}
		}
		writeJSON(w, http.StatusOK, body)
	})
	src := NewSource(fx.a)
	res, err := src.Search(context.Background(), source.Query{Text: "a"}, source.Page{Limit: 10})
	if err != nil || len(res.Tracks) != 1 || len(res.Nodes) != 2 {
		t.Fatalf("results %+v, %v", res, err)
	}
	artist, album := res.Nodes[0], res.Nodes[1]
	if artist.Ref.Kind != source.NodeArtist || artist.Title != "A" || artist.Art != nil {
		t.Errorf("artist %+v", artist)
	}
	if album.Ref.Kind != source.NodeAlbum || album.Year != 2001 || album.Subtitle != "A" || album.Art == nil {
		t.Errorf("album %+v", album)
	}
	if _, err := src.Search(context.Background(), source.Query{Text: "a"}, source.Page{Offset: 10, Limit: 10}); err != nil {
		t.Fatal(err)
	}
	if fmt.Sprint(types) != "[track,artist,album track]" {
		t.Errorf("types %q", types)
	}
}

func TestBrowseArtist(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	id := fmt.Sprintf("%022d", 5)
	var got url.Values
	fx.f.handle("GET /artists/"+id+"/albums", func(w http.ResponseWriter, r *http.Request) {
		got = r.URL.Query()
		writeJSON(w, http.StatusOK, map[string]any{"items": []any{fakeAlbum(1, "album"), fakeAlbum(2, "single")}, "next": "more"})
	})
	res, err := NewSource(fx.a).Browse(context.Background(), source.NodeRef{Source: ID, Kind: source.NodeArtist, ID: id}, source.Page{Offset: 10, Limit: 100})
	if err != nil || len(res.Nodes) != 2 || !res.More {
		t.Fatalf("results %+v, %v", res, err)
	}
	if got.Get("limit") != "10" || got.Get("offset") != "10" || got.Get("include_groups") != "album,single" {
		t.Errorf("query %v", got)
	}
	if res.Nodes[0].Subtitle != "" || res.Nodes[1].Subtitle != "Single" {
		t.Errorf("nodes %+v", res.Nodes)
	}
}

func TestBrowseAlbumReadsEveryPage(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	id := fmt.Sprintf("%022d", 6)
	items := func(from, n int) (out []any) {
		for i := from; i < from+n; i++ {
			tr := fakeTrack(i)
			delete(tr, "album")
			if i == 3 {
				tr["is_playable"] = false
			}
			out = append(out, tr)
		}
		return out
	}
	fx.f.handle("GET /albums/"+id, func(w http.ResponseWriter, _ *http.Request) {
		al := fakeAlbum(6, "album")
		al["tracks"] = map[string]any{"items": items(0, 50), "next": "more"}
		writeJSON(w, http.StatusOK, al)
	})
	fx.f.handle("GET /albums/"+id+"/tracks", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Query().Get("offset") != "50" {
			t.Errorf("offset %s", r.URL.Query().Get("offset"))
		}
		writeJSON(w, http.StatusOK, map[string]any{"items": items(50, 5), "next": nil})
	})
	node := source.NodeRef{Source: ID, Kind: source.NodeAlbum, ID: id}
	res, err := NewSource(fx.a).Browse(context.Background(), node, source.Page{Limit: 100})
	if err != nil || len(res.Tracks) != 54 || res.More {
		t.Fatalf("%d tracks, more %v, %v", len(res.Tracks), res.More, err)
	}
	if tr := res.Tracks[53]; tr.Album != "Album 6" || tr.Art == nil {
		t.Errorf("track %+v", tr)
	}
}

func TestBrowseRejectsOtherNodes(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	id := fmt.Sprintf("%022d", 6)
	for _, n := range []source.NodeRef{
		{Source: ID}, {Source: ID, ID: id}, {Source: "other", Kind: source.NodeAlbum, ID: id}, {Source: ID, Kind: source.NodeAlbum, ID: "../me"},
	} {
		if _, err := NewSource(fx.a).Browse(context.Background(), n, source.Page{Limit: 10}); !errors.Is(err, source.ErrNotFound) {
			t.Errorf("%+v: %v", n, err)
		}
	}
}
