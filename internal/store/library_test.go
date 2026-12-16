package store

import (
	"database/sql"
	"errors"
	"io/fs"
	"path/filepath"
	"testing"
	"testing/fstest"

	"github.com/jpmarr/kookbox/internal/store/db"
)

func TestNameKey(t *testing.T) {
	for _, group := range [][]string{
		{"Beyoncé", "BEYONCÉ", "beyoncé", "  Beyoncé  "},
		{"Straße", "STRASSE", "strasse"},
		{"The  Beatles", "the beatles", "THE\tBEATLES"},
	} {
		want := NameKey(group[0])
		for _, s := range group[1:] {
			if got := NameKey(s); got != want {
				t.Errorf("NameKey(%q) = %q, want %q", s, got, want)
			}
		}
	}
	if NameKey("Beyonce") == NameKey("Beyoncé") {
		t.Error("accents must stay distinct")
	}
	if NameKey(" \t ") != "" {
		t.Error("blank name has a key")
	}
}

func TestPutArtistUnicodeIdentity(t *testing.T) {
	s := openTemp(t)
	ctx := t.Context()
	a, err := PutArtist(ctx, s.Queries, "Beyoncé")
	if err != nil {
		t.Fatal(err)
	}
	for _, name := range []string{"BEYONCÉ", "beyoncé"} {
		b, err := PutArtist(ctx, s.Queries, name)
		if err != nil {
			t.Fatal(err)
		}
		if b != a {
			t.Errorf("%q created artist %d, want %d", name, b, a)
		}
	}
	if _, err := PutArtist(ctx, s.Queries, "  "); !errors.Is(err, ErrEmptyName) {
		t.Errorf("blank artist: %v", err)
	}

	al, err := PutAlbum(ctx, s.Queries, valid(a), "Lemonade", sql.NullInt64{})
	if err != nil {
		t.Fatal(err)
	}
	if again, _ := PutAlbum(ctx, s.Queries, valid(a), "LEMONADE", sql.NullInt64{}); again != al {
		t.Errorf("album case variant created %d, want %d", again, al)
	}
	other, err := PutAlbum(ctx, s.Queries, valid(a), "Renaissance", sql.NullInt64{})
	if err != nil {
		t.Fatal(err)
	}
	if err := RenameAlbum(ctx, s.Queries, other, "lemonade"); !errors.Is(err, ErrConflict) {
		t.Errorf("colliding album rename: %v", err)
	}
	b, err := PutArtist(ctx, s.Queries, "Solange")
	if err != nil {
		t.Fatal(err)
	}
	if err := RenameArtist(ctx, s.Queries, b, "BEYONCÉ"); !errors.Is(err, ErrConflict) {
		t.Errorf("colliding artist rename: %v", err)
	}
	if err := RenameArtist(ctx, s.Queries, b, "SOLANGE"); err != nil {
		t.Errorf("case-only rename: %v", err)
	}
}

