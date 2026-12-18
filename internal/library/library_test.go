package library

import (
	"context"
	"database/sql"
	"os"
	"path/filepath"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/library/fixture"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type fakeWatcher struct {
	ready  chan struct{}
	notify func(string)
	resync func()
}

func newFakeWatcher() *fakeWatcher { return &fakeWatcher{ready: make(chan struct{})} }

func (f *fakeWatcher) watch(ctx context.Context, _ []string, notify func(string), resync, ready func()) error {
	f.notify, f.resync = notify, resync
	close(f.ready)
	ready()
	<-ctx.Done()
	return nil
}

func tempRoot(t *testing.T) string {
	t.Helper()
	root, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	return root
}

func fastOptions(root string, w watcher) Options {
	return Options{
		Roots:             []string{root},
		Debounce:          40 * time.Millisecond,
		ChangeWindow:      60 * time.Millisecond,
		PollInterval:      30 * time.Millisecond,
		ReconcileInterval: time.Hour,
		RetryBackoff:      20 * time.Millisecond,
		Logger:            quiet,
		watcher:           w,
	}
}

func startLibrary(t *testing.T, st *store.Store, opts Options) *Library {
	t.Helper()
	lib, err := New(st, opts)
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan error, 1)
	go func() { done <- lib.Run(ctx) }()
	t.Cleanup(func() {
		cancel()
		select {
		case err := <-done:
			if err != nil {
				t.Error(err)
			}
		case <-time.After(5 * time.Second):
			t.Error("library did not stop")
		}
	})
	return lib
}

func nextChange(t *testing.T, lib *Library) Changed {
	t.Helper()
	select {
	case c := <-lib.Changes():
		return c
	case <-time.After(5 * time.Second):
		t.Fatal("no library change")
		return Changed{}
	}
}

func TestLibraryFollowsChangesWithPolling(t *testing.T) {
	root := tempRoot(t)
	st := openStore(t)
	write(t, root, fixture.Track{Path: "A/B/01.mp3", Title: "Initial"})
	lib := startLibrary(t, st, fastOptions(root, pollWatcher{interval: 30 * time.Millisecond}))

	if c := nextChange(t, lib); c.Added != 1 {
		t.Fatalf("initial change %+v", c)
	}

	for i := range 20 {
		write(t, root, fixture.Track{Path: filepath.Join("Burst", "Album", string(rune('a'+i))+".mp3"), Title: "Burst"})
	}
	var got Changed
	for got.Added < 20 {
		got.add(nextChange(t, lib))
	}
	if got.Added != 20 {
		t.Fatalf("burst %+v", got)
	}

	if err := os.RemoveAll(filepath.Join(root, "Burst")); err != nil {
		t.Fatal(err)
	}
	var removed Changed
	for removed.Removed < 20 {
		removed.add(nextChange(t, lib))
	}
	hits, err := st.SearchTracks(context.Background(), store.SearchOpts{Query: "burst", Limit: 50})
	if err != nil || len(hits) != 0 {
		t.Fatalf("removed burst still searchable: %d %v", len(hits), err)
	}
}

func TestLibraryRetriesFilesChangingDuringRead(t *testing.T) {
	root := tempRoot(t)
	st := openStore(t)
	fw := newFakeWatcher()
	path := filepath.Join(root, "copying.mp3")
	var calls atomic.Int32
	var once sync.Once
	afterReadHook = func(p string) {
		if p != path {
			return
		}
		calls.Add(1)
		once.Do(func() {
			at := time.Now().Add(time.Hour)
			_ = os.Chtimes(path, at, at)
		})
	}
	t.Cleanup(func() { afterReadHook = nil })
	lib := startLibrary(t, st, fastOptions(root, fw))
	<-lib.Ready()

	write(t, root, fixture.Track{Path: "copying.mp3", Title: "Copying"})
	fw.notify(path)
	if c := nextChange(t, lib); c.Added != 1 {
		t.Fatalf("change %+v", c)
	}
	if n := calls.Load(); n < 2 {
		t.Fatalf("file read %d times, want a retry", n)
	}
}

func TestLibraryResyncReconciles(t *testing.T) {
	root := tempRoot(t)
	st := openStore(t)
	fw := newFakeWatcher()
	lib := startLibrary(t, st, fastOptions(root, fw))
	<-fw.ready

	write(t, root, fixture.Track{Path: "missed.mp3", Title: "Missed"})
	fw.resync()
	if c := nextChange(t, lib); c.Added != 1 {
		t.Fatalf("resync change %+v", c)
	}
}

