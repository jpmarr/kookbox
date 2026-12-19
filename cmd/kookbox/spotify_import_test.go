package main

import (
	"context"
	"fmt"
	"maps"
	"net/http"
	"slices"
	"strconv"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/spotify"
)

const (
	ownPlaylist    = "0wnP1ay1ist000000000aa"
	theirPlaylist  = "the1rP1ay1ist0000000bb"
	importedTracks = 150
)

func importTrackID(i int) string { return fmt.Sprintf("%022d", i) }

func importTrack(i int) map[string]any {
	return map[string]any{
		"id": importTrackID(i), "name": fmt.Sprintf("Song %d", i), "duration_ms": 200000, "track_number": 1, "disc_number": 1,
		"artists": []any{map[string]any{"name": "Band"}}, "album": map[string]any{"name": "Record"}, "type": "track",
	}
}

// playlistRoutes serve the linked account's own playlist (with an episode at 7, and repeats of track 0 at 8 and of
// track 5 at 120) and a playlist it only follows.
func playlistRoutes(mux *http.ServeMux) {
	mux.HandleFunc("GET /v1/me", func(w http.ResponseWriter, _ *http.Request) {
		writeAPI(w, http.StatusOK, map[string]any{"id": "me-sp"})
	})
	own := map[string]any{"id": ownPlaylist, "name": "Party", "collaborative": false,
		"owner": map[string]any{"id": "me-sp", "display_name": "Me"}, "items": map[string]any{"total": importedTracks}}
	theirs := map[string]any{"id": theirPlaylist, "name": "Hits", "collaborative": false,
		"owner": map[string]any{"id": "friend", "display_name": "Friend"}, "items": map[string]any{"total": 20}}
	mux.HandleFunc("GET /v1/me/playlists", func(w http.ResponseWriter, _ *http.Request) {
		writeAPI(w, http.StatusOK, map[string]any{"items": []any{own, theirs}, "total": 2, "next": nil})
	})
	mux.HandleFunc("GET /v1/playlists/{id}", func(w http.ResponseWriter, r *http.Request) {
		switch r.PathValue("id") {
		case ownPlaylist:
			writeAPI(w, http.StatusOK, own)
		case theirPlaylist:
			writeAPI(w, http.StatusOK, theirs)
		default:
			writeAPI(w, http.StatusNotFound, map[string]any{"error": map[string]any{"status": 404}})
		}
	})
	mux.HandleFunc("GET /v1/playlists/{id}/items", func(w http.ResponseWriter, r *http.Request) {
		if r.PathValue("id") != ownPlaylist {
			writeAPI(w, http.StatusForbidden, map[string]any{"error": map[string]any{"status": 403}})
			return
		}
		off, _ := strconv.Atoi(r.URL.Query().Get("offset"))
		var items []any
		for i := off; i < min(off+100, importedTracks); i++ {
			tr := importTrack(i)
			switch i {
			case 7:
				tr["type"] = "episode"
			case 8:
				tr = importTrack(0)
			case 120:
				tr = importTrack(5)
			}
			items = append(items, map[string]any{"is_local": false, "item": tr})
		}
		var next any
		if off+100 < importedTracks {
			next = "https://next"
		}
		writeAPI(w, http.StatusOK, map[string]any{"items": items, "total": importedTracks, "next": next})
	})
}

func (f *spotifyFixture) waitImport() map[string]any {
	f.t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		_, out, _ := f.call("owner", "GET", "/api/spotify/imports/current", nil)
		if out["state"] != "running" {
			return out
		}
		time.Sleep(5 * time.Millisecond)
	}
	f.t.Fatal("import still running")
	return nil
}

func TestSpotifyPlaylistsNeedThePlaylistGrant(t *testing.T) {
	f := newSpotifyFixture(t)
	f.link()
	if _, out, _ := f.call("owner", "GET", "/api/spotify", nil); out["playlistsGranted"] != false || out["linked"] != true {
		t.Fatalf("status %v", out)
	}
	if code, out, _ := f.call("owner", "GET", "/api/spotify/playlists", nil); code != http.StatusConflict {
		t.Fatalf("playlists: %d %v", code, out)
	}
	if code, out, _ := f.call("owner", "POST", "/api/spotify/imports", map[string]any{"playlist": ownPlaylist}); code != http.StatusConflict {
		t.Fatalf("import: %d %v", code, out)
	}
}

