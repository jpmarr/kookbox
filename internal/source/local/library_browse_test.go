package local

import (
	"database/sql"
	"slices"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type libraryFixture struct {
	t  *testing.T
	st *store.Store
}

func (f libraryFixture) artist(name string) sql.NullInt64 {
	f.t.Helper()
	id, err := f.st.UpsertArtist(f.t.Context(), db.UpsertArtistParams{Name: name, NameKey: store.NameKey(name)})
	if err != nil {
		f.t.Fatal(err)
	}
	return sql.NullInt64{Int64: id, Valid: true}
}

func (f libraryFixture) album(artist sql.NullInt64, title string) sql.NullInt64 {
	f.t.Helper()
	id, err := f.st.UpsertAlbum(f.t.Context(), db.UpsertAlbumParams{ArtistID: artist, Title: title, TitleKey: store.NameKey(title)})
	if err != nil {
		f.t.Fatal(err)
	}
	return sql.NullInt64{Int64: id, Valid: true}
}

func (f libraryFixture) track(src, ref, title string, artist, album sql.NullInt64, no, at int64) int64 {
	f.t.Helper()
	id, err := f.st.UpsertTrack(f.t.Context(), db.UpsertTrackParams{Source: src, SourceRef: ref, Title: title, ArtistID: artist, AlbumID: album,
		TrackNo: sql.NullInt64{Int64: no, Valid: no > 0}, DurationMs: 1000, Now: at})
	if err != nil {
		f.t.Fatal(err)
	}
	return id
}

func nodeTitles(l LibraryListing) []string {
	var out []string
	for _, n := range l.Nodes {
		out = append(out, n.Title)
	}
	return out
}

func trackTitles(l LibraryListing) []string {
	var out []string
	for _, tr := range l.Tracks {
		out = append(out, tr.Title)
	}
	return out
}

func TestBrowseLibrary(t *testing.T) {
	s, st, _ := setup(t)
	ctx := t.Context()
	f := libraryFixture{t, st}
	abba, bjork, zed, gone := f.artist("Abba"), f.artist("Björk"), f.artist("Zed"), f.artist("Gone")
	gold := f.album(abba, "Gold")
	mixed := f.album(abba, "Arrival")
	debut := f.album(bjork, "Debut")
	various := f.album(sql.NullInt64{}, "Hits")
	f.track("local", "/m/sos", "SOS", abba, gold, 2, 100)
	f.track("local", "/m/dq", "Dancing Queen", abba, gold, 1, 200)
	f.track("local", "/m/arr", "Arrival", abba, mixed, 1, 100)
	f.track("spotify", "sp-ma", "Money Money", abba, mixed, 2, 900)
	f.track("local", "/m/loose", "Waterloo demo", abba, sql.NullInt64{}, 0, 100)
	f.track("subsonic:home", "h1", "Human Behaviour", bjork, debut, 1, 300)
	f.track("local", "/m/zz", "Zzz", zed, sql.NullInt64{}, 0, 100)
	f.track("local", "/m/hit", "A Hit", zed, various, 1, 100)
	removed := f.track("local", "/m/gone", "Gone", gone, sql.NullInt64{}, 0, 100)
	if err := st.RemoveTrack(ctx, db.RemoveTrackParams{Now: 500, ID: removed}); err != nil {
		t.Fatal(err)
	}
	if _, err := st.UpsertPendingTrack(ctx, db.UpsertPendingTrackParams{Source: "spotify", SourceRef: "pending", Title: "Pending", Now: 400}); err != nil {
		t.Fatal(err)
	}
	all := []string{"local", "spotify", "subsonic:home"}
	page := source.Page{Limit: 10}

	root, err := s.BrowseLibrary(ctx, LibraryBrowse{Sources: all}, page)
	if err != nil || !slices.Equal(nodeTitles(root), []string{"Abba", "Björk", "Zed", unknownTitle}) || root.More {
		t.Fatalf("root = %v more=%v %v", nodeTitles(root), root.More, err)
	}
	if got := root.Nodes[0].NewestAdded.UnixMilli(); got != 900 {
		t.Errorf("abba newest = %d", got)
	}
	if root.Nodes[3].ID != 0 {
		t.Errorf("unknown artist id = %d", root.Nodes[3].ID)
	}

	localOnly, _ := s.BrowseLibrary(ctx, LibraryBrowse{Sources: []string{"local"}}, page)
	if !slices.Equal(nodeTitles(localOnly), []string{"Abba", "Zed", unknownTitle}) {
		t.Errorf("local only = %v", nodeTitles(localOnly))
	}

	p2, _ := s.BrowseLibrary(ctx, LibraryBrowse{Sources: all}, source.Page{Offset: 1, Limit: 2})
	if !slices.Equal(nodeTitles(p2), []string{"Björk", "Zed"}) || !p2.More || p2.Offset != 1 {
		t.Errorf("page 2 = %v more=%v offset=%d", nodeTitles(p2), p2.More, p2.Offset)
	}

	for _, c := range []struct {
		seek    string
		offset  int
		matched bool
	}{{"bj", 1, true}, {"BJÖ", 1, true}, {"c", 2, false}, {"zz", 3, false}, {"z", 2, true}} {
		got, err := s.BrowseLibrary(ctx, LibraryBrowse{Sources: all, Seek: c.seek}, source.Page{Offset: 99, Limit: 1})
		if err != nil || got.Offset != c.offset || got.Matched != c.matched {
			t.Errorf("seek %q = offset %d matched %v, want %d %v (%v)", c.seek, got.Offset, got.Matched, c.offset, c.matched, err)
		}
	}

	albums, _ := s.BrowseLibrary(ctx, LibraryBrowse{Level: LibraryArtist, ID: abba.Int64, Sources: all}, page)
	if !slices.Equal(nodeTitles(albums), []string{looseTitle, "Arrival", "Gold"}) {
		t.Fatalf("abba = %v", nodeTitles(albums))
	}
	if albums.Nodes[1].AlbumSource != "" || albums.Nodes[2].AlbumSource != "local" {
		t.Errorf("album sources = %q %q", albums.Nodes[1].AlbumSource, albums.Nodes[2].AlbumSource)
	}
	rest, _ := s.BrowseLibrary(ctx, LibraryBrowse{Level: LibraryArtist, ID: abba.Int64, Sources: all}, source.Page{Offset: 1, Limit: 1})
	if !slices.Equal(nodeTitles(rest), []string{"Arrival"}) || !rest.More {
		t.Errorf("abba offset 1 = %v more=%v", nodeTitles(rest), rest.More)
	}

	unknown, _ := s.BrowseLibrary(ctx, LibraryBrowse{Level: LibraryArtist, Sources: all}, page)
	if !slices.Equal(nodeTitles(unknown), []string{"Hits"}) {
		t.Errorf("unknown artist = %v", nodeTitles(unknown))
	}

	tracks, _ := s.BrowseLibrary(ctx, LibraryBrowse{Level: LibraryAlbum, ID: gold.Int64, Sources: all}, page)
	if !slices.Equal(trackTitles(tracks), []string{"Dancing Queen", "SOS"}) {
		t.Fatalf("gold = %v", trackTitles(tracks))
	}
	if tr := tracks.Tracks[0]; tr.Ref.Source != "local" || tr.Ref.ID == "/m/dq" || tr.AddedAt.UnixMilli() != 200 || tr.Album != "Gold" {
		t.Errorf("track = %+v", tr)
	}
	loose, _ := s.BrowseLibrary(ctx, LibraryBrowse{Level: LibraryLoose, ID: abba.Int64, Sources: all}, page)
	if !slices.Equal(trackTitles(loose), []string{"Waterloo demo"}) {
		t.Errorf("loose = %v", trackTitles(loose))
	}
	remote, _ := s.BrowseLibrary(ctx, LibraryBrowse{Level: LibraryAlbum, ID: mixed.Int64, Sources: all}, page)
	if len(remote.Tracks) != 2 || remote.Tracks[1].Ref != (source.TrackRef{Source: "spotify", ID: "sp-ma"}) {
		t.Errorf("mixed album = %+v", remote.Tracks)
	}

	recent := LibraryBrowse{Sources: all, AddedSince: time.UnixMilli(250)}
	r, _ := s.BrowseLibrary(ctx, recent, page)
	if !slices.Equal(nodeTitles(r), []string{"Abba", "Björk"}) {
		t.Errorf("recent root = %v", nodeTitles(r))
	}
	recent.Level, recent.ID = LibraryArtist, abba.Int64
	r, _ = s.BrowseLibrary(ctx, recent, page)
	if !slices.Equal(nodeTitles(r), []string{"Arrival"}) || r.Nodes[0].AlbumSource != "spotify" {
		t.Errorf("recent abba = %v %+v", nodeTitles(r), r.Nodes)
	}
}

func TestBrowseLibraryPaging(t *testing.T) {
	s, st, _ := setup(t)
	f := libraryFixture{t, st}
	a := f.artist("A")
	f.track("local", "/loose", "Loose", a, sql.NullInt64{}, 0, 1)
	for _, title := range []string{"One", "Two", "Three"} {
		f.track("local", "/"+title, title, a, f.album(a, title), 1, 1)
	}
	var got []string
	for off := 0; ; off += 2 {
		l, err := s.BrowseLibrary(t.Context(), LibraryBrowse{Level: LibraryArtist, ID: a.Int64}, source.Page{Offset: off, Limit: 2})
		if err != nil {
			t.Fatal(err)
		}
		got = append(got, nodeTitles(l)...)
		if !l.More {
			break
		}
	}
	if !slices.Equal(got, []string{looseTitle, "One", "Three", "Two"}) {
		t.Errorf("paged = %v", got)
	}
}