func TestChangesCoalesce(t *testing.T) {
	lib := &Library{opts: Options{ChangeWindow: 50 * time.Millisecond}, changes: make(chan Changed, 1)}
	start := time.Now()
	for range 5 {
		lib.emit(Changed{Added: 1})
	}
	c := <-lib.Changes()
	if c.Added != 5 || time.Since(start) < 50*time.Millisecond {
		t.Fatalf("first window %+v after %v", c, time.Since(start))
	}

	lib.emit(Changed{Removed: 1})
	time.Sleep(80 * time.Millisecond)
	lib.emit(Changed{Updated: 1})
	time.Sleep(80 * time.Millisecond)
	if c := <-lib.Changes(); c != (Changed{Removed: 1, Updated: 1}) {
		t.Fatalf("unread values not merged: %+v", c)
	}
	select {
	case c := <-lib.Changes():
		t.Fatalf("extra change %+v", c)
	default:
	}
}

func TestProbeBackfill(t *testing.T) {
	_, ffprobe := ffmpegPaths(t)
	root := tempRoot(t)
	st := openStore(t)
	path := filepath.Join(root, "Artist", "Album", "01 Opus.opus")
	encode(t, path, 4.25)
	opts := fastOptions(root, newFakeWatcher())
	opts.FFprobe = ffprobe
	startLibrary(t, st, opts)

	deadline := time.Now().Add(10 * time.Second)
	for time.Now().Before(deadline) {
		var ms int64
		var needs int
		err := st.DB.QueryRow("SELECT t.duration_ms, lf.needs_probe FROM tracks t JOIN local_files lf ON lf.track_id = t.id WHERE lf.path = ?", path).Scan(&ms, &needs)
		if err == nil && needs == 0 {
			if ms < 4200 || ms > 4300 {
				t.Fatalf("probed duration %d ms", ms)
			}
			return
		}
		time.Sleep(20 * time.Millisecond)
	}
	t.Fatal("duration never probed")
}

func TestProbeKeepsUnavailableFilesQueued(t *testing.T) {
	st := openStore(t)
	ctx := context.Background()
	id, err := st.UpsertTrack(ctx, db.UpsertTrackParams{Source: Source, SourceRef: "/offline/a.opus", Title: "A", Now: 1})
	if err != nil {
		t.Fatal(err)
	}
	if err := st.UpsertLocalFile(ctx, db.UpsertLocalFileParams{Path: "/offline/a.opus", TrackID: id, Size: 1, MtimeNs: 1, NeedsProbe: 1, ScannedAt: 1}); err != nil {
		t.Fatal(err)
	}
	p := &prober{st: st, ffprobe: "/nonexistent/ffprobe", workers: 1, log: quiet, attempts: map[string]int{}}
	for range probeAttempts + 1 {
		if _, err := p.drainOnce(ctx, ""); err != nil {
			t.Fatal(err)
		}
	}
	f, err := st.GetLocalFile(ctx, "/offline/a.opus")
	if err != nil || f.NeedsProbe != 1 {
		t.Fatalf("offline file dropped from the probe queue: %+v %v", f, err)
	}
}

func TestNewResolvesRoots(t *testing.T) {
	target := tempRoot(t)
	link := filepath.Join(t.TempDir(), "link")
	if err := os.Symlink(target, link); err != nil {
		t.Skip(err)
	}
	lib, err := New(openStore(t), Options{Roots: []string{"", link, " "}, Logger: quiet})
	if err != nil {
		t.Fatal(err)
	}
	if len(lib.opts.Roots) != 1 || lib.opts.Roots[0] != target {
		t.Fatalf("roots %v, want [%s]", lib.opts.Roots, target)
	}
}

func TestOfflineSymlinkRootIsNotPruned(t *testing.T) {
	target := tempRoot(t)
	link := filepath.Join(t.TempDir(), "link")
	if err := os.Symlink(target, link); err != nil {
		t.Skip(err)
	}
	st := openStore(t)
	path := write(t, target, fixture.Track{Path: "A/B/01.mp3", Title: "One"})
	scan(t, NewScanner(st, []string{target}, quiet), target)
	if err := os.Rename(target, target+".offline"); err != nil {
		t.Fatal(err)
	}
	lib := startLibrary(t, st, fastOptions(link, newFakeWatcher()))
	<-lib.Ready()
	if len(lib.opts.Roots) != 1 || lib.opts.Roots[0] != target {
		t.Fatalf("offline root resolved to %v, want [%s]", lib.opts.Roots, target)
	}
	var removed sql.NullInt64
	if err := st.DB.QueryRow("SELECT removed_at FROM tracks WHERE source_ref = ?", path).Scan(&removed); err != nil {
		t.Fatal(err)
	}
	if removed.Valid {
		t.Fatal("track under an offline symlinked root was tombstoned")
	}
}