func TestSpotifyPlaylistImport(t *testing.T) {
	f := newSpotifyFixture(t)
	f.dev.scope = spotify.Scopes
	f.link()
	var libChanges, listChanges atomic.Int32
	f.svc.imports.libraryChanged = func() { libChanges.Add(1) }
	f.svc.imports.listingsChanged = func() { listChanges.Add(1) }
	ctx := t.Context()

	existing, err := admitPending(ctx, f.st, source.Track{Ref: source.TrackRef{Source: spotify.ID, ID: importTrackID(3)}, Title: "Song 3"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := f.st.DB.ExecContext(ctx, `UPDATE tracks SET admitted = 1, autoplay = 0 WHERE id = ?`, existing); err != nil {
		t.Fatal(err)
	}

	code, out, _ := f.call("owner", "GET", "/api/spotify/playlists", nil)
	pls, _ := out["playlists"].([]any)
	if code != http.StatusOK || len(pls) != 2 || pls[0].(map[string]any)["importable"] != true || pls[1].(map[string]any)["importable"] != false {
		t.Fatalf("playlists: %d %v", code, out)
	}

	for name, c := range map[string]struct {
		user string
		body map[string]any
		code int
	}{
		"member":   {"host", map[string]any{"playlist": ownPlaylist}, http.StatusForbidden},
		"bad link": {"owner", map[string]any{"playlist": "https://open.spotify.com/album/" + ownPlaylist}, http.StatusBadRequest},
		"bad tag":  {"owner", map[string]any{"playlist": ownPlaylist, "tags": []string{"Party Time"}}, http.StatusBadRequest},
		"followed": {"owner", map[string]any{"playlist": theirPlaylist}, http.StatusUnprocessableEntity},
		"missing":  {"owner", map[string]any{"playlist": "spotify:playlist:0000000000000000000000"}, http.StatusUnprocessableEntity},
	} {
		if code, out, _ := f.call(c.user, "POST", "/api/spotify/imports", c.body); code != c.code {
			t.Errorf("%s: %d %v", name, code, out)
		}
	}

	code, out, _ = f.call("owner", "POST", "/api/spotify/imports", map[string]any{
		"playlist": "https://open.spotify.com/playlist/" + ownPlaylist + "?si=abc", "tags": []string{"xmas", "party", "xmas"}})
	if code != http.StatusAccepted || out["playlist"] != "Party" {
		t.Fatalf("start: %d %v", code, out)
	}
	got := f.waitImport()
	want := map[string]any{"id": 1.0, "state": "done", "playlist": "Party", "tags": []any{"party", "xmas"}, "total": 150.0, "done": 150.0,
		"added": 146.0, "existing": 1.0, "skipped": 3.0, "untagged": 0.0}
	if !maps.EqualFunc(got, want, func(a, b any) bool { return fmt.Sprint(a) == fmt.Sprint(b) }) {
		t.Fatalf("import = %v, want %v", got, want)
	}
	if libChanges.Load() != 2 || listChanges.Load() != 2 {
		t.Fatalf("notified library %d, listings %d times", libChanges.Load(), listChanges.Load())
	}
	if code, _, _ := f.call("owner", "DELETE", "/api/spotify/imports/current?id=1", nil); code != http.StatusConflict {
		t.Fatalf("cancel a finished import: %d", code)
	}
	if code, _, _ := f.call("owner", "DELETE", "/api/spotify/imports/current", nil); code != http.StatusBadRequest {
		t.Fatalf("cancel without an id: %d", code)
	}

	var autoplay, admitted int
	if err := f.st.DB.QueryRowContext(ctx, `SELECT autoplay FROM tracks WHERE id = ?`, existing).Scan(&autoplay); err != nil || autoplay != 0 {
		t.Fatalf("existing track's filler: %d %v", autoplay, err)
	}
	var by string
	if err := f.st.DB.QueryRowContext(ctx, `SELECT admitted, autoplay, added_by FROM tracks WHERE source = 'spotify' AND source_ref = ?`,
		importTrackID(121)).Scan(&admitted, &autoplay, &by); err != nil || admitted != 1 || autoplay != 1 || by != "owner" {
		t.Fatalf("imported track: admitted %d autoplay %d by %q %v", admitted, autoplay, by, err)
	}
	tags, err := f.st.Tags(ctx)
	if err != nil || len(tags) != 2 || tags[0].Tracks != 147 || tags[1].Tracks != 147 {
		t.Fatalf("tags %+v %v", tags, err)
	}
}

func pageOf(offset, n int) []source.Track {
	out := make([]source.Track, n)
	for i := range out {
		out[i] = source.Track{Ref: source.TrackRef{Source: spotify.ID, ID: importTrackID(offset + i)}, Title: "T"}
	}
	return out
}

func TestPlaylistImportStopsOnQuotaAndKeepsWhatItAdded(t *testing.T) {
	st := newSpotifyFixture(t).st
	im := newPlaylistImporter(st, discard(), nil)
	im.start("P", 300, func(_ context.Context, offset int) ([]source.Track, int, bool, error) {
		if offset > 0 {
			return nil, 0, false, spotify.ErrQuota
		}
		return pageOf(0, 100), 0, true, nil
	}, nil, "owner")
	im.wait()
	got := im.status()
	if got.State != importFailed || got.Added != 100 || got.Error == "" {
		t.Fatalf("status %+v", got)
	}
	tracks, err := st.Tags(t.Context())
	if err != nil || len(tracks) != 0 {
		t.Fatalf("tags %v %v", tracks, err)
	}
}

func TestPlaylistImportRunsOneAtATimeAndCancels(t *testing.T) {
	st := newSpotifyFixture(t).st
	started := make(chan struct{})
	var once sync.Once
	im := newPlaylistImporter(st, discard(), nil)
	pages := func(ctx context.Context, offset int) ([]source.Track, int, bool, error) {
		if offset == 0 {
			return pageOf(0, 100), 0, true, nil
		}
		once.Do(func() { close(started) })
		<-ctx.Done()
		return nil, 0, false, ctx.Err()
	}
	if _, ok := im.start("P", 300, pages, []string{"party"}, "owner"); !ok {
		t.Fatal("first import refused")
	}
	<-started
	if job, ok := im.start("Q", 0, pages, nil, "owner"); ok || job.Playlist != "P" {
		t.Fatalf("second import: %+v %v", job, ok)
	}
	im.stop()
	if got := im.status(); got.State != importCancelled || got.Added != 100 || !slices.Equal(got.Tags, []string{"party"}) {
		t.Fatalf("status %+v", got)
	}
	if _, ok := im.start("R", 0, pages, nil, "owner"); !ok {
		t.Fatal("import after cancel refused")
	}
	im.stop()
}

func TestPlaylistImportStopsWhenSpotifyIsUnlinked(t *testing.T) {
	f := newSpotifyFixture(t)
	started := make(chan struct{})
	var once sync.Once
	f.svc.imports.start("P", 0, func(ctx context.Context, _ int) ([]source.Track, int, bool, error) {
		once.Do(func() { close(started) })
		<-ctx.Done()
		return nil, 0, false, ctx.Err()
	}, nil, "owner")
	<-started
	if code, out, _ := f.call("owner", "DELETE", "/api/spotify", nil); code != http.StatusNoContent {
		t.Fatalf("unlink: %d %v", code, out)
	}
	if got := f.svc.imports.status(); got.State != importCancelled {
		t.Fatalf("status %+v", got)
	}
}

func TestPlaylistImportReportsStorageFailures(t *testing.T) {
	st := newSpotifyFixture(t).st
	im := newPlaylistImporter(st, discard(), nil)
	if err := st.Close(); err != nil {
		t.Fatal(err)
	}
	im.start("P", 0, func(context.Context, int) ([]source.Track, int, bool, error) {
		return pageOf(0, 3), 0, false, nil
	}, nil, "owner")
	im.wait()
	if got := im.status(); got.State != importFailed || got.Error != "Saving the imported tracks failed; the tracks so far were kept" {
		t.Fatalf("status %+v", got)
	}
}

func TestSpotifyAlbumImportAddsTheRest(t *testing.T) {
	f := newSpotifyFixture(t)
	f.link()
	ctx := t.Context()
	existing, err := admitPending(ctx, f.st, source.Track{Ref: source.TrackRef{Source: spotify.ID, ID: testTrackID}, Title: "Never",
		Artist: "Rick", Album: "Whenever", ISRC: "GBARL8700052"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := f.st.DB.ExecContext(ctx, `UPDATE tracks SET admitted = 1 WHERE id = ?`, existing); err != nil {
		t.Fatal(err)
	}
	var album int64
	if err := f.st.DB.QueryRowContext(ctx, `SELECT album_id FROM tracks WHERE id = ?`, existing).Scan(&album); err != nil {
		t.Fatal(err)
	}
	id := strconv.FormatInt(album, 10)

	for name, c := range map[string]struct {
		user, album string
		code        int
	}{
		"member":  {"host", id, http.StatusForbidden},
		"bad id":  {"owner", "x", http.StatusBadRequest},
		"unknown": {"owner", "999", http.StatusNotFound},
	} {
		if code, out, _ := f.call(c.user, "POST", "/api/spotify/imports", map[string]any{"album": c.album}); code != c.code {
			t.Errorf("%s: %d %v", name, code, out)
		}
	}

	code, out, _ := f.call("owner", "POST", "/api/spotify/imports", map[string]any{"album": id})
	if code != http.StatusAccepted || out["playlist"] != "Whenever" || out["total"] != 3.0 {
		t.Fatalf("start: %d %v", code, out)
	}
	got := f.waitImport()
	if got["state"] != "done" || got["added"] != 1.0 || got["existing"] != 1.0 || got["skipped"] != 1.0 {
		t.Fatalf("import = %v", got)
	}
	var n int
	if err := f.st.DB.QueryRowContext(ctx, `SELECT count(*) FROM tracks WHERE album_id = ? AND admitted = 1`, album).Scan(&n); err != nil || n != 2 {
		t.Fatalf("album tracks %d %v", n, err)
	}
	var isrc string
	if err := f.st.DB.QueryRowContext(ctx, `SELECT isrc FROM tracks WHERE id = ?`, existing).Scan(&isrc); err != nil || isrc != "GBARL8700052" {
		t.Fatalf("existing track's isrc %q %v", isrc, err)
	}
}
