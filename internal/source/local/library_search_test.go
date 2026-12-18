package local

import (
	"database/sql"
	"slices"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func TestSearchLibraryAcrossSources(t *testing.T) {
	s, st, _ := setup(t)
	ctx := t.Context()
	add := func(src, ref, title string, at int64, isrc string) {
		t.Helper()
		if _, err := st.UpsertTrack(ctx, db.UpsertTrackParams{Source: src, SourceRef: ref, Title: title, DurationMs: 1000, Now: at,
			Isrc: sql.NullString{String: isrc, Valid: isrc != ""}}); err != nil {
			t.Fatal(err)
		}
	}
	add("subsonic:home", "n1", "Blue Navidrome", 100, "GBABC1200001")
	add("spotify", "sp1", "Blue Spotify", 200, "")
	add("subsonic:old", "o1", "Blue Old", 300, "")
	if _, err := st.UpsertPendingTrack(ctx, db.UpsertPendingTrackParams{Source: "subsonic:home", SourceRef: "n2", Title: "Blue Pending", Now: 400}); err != nil {
		t.Fatal(err)
	}
	refs := func(res source.Results) []string {
		var out []string
		for _, tr := range res.Tracks {
			out = append(out, tr.Ref.Source+"/"+tr.Ref.ID)
		}
		slices.Sort(out)
		return out
	}

	res, err := s.SearchLibrary(ctx, LibraryQuery{Text: "blue", Sources: []string{"local", "subsonic:home"}}, source.Page{Limit: 10})
	if err != nil || !slices.Equal(refs(res), []string{"subsonic:home/n1"}) {
		t.Fatalf("configured, admitted only: %v %v", refs(res), err)
	}
	if res.Tracks[0].ISRC != "GBABC1200001" {
		t.Errorf("isrc %q", res.Tracks[0].ISRC)
	}
	if res.Tracks[0].Art != nil {
		t.Errorf("art %+v before any was stored", res.Tracks[0].Art)
	}
	n1, err := st.GetTrackIDBySourceRef(ctx, db.GetTrackIDBySourceRefParams{Source: "subsonic:home", SourceRef: "n1"})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := st.SetTrackArt(ctx, db.SetTrackArtParams{ArtRef: sql.NullString{String: "al-1", Valid: true}, ID: n1}); err != nil {
		t.Fatal(err)
	}
	res, err = s.SearchLibrary(ctx, LibraryQuery{Text: "blue", Sources: []string{"subsonic:home"}}, source.Page{Limit: 10})
	if err != nil || len(res.Tracks) != 1 || res.Tracks[0].Art.Path() != "/art/subsonic:home/al-1" {
		t.Fatalf("stored remote art: %+v %v", res.Tracks, err)
	}

	res, err = s.SearchLibrary(ctx, LibraryQuery{Sources: []string{"subsonic:home", "spotify", "subsonic:old"}, AddedSince: time.UnixMilli(150)}, source.Page{Limit: 10})
	if err != nil || len(res.Tracks) != 2 || res.Tracks[0].Ref.ID != "o1" || res.Tracks[1].Ref.ID != "sp1" {
		t.Fatalf("recently added, newest first: %+v %v", res.Tracks, err)
	}

	res, err = s.SearchLibrary(ctx, LibraryQuery{}, source.Page{Limit: 10})
	if err != nil || len(res.Tracks) != 0 {
		t.Fatalf("empty query without a filter: %+v %v", res, err)
	}
}
