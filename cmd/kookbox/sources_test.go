package main

import (
	"bytes"
	"context"
	"database/sql"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type stubSource struct {
	source.MusicSource
	id     string
	opened []source.TrackRef
	art    []byte
	artErr error
}

func (s *stubSource) ID() string { return s.id }

func (s *stubSource) Open(_ context.Context, ref source.TrackRef, _ time.Duration) (io.ReadCloser, error) {
	s.opened = append(s.opened, ref)
	return io.NopCloser(strings.NewReader("pcm")), nil
}

func (s *stubSource) Art(_ context.Context, _ source.ArtRef) (io.ReadCloser, string, error) {
	if s.artErr != nil {
		return nil, "", s.artErr
	}
	return io.NopCloser(bytes.NewReader(s.art)), "image/svg+xml", nil
}

type stubViews map[int64]db.GetTrackViewRow

func (v stubViews) GetTrackView(_ context.Context, id int64) (db.GetTrackViewRow, error) {
	row, ok := v[id]
	if !ok {
		return db.GetTrackViewRow{}, sql.ErrNoRows
	}
	return row, nil
}

func TestSourceSetOpenRoutesBySource(t *testing.T) {
	loc := &stubSource{id: "local"}
	nav := &stubSource{id: "subsonic:home"}
	views := stubViews{
		7: {ID: 7, Source: "subsonic:home", SourceRef: "song-abc"},
		8: {ID: 8, Source: "subsonic:home", SourceRef: "gone", RemovedAt: sql.NullInt64{Int64: 1, Valid: true}},
		9: {ID: 9, Source: "local", SourceRef: "/m/a.flac"},
	}
	set := newSourceSet(views, loc, nav)
	if _, err := set.open(t.Context(), room.Track{ID: 3, Source: "local"}, 0); err != nil {
		t.Fatal(err)
	}
	if _, err := set.open(t.Context(), room.Track{ID: 7, Source: "subsonic:home"}, 0); err != nil {
		t.Fatal(err)
	}
	if loc.opened[0] != (source.TrackRef{Source: "local", ID: "3"}) || nav.opened[0] != (source.TrackRef{Source: "subsonic:home", ID: "song-abc"}) {
		t.Fatalf("local opened %v, subsonic opened %v", loc.opened, nav.opened)
	}
	for _, tr := range []room.Track{{ID: 8, Source: "subsonic:home"}, {ID: 9, Source: "subsonic:home"}, {ID: 99, Source: "subsonic:home"}} {
		if _, err := set.open(t.Context(), tr, 0); !errors.Is(err, source.ErrNotFound) {
			t.Errorf("track %d: got %v, want not found", tr.ID, err)
		}
	}
	if _, err := set.open(t.Context(), room.Track{ID: 1, Source: "spotify"}, 0); !errors.Is(err, source.ErrUnavailable) {
		t.Errorf("unknown source: %v", err)
	}
}

var pngBytes = append([]byte("\x89PNG\r\n\x1a\n"), make([]byte, 64)...)

func TestServeArt(t *testing.T) {
	nav := &stubSource{id: "subsonic:home", art: pngBytes}
	svg := &stubSource{id: "svg", art: []byte(`<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>`)}
	big := &stubSource{id: "big", art: append(append([]byte{}, pngBytes...), make([]byte, maxArtBytes)...)}
	missing := &stubSource{id: "missing", artErr: source.ErrNotFound}
	down := &stubSource{id: "down", artErr: source.ErrUnavailable}
	set := newSourceSet(stubViews{}, nav, svg, big, missing, down)
	mux := http.NewServeMux()
	mux.Handle("GET /art/{source}/{id}", set.serveArt(discard()))
	get := func(path string) *httptest.ResponseRecorder {
		rec := httptest.NewRecorder()
		mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, path, nil))
		return rec
	}
	rec := get((&source.ArtRef{Source: "subsonic:home", ID: "al-1"}).Path())
	if rec.Code != http.StatusOK || !bytes.Equal(rec.Body.Bytes(), pngBytes) {
		t.Fatalf("png: %d", rec.Code)
	}
	if rev := get((&source.ArtRef{Source: "subsonic:home", ID: "al-1", Rev: "r1"}).Path()); rev.Code != http.StatusOK || !bytes.Equal(rev.Body.Bytes(), pngBytes) {
		t.Fatalf("png with rev: %d", rev.Code)
	}
	h := rec.Header()
	if h.Get("Content-Type") != "image/png" || h.Get("X-Content-Type-Options") != "nosniff" ||
		h.Get("Cross-Origin-Resource-Policy") != "same-origin" || h.Get("Cache-Control") != "private, no-cache" || h.Get("ETag") == "" {
		t.Errorf("headers: %v", h)
	}
	req := httptest.NewRequest(http.MethodGet, (&source.ArtRef{Source: "subsonic:home", ID: "al-1"}).Path(), nil)
	req.Header.Set("If-None-Match", h.Get("ETag"))
	again := httptest.NewRecorder()
	mux.ServeHTTP(again, req)
	if again.Code != http.StatusNotModified || again.Body.Len() != 0 {
		t.Errorf("revalidation: %d, %d bytes", again.Code, again.Body.Len())
	}
	for path, want := range map[string]int{
		"/art/svg/x":     http.StatusBadGateway,
		"/art/big/x":     http.StatusBadGateway,
		"/art/missing/x": http.StatusNotFound,
		"/art/down/x":    http.StatusServiceUnavailable,
		"/art/nope/x":    http.StatusNotFound,
	} {
		if got := get(path); got.Code != want || got.Header().Get("Content-Type") == "image/svg+xml" {
			t.Errorf("%s: %d, want %d", path, got.Code, want)
		}
	}
}

