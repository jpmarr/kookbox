// Package library indexes local audio files into the store and keeps the index in step with the filesystem.
package library

import (
	"context"
	"log/slog"
	"path/filepath"
	"runtime"
	"slices"
	"strings"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/store"
)

// Changed summarises library changes over one coalescing window. Updated includes duration and album-art changes.
type Changed struct {
	Added, Updated, Removed int
}

func (c *Changed) add(o Changed) {
	c.Added += o.Added
	c.Updated += o.Updated
	c.Removed += o.Removed
}

// Options configures a Library. Zero durations take the defaults.
type Options struct {
	Roots []string
	// FFprobe fills durations the header readers cannot; empty disables probing.
	FFprobe           string
	Debounce          time.Duration
	ChangeWindow      time.Duration
	PollInterval      time.Duration
	ReconcileInterval time.Duration
	RetryBackoff      time.Duration
	// AnnounceQuiet and AnnounceMax bound how long additions gather before Additions reports them.
	AnnounceQuiet time.Duration
	AnnounceMax   time.Duration
	MaxRetries    int
	Logger        *slog.Logger

	watcher watcher
}

func (o *Options) defaults() {
	set := func(d *time.Duration, v time.Duration) {
		if *d <= 0 {
			*d = v
		}
	}
	set(&o.Debounce, 2*time.Second)
	set(&o.ChangeWindow, time.Second)
	set(&o.PollInterval, 30*time.Second)
	set(&o.ReconcileInterval, time.Hour)
	set(&o.RetryBackoff, 2*time.Second)
	set(&o.AnnounceQuiet, 15*time.Second)
	set(&o.AnnounceMax, 2*time.Minute)
	if o.MaxRetries <= 0 {
		o.MaxRetries = 5
	}
	if o.Logger == nil {
		o.Logger = slog.Default()
	}
	if o.watcher == nil {
		o.watcher = defaultWatcher(o.PollInterval, o.Logger)
	}
}

// Library scans its roots, watches them for changes and reports what changed.
type Library struct {
	opts       Options
	scanner    *Scanner
	log        *slog.Logger
	changes    chan Changed
	announce   *announcer
	ready      chan struct{}
	configured []string
	pruned     bool

	mu      sync.Mutex
	pending Changed
	timer   *time.Timer
}

// New returns a Library over opts.Roots. Empty entries are dropped; the rest are made absolute with symlinks resolved.
func New(st *store.Store, opts Options) (*Library, error) {
	opts.defaults()
	configured := make([]string, 0, len(opts.Roots))
	for _, r := range opts.Roots {
		if strings.TrimSpace(r) == "" {
			continue
		}
		abs, err := filepath.Abs(r)
		if err != nil {
			return nil, err
		}
		configured = append(configured, abs)
	}
	roots, unavailable := resolveRoots(configured)
	for _, r := range unavailable {
		opts.Logger.Warn("library: root unavailable; removed roots won't be pruned until it is back", "root", r)
	}
	opts.Roots = roots
	return &Library{
		opts:       opts,
		configured: configured,
		scanner:    NewScanner(st, opts.Roots, opts.Logger),
		log:        opts.Logger,
		changes:    make(chan Changed, 1),
		announce:   newAnnouncer(opts.AnnounceQuiet, opts.AnnounceMax),
		ready:      make(chan struct{}),
	}, nil
}

func resolveRoots(configured []string) (roots, unavailable []string) {
	for _, abs := range configured {
		resolved, verified, err := canonical(abs)
		if err != nil {
			resolved = abs
		}
		resolved = filepath.Clean(resolved)
		if !verified {
			unavailable = append(unavailable, resolved)
		}
		roots = append(roots, resolved)
	}
	return roots, unavailable
}

// Prune tombstones tracks outside the roots and reports whether that is done. Call it before Run, not during.
func (l *Library) Prune(ctx context.Context) bool {
	l.prune(ctx)
	return l.pruned
}

// prune tombstones tracks outside the roots, once, after every root has resolved to where it did at startup.
func (l *Library) prune(ctx context.Context) {
	if l.pruned {
		return
	}
	roots, unavailable := resolveRoots(l.configured)
	if len(unavailable) > 0 {
		return
	}
	if !slices.Equal(roots, l.opts.Roots) {
		l.log.Error("library: a root now resolves elsewhere; restart to pick it up", "now", roots, "was", l.opts.Roots)
		return
	}
	res, err := l.scanner.PruneOutsideRoots(ctx)
	if err != nil {
		l.log.Error("library: pruning removed roots failed", "err", err)
		return
	}
	l.pruned = true
	l.announce.add(res.Albums)
	if res.Removed > 0 {
		l.log.Info("library: removed tracks outside the configured roots", "count", res.Removed)
	}
	if res.Changed() {
		l.emit(Changed{Removed: res.Removed, Updated: res.ArtChanged})
	}
}

// Changes delivers coalesced change summaries, at most one per ChangeWindow. Unread summaries are merged.
func (l *Library) Changes() <-chan Changed { return l.changes }

// Additions delivers what was newly added, once additions stop arriving. Unread summaries are merged.
// The initial reconcile of an empty library is not reported.
func (l *Library) Additions() <-chan Additions { return l.announce.out }

// Ready is closed once the initial reconcile of every root has finished.
func (l *Library) Ready() <-chan struct{} { return l.ready }

// Scanner exposes the underlying scanner for one-off scans.
func (l *Library) Scanner() *Scanner { return l.scanner }

type retry struct {
	attempt int
	due     time.Time
}

