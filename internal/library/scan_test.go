package library

import (
	"context"
	"database/sql"
	"encoding/binary"
	"io"
	"log/slog"
	"os"
	"path/filepath"
	"runtime"
	"strconv"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/library/fixture"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

var quiet = slog.New(slog.NewTextHandler(io.Discard, nil))

func openStore(t testing.TB) *store.Store {
	t.Helper()
	st, err := store.Open(context.Background(), filepath.Join(t.TempDir(), "kookbox.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	return st
}

func write(t testing.TB, root string, tr fixture.Track) string {
	t.Helper()
	if tr.Duration == 0 {
		tr.Duration = 200 * time.Second
	}
	if err := fixture.Write(root, tr); err != nil {
		t.Fatal(err)
	}
	return filepath.Join(root, tr.Path)
}

func scan(t testing.TB, s *Scanner, scopes ...string) Result {
	t.Helper()
	r, err := s.Scan(context.Background(), scopes...)
	if err != nil {
		t.Fatal(err)
	}
	return r
}

func liveTracks(t testing.TB, st *store.Store) map[string]db.GetTrackViewRow {
	t.Helper()
	rows, err := st.DB.Query("SELECT id FROM tracks WHERE removed_at IS NULL")
	if err != nil {
		t.Fatal(err)
	}
	defer rows.Close()
	out := map[string]db.GetTrackViewRow{}
	var ids []int64
	for rows.Next() {
		var id int64
		if err := rows.Scan(&id); err != nil {
			t.Fatal(err)
		}
		ids = append(ids, id)
	}
	for _, id := range ids {
		v, err := st.GetTrackView(context.Background(), id)
		if err != nil {
			t.Fatal(err)
		}
		out[v.SourceRef] = v
	}
	return out
}

func touch(t *testing.T, path string, d time.Duration) {
	t.Helper()
	at := time.Now().Add(d)
	if err := os.Chtimes(path, at, at); err != nil {
		t.Fatal(err)
	}
}

func TestScanAddChangeRemove(t *testing.T) {
	root := t.TempDir()
	st := openStore(t)
	s := NewScanner(st, []string{root}, quiet)

	a := write(t, root, fixture.Track{Path: "A/X/01.mp3", Title: "One", Artist: "Beyoncé", Album: "Lemonade", TrackNo: 1})
	b := write(t, root, fixture.Track{Path: "A/X/02.flac", Title: "Two", Artist: "BEYONCÉ", Album: "LEMONADE", TrackNo: 2})
	if err := os.WriteFile(filepath.Join(root, "A", "X", "notes.txt"), []byte("hi"), 0o644); err != nil {
		t.Fatal(err)
	}
	write(t, root, fixture.Track{Path: ".hidden/03.mp3", Title: "Hidden"})

	r := scan(t, s, root)
	if r.Added != 2 || r.Removed != 0 || r.Failed != 0 {
		t.Fatalf("first scan %+v", r)
	}
	tracks := liveTracks(t, st)
	if len(tracks) != 2 || tracks[a].ArtistID != tracks[b].ArtistID || tracks[a].AlbumID != tracks[b].AlbumID {
		t.Fatalf("unicode variants not merged: %+v", tracks)
	}
	if tracks[a].DurationMs < 199000 || tracks[a].DurationMs > 201000 {
		t.Errorf("duration %d", tracks[a].DurationMs)
	}

	if r := scan(t, s, root); r.Unchanged != 2 || r.Changed() {
		t.Fatalf("no-op rescan %+v", r)
	}

	write(t, root, fixture.Track{Path: "A/X/01.mp3", Title: "One (Remix)", Artist: "Beyoncé", Album: "Lemonade", TrackNo: 1})
	touch(t, a, time.Second)
	if r := scan(t, s, root); r.Updated != 1 {
		t.Fatalf("change scan %+v", r)
	}
	if got := liveTracks(t, st)[a].Title; got != "One (Remix)" {
		t.Errorf("title after change %q", got)
	}

	id := tracks[b].ID
	if err := os.Remove(b); err != nil {
		t.Fatal(err)
	}
	if r := scan(t, s, root); r.Removed != 1 {
		t.Fatalf("remove scan %+v", r)
	}
	if _, ok := liveTracks(t, st)[b]; ok {
		t.Fatal("removed file still live")
	}

	write(t, root, fixture.Track{Path: "A/X/02.flac", Title: "Two", Artist: "Beyoncé", Album: "Lemonade"})
	scan(t, s, root)
	if got := liveTracks(t, st)[b].ID; got != id {
		t.Errorf("revived file got track %d, want %d", got, id)
	}
}

func TestScopedScanLeavesOtherDirectories(t *testing.T) {
	root := t.TempDir()
	st := openStore(t)
	s := NewScanner(st, []string{root}, quiet)
	keep := write(t, root, fixture.Track{Path: "Keep/Album/01.mp3", Title: "Keep"})
	gone := write(t, root, fixture.Track{Path: "Scoped/Album/01.mp3", Title: "Gone"})
	write(t, root, fixture.Track{Path: "ScopedSibling/Album/01.mp3", Title: "Sibling"})
	scan(t, s, root)

	if err := os.Remove(gone); err != nil {
		t.Fatal(err)
	}
	r := scan(t, s, filepath.Join(root, "Scoped"))
	if r.Removed != 1 || r.Unchanged != 0 {
		t.Fatalf("scoped scan %+v", r)
	}
	live := liveTracks(t, st)
	if _, ok := live[keep]; !ok || len(live) != 2 {
		t.Fatalf("scoped scan touched other dirs: %v", live)
	}

	if err := os.RemoveAll(filepath.Join(root, "Keep")); err != nil {
		t.Fatal(err)
	}
	if r := scan(t, s, filepath.Join(root, "Keep", "Album", "01.mp3")); r.Removed != 1 {
		t.Fatalf("file-scope removal %+v", r)
	}
}

func TestScanNeverRemovesOnMissingRootOrUnreadableDir(t *testing.T) {
	root := filepath.Join(t.TempDir(), "music")
	st := openStore(t)
	s := NewScanner(st, []string{root}, quiet)
	write(t, root, fixture.Track{Path: "A/a.mp3", Title: "A"})
	write(t, root, fixture.Track{Path: "B/b.mp3", Title: "B"})
	scan(t, s, root)

	if runtime.GOOS != "windows" && os.Getuid() != 0 {
		locked := filepath.Join(root, "B")
		if err := os.Chmod(locked, 0); err != nil {
			t.Fatal(err)
		}
		r := scan(t, s, root)
		_ = os.Chmod(locked, 0o755)
		if r.Removed != 0 {
			t.Fatalf("unreadable dir caused removals: %+v", r)
		}

		if err := os.Chmod(locked, 0o644); err != nil {
			t.Fatal(err)
		}
		r = scan(t, s, root)
		_ = os.Chmod(locked, 0o755)
		if r.Removed != 0 {
			t.Fatalf("listable but unsearchable dir caused removals: %+v", r)
		}
	}

	moved := root + ".unmounted"
	if err := os.Rename(root, moved); err != nil {
		t.Fatal(err)
	}
	if r := scan(t, s, root); r.Removed != 0 {
		t.Fatalf("missing root caused removals: %+v", r)
	}
	if n := len(liveTracks(t, st)); n != 2 {
		t.Fatalf("%d live tracks after missing root", n)
	}
}

func TestCancelledScanRemovesNothing(t *testing.T) {
	root := t.TempDir()
	st := openStore(t)
	s := NewScanner(st, []string{root}, quiet)
	gone := write(t, root, fixture.Track{Path: "a.mp3", Title: "A"})
	scan(t, s, root)
	if err := os.Remove(gone); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := s.Scan(ctx, root); err == nil {
		t.Fatal("cancelled scan returned nil")
	}
	if n := len(liveTracks(t, st)); n != 1 {
		t.Fatalf("cancelled scan removed tracks: %d live", n)
	}
}

func TestMultipleRoots(t *testing.T) {
	r1, r2 := t.TempDir(), t.TempDir()
	st := openStore(t)
	s := NewScanner(st, []string{r1, r2}, quiet)
	write(t, r1, fixture.Track{Path: "a.mp3", Title: "A"})
	write(t, r2, fixture.Track{Path: "b.mp3", Title: "B"})
	if r := scan(t, s, r1, r2, "/elsewhere"); r.Added != 2 {
		t.Fatalf("%+v", r)
	}
	if r := scan(t, s, r2); r.Removed != 0 || r.Unchanged != 1 {
		t.Fatalf("second root rescan %+v", r)
	}
}

func TestCompilationAndUnreadable(t *testing.T) {
	root := t.TempDir()
	st := openStore(t)
	s := NewScanner(st, []string{root}, quiet)
	a := write(t, root, fixture.Track{Path: "VA/Hits/01.mp3", Title: "One", Artist: "Abba", AlbumArtist: "Various Artists", Album: "Hits"})
	b := write(t, root, fixture.Track{Path: "VA/Hits/02.mp3", Title: "Two", Artist: "Blondie", AlbumArtist: "Various Artists", Album: "Hits"})
	bad := filepath.Join(root, "VA", "Hits", "03 Broken.flac")
	if err := os.WriteFile(bad, []byte("fLaC\x00"), 0o644); err != nil {
		t.Fatal(err)
	}
	r := scan(t, s, root)
	if r.Added != 3 || r.Failed != 0 || r.NeedsProbe != 1 {
		t.Fatalf("%+v", r)
	}
	live := liveTracks(t, st)
	if live[a].AlbumID != live[b].AlbumID || live[a].ArtistID == live[b].ArtistID {
		t.Errorf("compilation split: %+v / %+v", live[a], live[b])
	}
	if live[bad].Title != "Broken" || live[bad].AlbumTitle.String != "Hits" {
		t.Errorf("unreadable file fallback: %+v", live[bad])
	}
}

func artOf(t *testing.T, st *store.Store, path string) string {
	t.Helper()
	v := liveTracks(t, st)[path]
	return v.AlbumArtPath.String
}

func TestAlbumArt(t *testing.T) {
	root := t.TempDir()
	st := openStore(t)
	s := NewScanner(st, []string{root}, quiet)
	pic := []byte{0xff, 0xd8, 0xff, 0xe0}
	first := write(t, root, fixture.Track{Path: "A/B/01.mp3", Title: "1", Artist: "A", Album: "B", TrackNo: 1})
	second := write(t, root, fixture.Track{Path: "A/B/02.mp3", Title: "2", Artist: "A", Album: "B", TrackNo: 2, Picture: pic})
	third := write(t, root, fixture.Track{Path: "A/B/03.mp3", Title: "3", Artist: "A", Album: "B", TrackNo: 3, Picture: pic})
	scan(t, s, root)
	if got := artOf(t, st, first); got != second {
		t.Fatalf("embedded art %q, want %q", got, second)
	}

	if err := os.Remove(second); err != nil {
		t.Fatal(err)
	}
	scan(t, s, root)
	if got := artOf(t, st, first); got != third {
		t.Fatalf("art after removing holder %q, want %q", got, third)
	}

	cover := filepath.Join(root, "A", "B", "Cover.JPG")
	if err := os.WriteFile(cover, pic, 0o644); err != nil {
		t.Fatal(err)
	}
	scan(t, s, cover)
	if got := artOf(t, st, first); got != cover {
		t.Fatalf("sidecar art %q, want %q", got, cover)
	}
	if err := os.Remove(cover); err != nil {
		t.Fatal(err)
	}
	scan(t, s, cover)
	if got := artOf(t, st, first); got != third {
		t.Fatalf("art after removing sidecar %q", got)
	}
}

func TestHiddenScopeIgnored(t *testing.T) {
	root := t.TempDir()
	st := openStore(t)
	s := NewScanner(st, []string{root}, quiet)
	hiddenFile := write(t, root, fixture.Track{Path: ".cache/a.mp3", Title: "Hidden"})
	dotFile := write(t, root, fixture.Track{Path: "A/.b.mp3", Title: "Dot"})
	if r := scan(t, s, hiddenFile, filepath.Dir(hiddenFile), dotFile); r.Added != 0 {
		t.Fatalf("hidden scopes indexed: %+v", r)
	}
}

func TestFullScanRefreshesSidecarArt(t *testing.T) {
	root := t.TempDir()
	st := openStore(t)
	s := NewScanner(st, []string{root}, quiet)
	track := write(t, root, fixture.Track{Path: "A/B/01.mp3", Title: "1", Artist: "A", Album: "B"})
	scan(t, s, root)
	cover := filepath.Join(root, "A", "B", "cover.jpg")
	if err := os.WriteFile(cover, []byte{0xff, 0xd8}, 0o644); err != nil {
		t.Fatal(err)
	}
	r := scan(t, s, root)
	if r.ArtChanged != 1 || !r.Changed() {
		t.Fatalf("full scan after adding a sidecar: %+v", r)
	}
	if got := artOf(t, st, track); got != cover {
		t.Fatalf("art %q, want %q", got, cover)
	}
}

func revOf(t *testing.T, st *store.Store, path string) string {
	t.Helper()
	return liveTracks(t, st)[path].AlbumArtRev.String
}

func TestInPlaceArtReplacementChangesRev(t *testing.T) {
	root := t.TempDir()
	st := openStore(t)
	s := NewScanner(st, []string{root}, quiet)
	pic := []byte{0xff, 0xd8, 0xff, 0xe0}
	track := write(t, root, fixture.Track{Path: "A/B/01.mp3", Title: "1", Artist: "A", Album: "B", Picture: pic})
	bare := write(t, root, fixture.Track{Path: "C/D/01.mp3", Title: "2", Artist: "C", Album: "D"})
	scan(t, s, root)
	embedded := revOf(t, st, track)
	if embedded == "" || revOf(t, st, bare) != "" {
		t.Fatalf("revs: embedded %q, bare %q", embedded, revOf(t, st, bare))
	}

	later := time.Now().Add(time.Hour)
	write(t, root, fixture.Track{Path: "A/B/01.mp3", Title: "1", Artist: "A", Album: "B", Picture: append(pic, 0)})
	if err := os.Chtimes(track, later, later); err != nil {
		t.Fatal(err)
	}
	if r := scan(t, s, track); r.ArtChanged != 1 {
		t.Fatalf("re-tagged embedded art: %+v", r)
	}
	if got := revOf(t, st, track); got == "" || got == embedded || artOf(t, st, track) != track {
		t.Fatalf("embedded rev %q after re-tag, was %q", got, embedded)
	}

	cover := filepath.Join(root, "A", "B", "cover.jpg")
	if err := os.WriteFile(cover, pic, 0o644); err != nil {
		t.Fatal(err)
	}
	scan(t, s, cover)
	first := revOf(t, st, track)
	if artOf(t, st, track) != cover || first == "" {
		t.Fatalf("sidecar art %q rev %q", artOf(t, st, track), first)
	}
	if r := scan(t, s, root); r.ArtChanged != 0 || revOf(t, st, track) != first {
		t.Fatalf("unchanged rescan: %+v, rev %q", r, revOf(t, st, track))
	}

	if err := os.WriteFile(cover, append(pic, 1, 2), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.Chtimes(cover, later, later); err != nil {
		t.Fatal(err)
	}
	if r := scan(t, s, cover); r.ArtChanged != 1 || !r.Changed() {
		t.Fatalf("in-place cover replacement: %+v", r)
	}
	if got := revOf(t, st, track); got == first || got == "" {
		t.Fatalf("rev %q after replacement, was %q", got, first)
	}
}

func TestAlbumYearFromAnyTrack(t *testing.T) {
	root := t.TempDir()
	st := openStore(t)
	s := NewScanner(st, []string{root}, quiet)
	for i := range 8 {
		year := 0
		if i == 5 {
			year = 2001
		}
		write(t, root, fixture.Track{Path: filepath.Join("A", "B", strconv.Itoa(i)+".mp3"), Title: "T", Artist: "A", Album: "B", Year: year})
	}
	scan(t, s, root)
	var year sql.NullInt64
	if err := st.DB.QueryRow("SELECT year FROM albums").Scan(&year); err != nil {
		t.Fatal(err)
	}
	if year.Int64 != 2001 {
		t.Errorf("album year %v, want 2001", year)
	}
}

func TestPruneOutsideRoots(t *testing.T) {
	a, b := t.TempDir(), t.TempDir()
	st := openStore(t)
	write(t, a, fixture.Track{Path: "a.mp3", Title: "A"})
	gone := write(t, b, fixture.Track{Path: "b.mp3", Title: "B"})
	scan(t, NewScanner(st, []string{a, b}, quiet), a, b)

	res, err := NewScanner(st, []string{a}, quiet).PruneOutsideRoots(context.Background())
	if err != nil || res.Removed != 1 {
		t.Fatalf("pruned %+v, %v", res, err)
	}
	live := liveTracks(t, st)
	if _, ok := live[gone]; ok || len(live) != 1 {
		t.Fatalf("live after prune: %v", live)
	}
}

func TestMalformedMP4DoesNotPanic(t *testing.T) {
	root := t.TempDir()
	path := filepath.Join(root, "Artist", "Album", "01 Broken.m4a")
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	atom := func(name string, body ...[]byte) []byte {
		b := []byte{0, 0, 0, 0}
		b = append(b, name...)
		for _, x := range body {
			b = append(b, x...)
		}
		binary.BigEndian.PutUint32(b, uint32(len(b)))
		return b
	}
	data := atom("data", []byte{0, 0, 0, 21, 0, 0, 0, 0, 7})
	ilst := atom("ilst", atom("\xa9nam", data))
	meta := atom("meta", []byte{0, 0, 0, 0}, ilst)
	file := append(atom("ftyp", []byte("M4A \x00\x00\x00\x00")), atom("moov", atom("udta", meta))...)
	if err := os.WriteFile(path, file, 0o644); err != nil {
		t.Fatal(err)
	}
	m, err := readMeta(root, path)
	if err != nil {
		t.Fatal(err)
	}
	if m.Title != "Broken" || m.Album != "Album" || m.TagErr == nil {
		t.Errorf("malformed mp4 fallback: %+v", m)
	}
}