func TestSearchFillsArtURL(t *testing.T) {
	lib := &fakeLibrary{res: source.Results{Tracks: []source.Track{
		{Ref: source.TrackRef{Source: "subsonic:home", ID: "s1"}, Title: "T", Art: &source.ArtRef{Source: "subsonic:home", ID: "al 1/2"}},
		{Ref: source.TrackRef{Source: "local", ID: "2"}, Title: "U"},
	}}}
	out, e := testSearcher(lib).Search(t.Context(), auth.Principal{}, "", &kookboxv1.Search{Query: "t"})
	if e != nil {
		t.Fatal(e)
	}
	if got := out.Tracks[0].GetArtUrl(); got != "/art/subsonic:home/al%201%2F2" {
		t.Errorf("art url: %q", got)
	}
	if out.Tracks[1].GetArtUrl() != "" {
		t.Errorf("track without art got %q", out.Tracks[1].GetArtUrl())
	}
}

func TestServeArtWaitsForASlot(t *testing.T) {
	set := newSourceSet(stubViews{}, &stubSource{id: "subsonic:home", art: pngBytes})
	for range maxArtInFlight {
		set.artSlot <- struct{}{}
	}
	ctx, cancel := context.WithTimeout(t.Context(), 50*time.Millisecond)
	defer cancel()
	rec := httptest.NewRecorder()
	req := httptest.NewRequestWithContext(ctx, http.MethodGet, "/art/subsonic:home/x", nil)
	req.SetPathValue("source", "subsonic:home")
	req.SetPathValue("id", "x")
	set.serveArt(discard()).ServeHTTP(rec, req)
	if rec.Body.Len() != 0 {
		t.Fatal("served artwork with every slot taken")
	}
	for range maxArtInFlight {
		<-set.artSlot
	}
	rec = httptest.NewRecorder()
	set.serveArt(discard()).ServeHTTP(rec, req.WithContext(t.Context()))
	if rec.Code != http.StatusOK {
		t.Fatalf("with a free slot: %d", rec.Code)
	}
}