type follower struct {
	l         *Library
	pending   map[string]time.Time
	retries   map[string]retry
	wakeProbe chan struct{}
	silent    bool
}

func signal(ch chan struct{}) {
	select {
	case ch <- struct{}{}:
	default:
	}
}

// Run watches the roots, performs the initial reconcile and then follows changes until ctx ends.
func (l *Library) Run(ctx context.Context) error {
	ctx, cancel := context.WithCancel(ctx)
	var wg sync.WaitGroup
	defer func() {
		cancel()
		wg.Wait()
		l.mu.Lock()
		if l.timer != nil {
			l.timer.Stop()
		}
		l.mu.Unlock()
		l.announce.stop()
	}()

	l.prune(ctx)
	events := make(chan string, 4096)
	resync := make(chan struct{}, 1)
	if !l.startWatcher(ctx, &wg, events, resync) {
		return nil
	}
	f := &follower{l: l, pending: map[string]time.Time{}, retries: map[string]retry{}, wakeProbe: make(chan struct{}, 1)}
	if l.opts.FFprobe != "" {
		p := &prober{
			st: l.scanner.st, ffprobe: l.opts.FFprobe, workers: max(runtime.NumCPU()/2, 1), log: l.log,
			onUpdated: func(n int) { l.emit(Changed{Updated: n}) },
		}
		wg.Go(func() { p.run(ctx, f.wakeProbe) })
	}

	l.prune(ctx)
	f.silent = !l.hasFiles(ctx)
	f.scan(ctx, true, l.opts.Roots)
	f.silent = false
	l.announce.release()
	close(l.ready)
	signal(f.wakeProbe)

	tick := time.NewTicker(max(l.opts.Debounce/4, 10*time.Millisecond))
	defer tick.Stop()
	reconcile := time.NewTicker(l.opts.ReconcileInterval)
	defer reconcile.Stop()
	for {
		select {
		case <-ctx.Done():
			return nil
		case p := <-events:
			f.pending[p] = time.Now()
		case <-resync:
			clear(f.pending)
			l.prune(ctx)
			f.scan(ctx, true, l.opts.Roots)
		case <-reconcile.C:
			l.prune(ctx)
			f.scan(ctx, true, l.opts.Roots)
		case now := <-tick.C:
			if due := f.due(now); len(due) > 0 {
				res := f.scan(ctx, false, due)
				for _, p := range due {
					if !slices.Contains(res.Retry, p) {
						delete(f.retries, p)
					}
				}
			}
		}
	}
}

// startWatcher returns once the watcher is observing, so the initial reconcile cannot miss a change.
func (l *Library) startWatcher(ctx context.Context, wg *sync.WaitGroup, events chan string, resync chan struct{}) bool {
	notify := func(path string) {
		select {
		case events <- path:
		default:
			signal(resync)
		}
	}
	watching := make(chan struct{})
	var once sync.Once
	ready := func() { once.Do(func() { close(watching) }) }
	wg.Go(func() {
		defer ready()
		if err := l.opts.watcher.watch(ctx, l.opts.Roots, notify, func() { signal(resync) }, ready); err != nil {
			l.log.Warn("library: watcher stopped; relying on periodic reconcile", "err", err)
		}
	})
	select {
	case <-watching:
		return true
	case <-ctx.Done():
		return false
	}
}

func (f *follower) due(now time.Time) []string {
	var due []string
	for p, at := range f.pending {
		if now.Sub(at) >= f.l.opts.Debounce {
			due = append(due, p)
			delete(f.pending, p)
		}
	}
	for p, r := range f.retries {
		if _, waiting := f.pending[p]; !waiting && !now.Before(r.due) {
			due = append(due, p)
		}
	}
	return due
}

func (f *follower) scan(ctx context.Context, full bool, scopes []string) Result {
	l := f.l
	start := time.Now()
	res, err := l.scanner.Scan(ctx, scopes...)
	if !f.silent {
		l.announce.add(res.Albums)
	}
	if err != nil {
		if ctx.Err() == nil {
			l.log.Error("library: scan failed", "err", err)
		}
		return res
	}
	if full || res.Changed() {
		l.log.Info("library: scanned", "added", res.Added, "updated", res.Updated, "removed", res.Removed,
			"unchanged", res.Unchanged, "failed", res.Failed, "took", time.Since(start).Round(time.Millisecond))
	}
	for _, p := range res.Retry {
		r := f.retries[p]
		r.attempt++
		if r.attempt > l.opts.MaxRetries {
			l.log.Warn("library: file kept changing; leaving it for the next reconcile", "path", p)
			delete(f.retries, p)
			continue
		}
		r.due = time.Now().Add(l.opts.RetryBackoff << (r.attempt - 1))
		f.retries[p] = r
	}
	if res.Changed() {
		l.emit(Changed{Added: res.Added, Updated: res.Updated + res.ArtChanged, Removed: res.Removed})
	}
	if res.NeedsProbe > 0 {
		signal(f.wakeProbe)
	}
	return res
}

func (l *Library) hasFiles(ctx context.Context) bool {
	has, err := l.scanner.st.HasLocalFiles(ctx)
	return err != nil || has
}

func (l *Library) emit(c Changed) {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.pending.add(c)
	if l.timer == nil {
		l.timer = time.AfterFunc(l.opts.ChangeWindow, l.flush)
	}
}

func (l *Library) flush() {
	l.mu.Lock()
	c := l.pending
	l.pending = Changed{}
	l.timer = nil
	l.mu.Unlock()
	for {
		select {
		case l.changes <- c:
			return
		default:
		}
		select {
		case old := <-l.changes:
			c.add(old)
		default:
		}
	}
}
