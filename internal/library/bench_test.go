package library

import (
	"context"
	"database/sql"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"slices"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/library/fixture"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

const (
	coldBudget   = 60 * time.Second
	rescanBudget = 5 * time.Second
	burstBudget  = 5 * time.Second
	searchBudget = 20 * time.Millisecond
	browseBudget = 100 * time.Millisecond
	treeBudget   = 50 * time.Millisecond
)

// Run without -race: KOOKBOX_SCAN_BENCH=1 [KOOKBOX_SCAN_BENCH_TRACKS=n] go test -run TestScan50k -v ./internal/library
func TestScan50k(t *testing.T) {
	if os.Getenv("KOOKBOX_SCAN_BENCH") == "" {
		t.Skip("set KOOKBOX_SCAN_BENCH=1 to run the 50k-track scan benchmark")
	}
	n := 50000
	if v, err := strconv.Atoi(os.Getenv("KOOKBOX_SCAN_BENCH_TRACKS")); err == nil && v > 0 {
		n = v
	}
	root := filepath.Join(t.TempDir(), "music")
	st := openStore(t)
	ctx := context.Background()

	start := time.Now()
	tracks := fixture.Library(n, 30<<10)
	writeParallel(t, root, tracks)
	t.Logf("generated %d files in %v", len(tracks), time.Since(start).Round(time.Millisecond))

	s := NewScanner(st, []string{root}, quiet)
	start = time.Now()
	res, err := s.Scan(ctx, root)
	cold := time.Since(start)
	if err != nil {
		t.Fatal(err)
	}
	var ms runtime.MemStats
	runtime.ReadMemStats(&ms)
	t.Logf("cold scan: %v (%+v), heap in use %d MiB, sys %d MiB", cold.Round(time.Millisecond), res, ms.HeapInuse>>20, ms.Sys>>20)
	if res.Added != n || res.Failed != 0 {
		t.Fatalf("cold scan result %+v", res)
	}

	var artists, albums, withArt int
	if err := st.DB.QueryRow("SELECT (SELECT count(*) FROM artists), (SELECT count(*) FROM albums), (SELECT count(*) FROM albums WHERE art_path IS NOT NULL)").Scan(&artists, &albums, &withArt); err != nil {
		t.Fatal(err)
	}
	t.Logf("library: %d artists, %d albums (%d with art)", artists, albums, withArt)

	start = time.Now()
	res, err = s.Scan(ctx, root)
	rescan := time.Since(start)
	if err != nil || res.Unchanged != n || res.Changed() {
		t.Fatalf("rescan %+v %v", res, err)
	}
	t.Logf("no-change rescan: %v", rescan.Round(time.Millisecond))

	p50, p95, broad := searchLatency(t, st, tracks)
	t.Logf("selective search: p50 %v, p95 %v; broad prefixes: %s", p50, p95, broad)

	browse := browseLatency(t, st)
	t.Logf("browse: slowest root page or artist/album step %v", browse.Round(100*time.Microsecond))
	tree := libraryTreeLatency(t, st)
	t.Logf("library tree: slowest page, seek or recent listing %v", tree.Round(100*time.Microsecond))

	burst := burstLatency(t, st, root)
	t.Logf("100-file burst visible in search after %v", burst.Round(time.Millisecond))

	for _, c := range []struct {
		name      string
		got, want time.Duration
	}{
		{"cold scan", cold, coldBudget},
		{"no-change rescan", rescan, rescanBudget},
		{"burst", burst, burstBudget},
		{"selective search p95", p95, searchBudget},
		{"browse", browse, browseBudget},
		{"library tree", tree, treeBudget},
	} {
		if c.got > c.want {
			t.Errorf("%s took %v, budget %v", c.name, c.got, c.want)
		}
	}
}

func writeParallel(t *testing.T, root string, tracks []fixture.Track) {
	t.Helper()
	var wg sync.WaitGroup
	errs := make(chan error, 1)
	work := make(chan fixture.Track)
	for range runtime.NumCPU() {
		wg.Go(func() {
			for tr := range work {
				if err := fixture.Write(root, tr); err != nil {
					select {
					case errs <- err:
					default:
					}
				}
			}
		})
	}
	for _, tr := range tracks {
		work <- tr
	}
	close(work)
	wg.Wait()
	select {
	case err := <-errs:
		t.Fatal(err)
	default:
	}
}

func searchLatency(t *testing.T, st *store.Store, tracks []fixture.Track) (p50, p95 time.Duration, broad string) {
	t.Helper()
	ctx := context.Background()
	timeQuery := func(q string) time.Duration {
		start := time.Now()
		if _, err := st.SearchTracks(ctx, store.SearchOpts{Query: q, Source: Source, Limit: 50}); err != nil {
			t.Fatal(err)
		}
		return time.Since(start)
	}
	var samples []time.Duration
	for i := 0; i < len(tracks) && len(samples) < 300; i += max(len(tracks)/300, 1) {
		words := strings.Fields(tracks[i].Title)
		if len(words) < 2 {
			continue
		}
		q := prefix(words[0], 4) + " " + prefix(words[1], 3)
		samples = append(samples, timeQuery(q))
	}
	slices.Sort(samples)
	p50 = samples[len(samples)/2]
	p95 = samples[len(samples)*95/100]
	var parts []string
	for _, q := range []string{"b", "bl", "blu", "night"} {
		parts = append(parts, fmt.Sprintf("%q %v", q, timeQuery(q).Round(100*time.Microsecond)))
	}
	return p50.Round(10 * time.Microsecond), p95.Round(10 * time.Microsecond), strings.Join(parts, ", ")
}

func browseLatency(t *testing.T, st *store.Store) time.Duration {
	t.Helper()
	ctx := context.Background()
	var worst time.Duration
	timed := func(f func() error) {
		start := time.Now()
		if err := f(); err != nil {
			t.Fatal(err)
		}
		worst = max(worst, time.Since(start))
	}
	var artists []db.ListArtistsForSourceRow
	for off := int64(0); ; off += 500 {
		var rows []db.ListArtistsForSourceRow
		timed(func() (err error) {
			rows, err = st.ListArtistsForSource(ctx, db.ListArtistsForSourceParams{Source: Source, Off: off, Lim: 500})
			return err
		})
		artists = append(artists, rows...)
		if len(rows) < 500 {
			break
		}
	}
	timed(func() error { _, err := st.HasUnknownArtist(ctx, Source); return err })
	for i := 0; i < len(artists); i += max(len(artists)/50, 1) {
		id := sql.NullInt64{Int64: artists[i].ID, Valid: true}
		timed(func() error {
			if _, err := st.HasLooseTracks(ctx, db.HasLooseTracksParams{ArtistID: id, Source: Source}); err != nil {
				return err
			}
			albums, err := st.ListAlbumsForArtist(ctx, db.ListAlbumsForArtistParams{ArtistID: id, Source: Source, Lim: 500})
			if err != nil || len(albums) == 0 {
				return err
			}
			_, err = st.ListTracksForAlbum(ctx, db.ListTracksForAlbumParams{AlbumID: sql.NullInt64{Int64: albums[0].ID, Valid: true}, Source: Source, Lim: 500})
			return err
		})
	}
	return worst
}

func libraryTreeLatency(t *testing.T, st *store.Store) time.Duration {
	t.Helper()
	ctx := context.Background()
	var worst time.Duration
	timed := func(f func() error) {
		start := time.Now()
		if err := f(); err != nil {
			t.Fatal(err)
		}
		worst = max(worst, time.Since(start))
	}
	for _, since := range []int64{0, time.Now().Add(-7 * 24 * time.Hour).UnixMilli()} {
		var artists []store.BrowseArtist
		for off := 0; ; off += 200 {
			var rows []store.BrowseArtist
			timed(func() (err error) {
				rows, err = st.BrowseArtists(ctx, store.BrowseOpts{AddedSince: since, Limit: 201, Offset: off})
				return err
			})
			artists = append(artists, rows[:min(len(rows), 200)]...)
			if len(rows) <= 200 {
				break
			}
		}
		for _, p := range []string{"a", "be", "zz", "mö", "night ghost"} {
			timed(func() error { _, _, err := st.SeekArtist(ctx, store.BrowseOpts{AddedSince: since}, p); return err })
		}
		for i := 0; i < len(artists); i += max(len(artists)/50, 1) {
			opts := store.BrowseOpts{AddedSince: since, Limit: 101}
			timed(func() error {
				if _, _, err := st.LooseNewest(ctx, artists[i].ID, opts); err != nil {
					return err
				}
				albums, err := st.BrowseAlbums(ctx, artists[i].ID, opts)
				if err != nil || len(albums) == 0 {
					return err
				}
				_, err = st.BrowseAlbumTracks(ctx, albums[0].ID, opts)
				return err
			})
		}
	}
	return worst
}

func prefix(s string, n int) string {
	r := []rune(s)
	return string(r[:min(n, len(r))])
}

func burstLatency(t *testing.T, st *store.Store, root string) time.Duration {
	t.Helper()
	lib, err := New(st, Options{Roots: []string{root}, PollInterval: time.Second, Logger: quiet})
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan error, 1)
	go func() { done <- lib.Run(ctx) }()
	defer func() {
		cancel()
		if err := <-done; err != nil {
			t.Error(err)
		}
	}()
	<-lib.Ready()

	start := time.Now()
	for i := range 100 {
		if err := fixture.Write(root, fixture.Track{
			Path: filepath.Join("Burst Artist", "Burst Album", fmt.Sprintf("%03d Zyzzyva.mp3", i)), Title: "Zyzzyva",
			Artist: "Burst Artist", Album: "Burst Album", Duration: time.Minute,
		}); err != nil {
			t.Fatal(err)
		}
	}
	deadline := start.Add(30 * time.Second)
	for time.Now().Before(deadline) {
		hits, err := st.SearchTracks(ctx, store.SearchOpts{Query: "zyzzyva", Limit: 200})
		if err != nil {
			t.Fatal(err)
		}
		if len(hits) == 100 {
			return time.Since(start)
		}
		time.Sleep(25 * time.Millisecond)
	}
	t.Fatal("burst never became searchable")
	return 0
}