func TestMigrationMergesUnicodeDuplicates(t *testing.T) {
	ctx := t.Context()
	path := filepath.Join(t.TempDir(), "kookbox.db")
	init, err := fs.ReadFile(embedded, "migrations/0001_init.sql")
	if err != nil {
		t.Fatal(err)
	}
	old, err := open(ctx, path, fstest.MapFS{"0001_init.sql": {Data: init}})
	if err != nil {
		t.Fatal(err)
	}
	exec := func(q string, args ...any) int64 {
		t.Helper()
		res, err := old.DB.ExecContext(ctx, q, args...)
		if err != nil {
			t.Fatal(err)
		}
		id, _ := res.LastInsertId()
		return id
	}
	a1 := exec("INSERT INTO artists (name) VALUES ('Beyoncé')")
	a2 := exec("INSERT INTO artists (name) VALUES ('BEYONCÉ')")
	a3 := exec("INSERT INTO artists (name) VALUES ('beyoncé')")
	al1 := exec("INSERT INTO albums (artist_id, title) VALUES (?, 'Lemonade')", a1)
	al2 := exec("INSERT INTO albums (artist_id, title) VALUES (?, 'LEMONADE')", a2)
	al3 := exec("INSERT INTO albums (artist_id, title) VALUES (?, 'Lemonade ')", a3)
	t1 := exec("INSERT INTO tracks (source, source_ref, title, artist_id, album_id, added_at, updated_at) VALUES ('local', '1', 'Hold Up', ?, ?, 1, 1)", a1, al1)
	t2 := exec("INSERT INTO tracks (source, source_ref, title, artist_id, album_id, added_at, updated_at) VALUES ('local', '2', 'Sorry', ?, ?, 1, 1)", a2, al2)
	t3 := exec("INSERT INTO tracks (source, source_ref, title, artist_id, album_id, added_at, updated_at) VALUES ('local', '3', 'Formation', ?, ?, 1, 1)", a3, al3)
	if err := old.Close(); err != nil {
		t.Fatal(err)
	}

	s, err := Open(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	var artists, albums int
	if err := s.DB.QueryRowContext(ctx, "SELECT (SELECT count(*) FROM artists), (SELECT count(*) FROM albums)").Scan(&artists, &albums); err != nil {
		t.Fatal(err)
	}
	if artists != 1 || albums != 1 {
		t.Fatalf("after migration: %d artists, %d albums, want 1 and 1", artists, albums)
	}
	for _, id := range []int64{t1, t2, t3} {
		tr, err := s.GetTrack(ctx, id)
		if err != nil {
			t.Fatal(err)
		}
		if tr.ArtistID.Int64 != a1 || tr.AlbumID.Int64 != al1 {
			t.Errorf("track %d points at artist %d album %d, want %d/%d", id, tr.ArtistID.Int64, tr.AlbumID.Int64, a1, al1)
		}
	}
	hits, err := s.SearchTracks(ctx, SearchOpts{Query: "beyonce lemonade", Limit: 10})
	if err != nil {
		t.Fatal(err)
	}
	if len(hits) != 3 {
		t.Errorf("search after merge found %d tracks, want 3", len(hits))
	}
	if id, err := PutArtist(ctx, s.Queries, "BEYONCÉ"); err != nil || id != a1 {
		t.Errorf("PutArtist after migration = %d, %v; want %d", id, err, a1)
	}
}

func TestSearchOptions(t *testing.T) {
	s := openTemp(t)
	ctx := t.Context()
	var ids []int64
	for _, ref := range []string{"a", "b", "c"} {
		ids = append(ids, seedTrack(t, s, ref, "Song "+ref, "Echo", "Album"))
	}
	other, err := s.UpsertTrack(ctx, db.UpsertTrackParams{Source: "subsonic:home", SourceRef: "x", Title: "Echo Song", Now: 1})
	if err != nil {
		t.Fatal(err)
	}

	hits, err := s.SearchTracks(ctx, SearchOpts{Query: "song", Source: "local", Limit: 10})
	if err != nil {
		t.Fatal(err)
	}
	if len(hits) != 3 {
		t.Fatalf("source filter: %d hits", len(hits))
	}
	if !hits[0].ArtistName.Valid || hits[0].ArtistName.String != "Echo" || hits[0].AlbumTitle.String != "Album" || hits[0].Source != "local" {
		t.Errorf("hit names: %+v", hits[0])
	}
	all, err := s.SearchTracks(ctx, SearchOpts{Query: "song", Limit: 10})
	if err != nil {
		t.Fatal(err)
	}
	if len(all) != 4 {
		t.Errorf("unfiltered: %d hits", len(all))
	}
	var paged []int64
	for off := 0; off < 4; off += 2 {
		page, err := s.SearchTracks(ctx, SearchOpts{Query: "song", Limit: 2, Offset: off})
		if err != nil {
			t.Fatal(err)
		}
		for _, h := range page {
			paged = append(paged, h.ID)
		}
	}
	seen := map[int64]bool{}
	for _, id := range paged {
		seen[id] = true
	}
	for _, id := range append(ids, other) {
		if !seen[id] {
			t.Errorf("paging skipped track %d (pages %v)", id, paged)
		}
	}
}

func TestBrowseQueries(t *testing.T) {
	s := openTemp(t)
	ctx := t.Context()
	q := s.Queries
	zed, _ := PutArtist(ctx, q, "Zed")
	abba, _ := PutArtist(ctx, q, "abba")
	various, _ := PutArtist(ctx, q, "Various Artists")
	gold, _ := PutAlbum(ctx, q, valid(abba), "Gold", sql.NullInt64{})
	comp, _ := PutAlbum(ctx, q, valid(various), "Hits", sql.NullInt64{})
	orphanAlbum, _ := PutAlbum(ctx, q, sql.NullInt64{}, "Untitled", sql.NullInt64{})
	track := func(ref, title string, artist, album int64, no int64) int64 {
		t.Helper()
		p := db.UpsertTrackParams{Source: "local", SourceRef: ref, Title: title, Now: 1}
		if artist != 0 {
			p.ArtistID = valid(artist)
		}
		if album != 0 {
			p.AlbumID = valid(album)
		}
		if no != 0 {
			p.TrackNo = valid(no)
		}
		id, err := q.UpsertTrack(ctx, p)
		if err != nil {
			t.Fatal(err)
		}
		return id
	}
	g2 := track("g2", "SOS", abba, gold, 2)
	g1 := track("g1", "Dancing Queen", abba, gold, 1)
	track("h1", "Hit", zed, comp, 1)
	track("z1", "Loose", zed, 0, 0)
	track("o1", "Orphan", 0, orphanAlbum, 0)
	gone := track("x1", "Gone", zed, gold, 9)
	if err := q.RemoveTrack(ctx, db.RemoveTrackParams{ID: gone, Now: 2}); err != nil {
		t.Fatal(err)
	}

	artists, err := q.ListArtistsForSource(ctx, db.ListArtistsForSourceParams{Source: "local", Lim: 10})
	if err != nil {
		t.Fatal(err)
	}
	var names []string
	for _, a := range artists {
		names = append(names, a.Name)
	}
	if want := []string{"abba", "Various Artists", "Zed"}; !equalStrings(names, want) {
		t.Errorf("artists = %v, want %v", names, want)
	}
	if ok, _ := q.HasUnknownArtist(ctx, "local"); !ok {
		t.Error("unknown artist node missing")
	}
	albums, err := q.ListAlbumsForArtist(ctx, db.ListAlbumsForArtistParams{ArtistID: valid(abba), Source: "local", Lim: 10})
	if err != nil || len(albums) != 1 || albums[0].ID != gold {
		t.Errorf("abba albums = %v, %v", albums, err)
	}
	if albums, _ := q.ListAlbumsForArtist(ctx, db.ListAlbumsForArtistParams{ArtistID: valid(0), Source: "local", Lim: 10}); len(albums) != 1 || albums[0].ID != orphanAlbum {
		t.Errorf("unknown-artist albums = %v", albums)
	}
	if ok, _ := q.HasLooseTracks(ctx, db.HasLooseTracksParams{ArtistID: valid(zed), Source: "local"}); !ok {
		t.Error("zed loose tracks missing")
	}
	tracks, err := q.ListTracksForAlbum(ctx, db.ListTracksForAlbumParams{AlbumID: valid(gold), Source: "local", Lim: 10})
	if err != nil || len(tracks) != 2 || tracks[0].ID != g1 || tracks[1].ID != g2 {
		t.Errorf("gold tracks = %+v, %v", tracks, err)
	}
	page, _ := q.ListTracksForAlbum(ctx, db.ListTracksForAlbumParams{AlbumID: valid(gold), Source: "local", Lim: 1, Off: 1})
	if len(page) != 1 || page[0].ID != g2 {
		t.Errorf("paged gold tracks = %+v", page)
	}
}

func TestProbedDurationGuardedByFileVersion(t *testing.T) {
	s := openTemp(t)
	ctx := t.Context()
	q := s.Queries
	id := seedTrack(t, s, "/m/a.ogg", "A", "X", "Y")
	if err := q.UpsertLocalFile(ctx, db.UpsertLocalFileParams{Path: "/m/a.ogg", TrackID: id, Size: 10, MtimeNs: 1, NeedsProbe: 1, ScannedAt: 1}); err != nil {
		t.Fatal(err)
	}
	if err := q.UpsertLocalFile(ctx, db.UpsertLocalFileParams{Path: "/m/a.ogg", TrackID: id, Size: 20, MtimeNs: 2, NeedsProbe: 1, ScannedAt: 2}); err != nil {
		t.Fatal(err)
	}
	n, err := q.SetProbedDuration(ctx, db.SetProbedDurationParams{DurationMs: 999, Path: "/m/a.ogg", Size: 10, MtimeNs: 1})
	if err != nil || n != 0 {
		t.Fatalf("stale probe applied: %d, %v", n, err)
	}
	n, err = q.SetProbedDuration(ctx, db.SetProbedDurationParams{DurationMs: 5000, Path: "/m/a.ogg", Size: 20, MtimeNs: 2})
	if err != nil || n != 1 {
		t.Fatalf("current probe: %d, %v", n, err)
	}
	tr, _ := q.GetTrack(ctx, id)
	if tr.DurationMs != 5000 {
		t.Errorf("duration %d", tr.DurationMs)
	}
}

func equalStrings(a, b []string) bool {
	if len(a) != len(b) {
		return false
	}
	for i := range a {
		if a[i] != b[i] {
			return false
		}
	}
	return true
}