func TestCanonicalFollowsDanglingLinks(t *testing.T) {
	base := tempRoot(t)
	if err := os.Symlink(filepath.Join(base, "disk"), filepath.Join(base, "mnt")); err != nil {
		t.Skip(err)
	}
	if err := os.Symlink("mnt/Music", filepath.Join(base, "link")); err != nil {
		t.Fatal(err)
	}
	got, verified, err := canonical(filepath.Join(base, "link", "Rock"))
	if err != nil || verified {
		t.Fatal(verified, err)
	}
	if want := filepath.Join(base, "disk", "Music", "Rock"); got != want {
		t.Fatalf("canonical %q, want %q", got, want)
	}
}

func TestCanonicalRejectsDotDotInDanglingLinks(t *testing.T) {
	base := tempRoot(t)
	if err := os.Symlink("jump/../Music", filepath.Join(base, "link")); err != nil {
		t.Skip(err)
	}
	if _, _, err := canonical(filepath.Join(base, "link")); err == nil {
		t.Fatal("dangling link through .. resolved lexically")
	}
}

func TestCanonicalTrailingSlashTarget(t *testing.T) {
	base := tempRoot(t)
	if err := os.Symlink(filepath.Join(base, "disk", "music")+"/", filepath.Join(base, "link")); err != nil {
		t.Skip(err)
	}
	got, _, err := canonical(filepath.Join(base, "link"))
	if err != nil {
		t.Fatal(err)
	}
	if want := filepath.Join(base, "disk", "music"); got != want {
		t.Fatalf("canonical %q, want %q", got, want)
	}
}

func TestPruneDeferredUntilRootsReturn(t *testing.T) {
	old, present := tempRoot(t), tempRoot(t)
	missing := filepath.Join(tempRoot(t), "later")
	st := openStore(t)
	stale := write(t, old, fixture.Track{Path: "A/01.mp3", Title: "Stale"})
	scan(t, NewScanner(st, []string{old}, quiet), old)
	isLive := func() bool {
		var removed sql.NullInt64
		if err := st.DB.QueryRow("SELECT removed_at FROM tracks WHERE source_ref = ?", stale).Scan(&removed); err != nil {
			t.Fatal(err)
		}
		return !removed.Valid
	}

	fw := newFakeWatcher()
	opts := fastOptions(present, fw)
	opts.Roots = append(opts.Roots, missing)
	lib := startLibrary(t, st, opts)
	<-lib.Ready()
	if !isLive() {
		t.Fatal("pruned while a root was missing")
	}
	if err := os.Mkdir(missing, 0o755); err != nil {
		t.Fatal(err)
	}
	fw.resync()
	if c := nextChange(t, lib); c.Removed != 1 || isLive() {
		t.Fatalf("deferred prune change %+v", c)
	}
}

func TestPruneBeforeRun(t *testing.T) {
	old, present := tempRoot(t), tempRoot(t)
	st := openStore(t)
	write(t, old, fixture.Track{Path: "A/01.mp3", Title: "Stale"})
	scan(t, NewScanner(st, []string{old}, quiet), old)

	missing := fastOptions(present, newFakeWatcher())
	missing.Roots = append(missing.Roots, filepath.Join(tempRoot(t), "later"))
	deferred, err := New(st, missing)
	if err != nil {
		t.Fatal(err)
	}
	if deferred.Prune(t.Context()) || len(liveTracks(t, st)) != 1 {
		t.Fatal("pruned while a root was missing")
	}

	lib, err := New(st, fastOptions(present, newFakeWatcher()))
	if err != nil {
		t.Fatal(err)
	}
	if !lib.Prune(t.Context()) || len(liveTracks(t, st)) != 0 {
		t.Fatal("did not prune the removed root")
	}
	if !lib.Prune(t.Context()) {
		t.Fatal("a second prune reported not done")
	}
}
