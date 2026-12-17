package spotify

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strconv"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
)

func fakeTrack(i int) map[string]any {
	return map[string]any{
		"id":           fmt.Sprintf("%022d", i),
		"name":         fmt.Sprintf("Song %d", i),
		"duration_ms":  213560,
		"disc_number":  1,
		"track_number": i,
		"artists":      []any{map[string]any{"name": "A"}, map[string]any{"name": "B"}},
		"album": map[string]any{"name": "Album", "images": []any{
			map[string]any{"url": "https://i.scdn.co/image/" + fmt.Sprintf("%040x", 1), "width": 1000},
			map[string]any{"url": "https://i.scdn.co/image/" + fmt.Sprintf("%040x", 2), "width": 640},
			map[string]any{"url": "https://i.scdn.co/image/" + fmt.Sprintf("%040x", 3), "width": 64},
		}},
		"external_ids": map[string]any{"isrc": "GBAAA0000001"},
	}
}

func TestSearchPaging(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	const total = 23
	var limits []string
	fx.f.handle("GET /search", func(w http.ResponseWriter, r *http.Request) {
		q := r.URL.Query()
		if noMarket(w, r) {
			return
		}
		limits = append(limits, q.Get("limit"))
		off, _ := strconv.Atoi(q.Get("offset"))
		lim, _ := strconv.Atoi(q.Get("limit"))
		var items []any
		for i := off; i < min(off+lim, total); i++ {
			tr := fakeTrack(i)
			if i == 3 {
				tr["is_playable"] = false
			}
			items = append(items, tr)
		}
		writeJSON(w, http.StatusOK, map[string]any{"tracks": map[string]any{"items": items, "total": 9999}})
	})
	src := NewSource(fx.a)

	res, err := src.Search(context.Background(), source.Query{Text: "song"}, source.Page{Offset: 0, Limit: 20})
	if err != nil || len(res.Tracks) != 19 || !res.More {
		t.Fatalf("page 1: %d tracks, more %v, %v", len(res.Tracks), res.More, err)
	}
	if fmt.Sprint(limits) != "[10 10]" {
		t.Fatalf("limits = %v", limits)
	}
	res, err = src.Search(context.Background(), source.Query{Text: "song"}, source.Page{Offset: 20, Limit: 20})
	if err != nil || len(res.Tracks) != 3 || res.More {
		t.Fatalf("page 2: %d tracks, more %v, %v", len(res.Tracks), res.More, err)
	}
	tr := res.Tracks[0]
	if tr.Ref != (source.TrackRef{Source: ID, ID: fmt.Sprintf("%022d", 20)}) || tr.Artist != "A, B" ||
		tr.Duration != 213560*time.Millisecond || tr.Art == nil || tr.Art.ID != fmt.Sprintf("%040x", 2) || tr.ISRC == "" {
		t.Fatalf("track = %+v", tr)
	}
}

// noMarket answers as Spotify does when market=from_token is sent without the user-read-private scope.
func noMarket(w http.ResponseWriter, r *http.Request) bool {
	if !r.URL.Query().Has("market") {
		return false
	}
	writeJSON(w, http.StatusForbidden, map[string]any{"error": map[string]any{"status": 403, "message": "Insufficient client scope"}})
	return true
}

func TestAPIErrorsCarrySpotifysMessage(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	fx.f.handle("GET /search", func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusForbidden, map[string]any{"error": map[string]any{"status": 403, "message": "Insufficient client scope\n"}})
	})
	_, err := NewSource(fx.a).Search(context.Background(), source.Query{Text: "song"}, source.Page{Limit: 10})
	if err == nil || err.Error() != "spotify api 403: Insufficient client scope" {
		t.Fatalf("err = %v", err)
	}
}

func TestResolve(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	id := fmt.Sprintf("%022d", 7)
	fx.f.handle("GET /tracks/"+id, func(w http.ResponseWriter, r *http.Request) {
		if noMarket(w, r) {
			return
		}
		writeJSON(w, http.StatusOK, fakeTrack(7))
	})
	old := fmt.Sprintf("%022d", 70)
	fx.f.handle("GET /tracks/"+old, func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusOK, fakeTrack(71))
	})
	src := NewSource(fx.a)
	tr, err := src.Resolve(context.Background(), source.TrackRef{Source: ID, ID: id})
	if err != nil || tr.Title != "Song 7" {
		t.Fatalf("Resolve = %+v, %v", tr, err)
	}
	if tr, err := src.Resolve(context.Background(), source.TrackRef{Source: ID, ID: old}); err != nil || tr.Ref.ID != fmt.Sprintf("%022d", 71) {
		t.Fatalf("relinked Resolve = %+v, %v", tr, err)
	}
	for _, bad := range []string{"../me/player", "short", id + "x"} {
		if _, err := src.Resolve(context.Background(), source.TrackRef{Source: ID, ID: bad}); !errors.Is(err, source.ErrNotFound) {
			t.Errorf("Resolve(%q) err = %v", bad, err)
		}
	}
	if _, err := src.Resolve(context.Background(), source.TrackRef{Source: ID, ID: fmt.Sprintf("%022d", 8)}); !errors.Is(err, source.ErrNotFound) {
		t.Errorf("missing track err = %v", err)
	}
}

func TestArt(t *testing.T) {
	fx := newFixture(t)
	img := fmt.Sprintf("%040x", 2)
	fx.f.srv.Config.Handler = http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/image/"+img || r.Header.Get("Authorization") != "" {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Type", "image/jpeg")
		_, _ = w.Write([]byte("jpeg"))
	})
	src := NewSource(fx.a)
	rc, typ, err := src.Art(context.Background(), source.ArtRef{Source: ID, ID: img})
	if err != nil {
		t.Fatal(err)
	}
	body, _ := io.ReadAll(rc)
	rc.Close()
	if string(body) != "jpeg" || typ != "image/jpeg" {
		t.Fatalf("art = %q %q", body, typ)
	}
	for _, bad := range []string{"https://evil.example/x", "../v1/me", "ABCDEF"} {
		if _, _, err := src.Art(context.Background(), source.ArtRef{Source: ID, ID: bad}); !errors.Is(err, source.ErrNotFound) {
			t.Errorf("Art(%q) err = %v", bad, err)
		}
	}
}
