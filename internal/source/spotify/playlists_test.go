package spotify

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"strconv"
	"testing"
)

func TestParsePlaylistRef(t *testing.T) {
	const id = "37i9dQZF1DXcBWIGoYBM5M"
	for _, in := range []string{
		id,
		" spotify:playlist:" + id + " ",
		"https://open.spotify.com/playlist/" + id,
		"https://open.spotify.com/playlist/" + id + "?si=abc123",
		"https://open.spotify.com/intl-de/playlist/" + id,
		"https://open.spotify.com/embed/playlist/" + id,
	} {
		if got, ok := ParsePlaylistRef(in); !ok || got != id {
			t.Errorf("%q = %q, %v", in, got, ok)
		}
	}
	for _, in := range []string{"", "spotify:track:" + id, "https://open.spotify.com/album/" + id, "https://evil.example/playlist/" + id, id + "x"} {
		if _, ok := ParsePlaylistRef(in); ok {
			t.Errorf("%q accepted", in)
		}
	}
}

func playlistJSON(id, owner string, collaborative bool, total int) map[string]any {
	return map[string]any{
		"id": id, "name": "List " + id, "collaborative": collaborative,
		"owner": map[string]any{"id": owner, "display_name": owner + " name"}, "items": map[string]any{"total": total},
	}
}

func handleMe(fx *fixture) {
	fx.f.handle("GET /me", func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusOK, map[string]any{"id": "host"})
	})
}

func TestPlaylists(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	handleMe(fx)
	fx.f.handle("GET /me/playlists", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Query().Get("limit") != "50" || r.URL.Query().Get("offset") != "50" {
			t.Errorf("query = %v", r.URL.Query())
		}
		mine, collab, followed := playlistJSON("a", "host", false, 3), playlistJSON("b", "friend", true, 4), playlistJSON("c", "spotify", false, 50)
		delete(followed, "items")
		followed["tracks"] = map[string]any{"total": 50}
		writeJSON(w, http.StatusOK, map[string]any{"items": []any{mine, collab, followed}, "total": 103, "next": "https://next"})
	})
	page, err := fx.a.Playlists(context.Background(), 50)
	if err != nil || page.Total != 103 || !page.More || page.Next != 53 || len(page.Playlists) != 3 {
		t.Fatalf("page = %+v, %v", page, err)
	}
	want := []Playlist{
		{ID: "a", Name: "List a", Owner: "host name", Tracks: 3, Own: true},
		{ID: "b", Name: "List b", Owner: "friend name", Collaborative: true, Tracks: 4, Own: true},
		{ID: "c", Name: "List c", Owner: "spotify name", Tracks: 50},
	}
	for i, p := range page.Playlists {
		if p != want[i] {
			t.Errorf("playlist %d = %+v, want %+v", i, p, want[i])
		}
	}
}

func TestPlaylistOwnership(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	handleMe(fx)
	const mine, theirs, gone, locked = "000000000000000000000a", "000000000000000000000b", "000000000000000000000c", "000000000000000000000d"
	const joined, notJoined = "000000000000000000000e", "000000000000000000000f"
	for _, id := range []string{joined, notJoined} {
		fx.f.handle("GET /playlists/"+id, func(w http.ResponseWriter, _ *http.Request) {
			writeJSON(w, http.StatusOK, playlistJSON(id, "friend", true, 4))
		})
	}
	fx.f.handle("GET /playlists/"+joined+"/items", func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusOK, map[string]any{"items": []any{}, "next": nil})
	})
	fx.f.handle("GET /playlists/"+notJoined+"/items", func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusForbidden, map[string]any{"error": map[string]any{"status": 403}})
	})
	fx.f.handle("GET /playlists/"+mine, func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusOK, playlistJSON(mine, "host", false, 7))
	})
	fx.f.handle("GET /playlists/"+theirs, func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusOK, playlistJSON(theirs, "friend", false, 7))
	})
	fx.f.handle("GET /playlists/"+locked, func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusForbidden, map[string]any{"error": map[string]any{"status": 403, "message": "Forbidden"}})
	})
	ctx := context.Background()
	if p, err := fx.a.Playlist(ctx, mine); err != nil || !p.Own || p.Tracks != 7 {
		t.Fatalf("mine = %+v, %v", p, err)
	}
	if p, err := fx.a.Playlist(ctx, joined); err != nil || !p.Own {
		t.Fatalf("joined = %+v, %v", p, err)
	}
	if _, err := fx.a.Playlist(ctx, notJoined); !errors.Is(err, ErrNotOwnPlaylist) {
		t.Fatalf("not joined err = %v", err)
	}
	if _, err := fx.a.Playlist(ctx, theirs); !errors.Is(err, ErrNotOwnPlaylist) {
		t.Fatalf("theirs err = %v", err)
	}
	if _, err := fx.a.Playlist(ctx, locked); !errors.Is(err, ErrNotOwnPlaylist) {
		t.Fatalf("locked err = %v", err)
	}
	if _, err := fx.a.Playlist(ctx, gone); !errors.Is(err, ErrPlaylistUnavailable) {
		t.Fatalf("gone err = %v", err)
	}
	if _, err := fx.a.Playlist(ctx, "../me"); !errors.Is(err, ErrPlaylistUnavailable) {
		t.Fatalf("bad id err = %v", err)
	}
}

func TestPlaylistItems(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	const id, total = "000000000000000000000a", 130
	fx.f.handle("GET /playlists/"+id+"/items", func(w http.ResponseWriter, r *http.Request) {
		if noMarket(w, r) {
			return
		}
		off, _ := strconv.Atoi(r.URL.Query().Get("offset"))
		var items []any
		for i := off; i < min(off+100, total); i++ {
			tr := fakeTrack(i)
			entry := map[string]any{"is_local": false, "item": tr}
			switch i {
			case 1:
				tr["type"] = "episode"
			case 2:
				entry["is_local"] = true
				tr["id"] = nil
			case 3:
				entry["item"] = nil
			case 4:
				delete(entry, "item")
				entry["track"] = tr
			case 5:
				tr["is_playable"] = false
			}
			items = append(items, entry)
		}
		body := map[string]any{"items": items, "total": total, "next": nil}
		if off+100 < total {
			body["next"] = fmt.Sprintf("https://next/%d", off+100)
		}
		writeJSON(w, http.StatusOK, body)
	})
	tracks, skipped, more, err := fx.a.PlaylistItems(context.Background(), id, 0)
	if err != nil || len(tracks) != 96 || skipped != 4 || !more {
		t.Fatalf("page 1: %d tracks, %d skipped, more %v, %v", len(tracks), skipped, more, err)
	}
	if tracks[1].Ref.ID != fmt.Sprintf("%022d", 4) || tracks[1].Artist != "A, B" || tracks[1].Art == nil {
		t.Fatalf("track fallback = %+v", tracks[1])
	}
	tracks, skipped, more, err = fx.a.PlaylistItems(context.Background(), id, 100)
	if err != nil || len(tracks) != 30 || skipped != 0 || more {
		t.Fatalf("page 2: %d tracks, %d skipped, more %v, %v", len(tracks), skipped, more, err)
	}
}

func TestPlaylistItemsQuota(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	fx.f.handle("GET /playlists/000000000000000000000a/items", func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusTooManyRequests, map[string]any{"error": map[string]any{"status": 429, "reason": "QUOTA_EXCEEDED"}})
	})
	if _, _, _, err := fx.a.PlaylistItems(context.Background(), "000000000000000000000a", 0); !errors.Is(err, ErrQuota) {
		t.Fatalf("err = %v", err)
	}
}
