package main

import (
	"context"
	"database/sql"
	"net/url"
	"os"
	"path/filepath"
	"slices"
	"testing"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/local"
	"github.com/jpmarr/kookbox/internal/source/subsonic"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func TestNavidromeMergedSearchAndAdmission(t *testing.T) {
	raw, key := os.Getenv("KOOKBOX_NAVIDROME_URL"), os.Getenv("KOOKBOX_NAVIDROME_API_KEY")
	if raw == "" || key == "" {
		if os.Getenv("KOOKBOX_REQUIRE_NAVIDROME") == "1" {
			t.Fatal("KOOKBOX_NAVIDROME_URL and KOOKBOX_NAVIDROME_API_KEY are required")
		}
		t.Skip("no Navidrome; run scripts/navidrome-it.sh")
	}
	u, err := url.Parse(raw)
	if err != nil {
		t.Fatal(err)
	}
	ctx := t.Context()
	st, err := store.Open(ctx, filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer st.Close()
	if _, err := st.DB.ExecContext(ctx, `INSERT INTO users (id, name, created_at) VALUES ('amy', 'Amy', 1)`); err != nil {
		t.Fatal(err)
	}
	main, err := st.EnsureRoom(ctx, "main", "Main")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := st.UpsertTrack(ctx, db.UpsertTrackParams{Source: "local", SourceRef: "/m/sine1.mp3", Title: "Sine 1 (local)",
		DurationMs: 4000, Isrc: sql.NullString{String: "GBKBX2600001", Valid: true}, Now: 1}); err != nil {
		t.Fatal(err)
	}
	nav := subsonic.New(subsonic.Config{Name: "it", BaseURL: u, APIKey: subsonic.Secret(key)})
	lib := local.New(st, "")
	cat := newCatalog(st, discard(), lib, []source.MusicSource{nav}, nil)
	s := &sourceSearcher{lib: lib, cat: cat, cache: newSearchCache(),
		roomID: func(context.Context, string) (int64, error) { return 1, nil }}

	search := func() *kookboxv1.SearchResult {
		t.Helper()
		start := time.Now()
		out, e := s.Search(ctx, auth.Principal{}, "main", &kookboxv1.Search{Query: "Sine", Merged: true})
		if took := time.Since(start); e != nil || took > searchBudget {
			t.Fatalf("search: %v after %v", e, took)
		}
		return out
	}
	out := search()
	if got := groupSummary(out); len(got) != 2 || got[0] != "library:OK 1" || got[1][:len("subsonic:it:OK")] != "subsonic:it:OK" {
		t.Fatalf("groups %v", got)
	}
	var sine1 *kookboxv1.Track
	for _, tr := range out.Groups[1].Tracks {
		if tr.GetTitle() == "Sine 1" {
			sine1 = tr
		}
	}
	if sine1 == nil || !slices.Equal(sine1.GetAlsoOn(), []string{"Local files"}) {
		t.Fatalf("Sine 1 = %v", sine1)
	}
	if !slices.Equal(out.Groups[0].Tracks[0].GetAlsoOn(), []string{"it"}) {
		t.Fatalf("local also on %v", out.Groups[0].Tracks[0].GetAlsoOn())
	}

	id, err := cat.Admit(ctx, 1, "subsonic:it", sine1.GetRef().GetId())
	if err != nil {
		t.Fatal(err)
	}
	s.cache = newSearchCache()
	if got := groupSummary(search()); got[0] != "library:OK 1" {
		t.Fatalf("a pending track is visible: %v", got)
	}
	sq := room.NewSQLStore(st).WithSources(cat.Configured())
	if err := sq.Commit(ctx, main.ID, room.Change{Admitted: []room.Admission{{TrackID: id, By: "amy", Autoplay: true}}}, time.Now()); err != nil {
		t.Fatal(err)
	}
	s.cache = newSearchCache()
	out = search()
	if got := groupSummary(out); got[0] != "library:OK 1 "+sine1.GetRef().GetId() && got[0] != "library:OK "+sine1.GetRef().GetId()+" 1" {
		t.Fatalf("after admission %v", got)
	}
	for _, tr := range out.Groups[1].Tracks {
		if tr.GetRef().GetId() == sine1.GetRef().GetId() {
			t.Fatal("the admitted track is still in the Navidrome group")
		}
	}
	tr, err := sq.Track(ctx, id)
	if err != nil || tr.Pending || tr.Ref() != sine1.GetRef().GetId() {
		t.Fatalf("admitted track %+v %v", tr, err)
	}
}
