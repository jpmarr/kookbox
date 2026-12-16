// Package library indexes local audio files into the store and keeps the index in step with the filesystem.
package library

import (
	"context"
	"log/slog"
	"path/filepath"
	"runtime"
	"slices"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/store"
)

// Changed summarises library changes over one coalescing window.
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
	// FFprobe is the ffprobe binary used for durations the header readers cannot provide; empty disables probing.
	FFprobe           string
	Debounce          time.Duration
	ChangeWindow      time.Duration
	PollInterval      time.Duration
	ReconcileInterval time.Duration
	RetryBackoff      time.Duration
	MaxRetries        int
	Logger            *slog.Logger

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
	opts    Options
	scanner *Scanner
	log     *slog.Logger
	changes chan Changed
	ready   chan struct{}

	mu      sync.Mutex
	pending Changed
	timer   *time.Timer
}

// New returns a Library over opts.Roots, which are made absolute and cleaned.
func New(st *store.Store, opts Options) (*Library, error) {
	opts.defaults()
	roots := make([]string, 0, len(opts.Roots))
	for _, r := range opts.Roots {
		abs, err := filepath.Abs(r)
		if err != nil {
			return nil, err
		}
		roots = append(roots, filepath.Clean(abs))
	}
	opts.Roots = roots
	return &Library{
		opts:    opts,
		scanner: NewScanner(st, roots, opts.Logger),
		log:     opts.Logger,
		changes: make(chan Changed, 1),
		ready:   make(chan struct{}),
	}, nil
}

// Changes delivers coalesced change summaries, at most one per ChangeWindow. Unread summaries are merged.
func (l *Library) Changes() <-chan Changed { return l.changes }

// Ready is closed once the initial reconcile of every root has finished.
func (l *Library) Ready() <-chan struct{} { return l.ready }

// Scanner exposes the underlying scanner for one-off scans.
func (l *Library) Scanner() *Scanner { return l.scanner }

type retry struct {
	attempt int
	due     time.Time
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
	}()

	events := make(chan string, 4096)
	resync := make(chan struct{}, 1)
	signal := func(ch chan struct{}) {
		select {
		case ch <- struct{}{}:
		default:
		}
	}
	notify := func(path string) {
		select {
		case events <- path:
		default:
			signal(resync)
		}
	}
	watching := make(chan struct{})
	var watchOnce sync.Once
	markWatching := func() { watchOnce.Do(func() { close(watching) }) }
	wg.Go(func() {
		defer markWatching()
		if err := l.opts.watcher.watch(ctx, l.opts.Roots, notify, func() { signal(resync) }, markWatching); err != nil {
			l.log.Warn("library: watcher stopped; relying on periodic reconcile", "err", err)
		}
	})
	select {
	case <-watching:
	case <-ctx.Done():
		return nil
	}

	wakeProbe := make(chan struct{}, 1)
	if l.opts.FFprobe != "" {
		p := &prober{st: l.scanner.st, ffprobe: l.opts.FFprobe, workers: max(runtime.NumCPU()/2, 1), log: l.log}
		wg.Go(func() { p.run(ctx, wakeProbe) })
	}

	pending := map[string]time.Time{}
	retries := map[string]retry{}
	doScan := func(full bool, scopes []string) Result {
		start := time.Now()
		res, err := l.scanner.Scan(ctx, scopes...)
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
			r := retries[p]
			r.attempt++
			if r.attempt > l.opts.MaxRetries {
				l.log.Warn("library: file kept changing; leaving it for the next reconcile", "path", p)
				delete(retries, p)
				continue
			}
			r.due = time.Now().Add(l.opts.RetryBackoff << (r.attempt - 1))
			retries[p] = r
		}
		if res.Changed() {
			l.emit(Changed{Added: res.Added, Updated: res.Updated, Removed: res.Removed})
		}
		if res.NeedsProbe > 0 {
			signal(wakeProbe)
		}
		return res
	}

	doScan(true, l.opts.Roots)
	close(l.ready)
	signal(wakeProbe)

	tick := time.NewTicker(max(l.opts.Debounce/4, 10*time.Millisecond))
	defer tick.Stop()
	reconcile := time.NewTicker(l.opts.ReconcileInterval)
	defer reconcile.Stop()
	for {
		select {
		case <-ctx.Done():
			return nil
		case p := <-events:
			pending[p] = time.Now()
		case <-resync:
			clear(pending)
			doScan(true, l.opts.Roots)
		case <-reconcile.C:
			doScan(true, l.opts.Roots)
		case now := <-tick.C:
			var due []string
			for p, at := range pending {
				if now.Sub(at) >= l.opts.Debounce {
					due = append(due, p)
					delete(pending, p)
				}
			}
			for p, r := range retries {
				if _, waiting := pending[p]; !waiting && !now.Before(r.due) {
					due = append(due, p)
				}
			}
			if len(due) == 0 {
				continue
			}
			res := doScan(false, due)
			for _, p := range due {
				if !slices.Contains(res.Retry, p) {
					delete(retries, p)
				}
			}
		}
	}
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
