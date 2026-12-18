package main

import (
	"context"
	"database/sql"
	"errors"
	"log/slog"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

const (
	artBatch      = 20
	artRetry      = 6 * time.Hour
	artGap        = time.Second
	artTimeout    = 10 * time.Second
	artHarvestCap = 200
)

// artFiller stores artwork for remote tracks that were added without it: from live search results for free,
// and by resolving queued tracks one at a time, spaced out to spare the sources' quotas.
type artFiller struct {
	st     *store.Store
	source func(id string) source.MusicSource
	notify func()
	log    *slog.Logger
	now    func() time.Time
	sleep  func(context.Context, time.Duration) error

	wakeCh chan struct{}
	mu     sync.Mutex
	found  []source.Track
	tried  map[int64]time.Time
}

func newArtFiller(st *store.Store, lookup func(id string) source.MusicSource, logger *slog.Logger) *artFiller {
	return &artFiller{st: st, source: lookup, notify: func() {}, log: logger, now: time.Now, sleep: sleepCtx,
		wakeCh: make(chan struct{}, 1), tried: map[int64]time.Time{}}
}

func (f *artFiller) wake() {
	select {
	case f.wakeCh <- struct{}{}:
	default:
	}
}

// harvest queues the artwork carried by search results for tracks already in the library.
func (f *artFiller) harvest(tracks []source.Track) {
	f.mu.Lock()
	for _, t := range tracks {
		if artRef(t).Valid && len(f.found) < artHarvestCap {
			f.found = append(f.found, t)
		}
	}
	f.mu.Unlock()
	f.wake()
}

func (f *artFiller) run(ctx context.Context) {
	f.wake()
	for {
		select {
		case <-ctx.Done():
			return
		case <-f.wakeCh:
		}
		changed := f.store(ctx)
		if f.fill(ctx) {
			changed = true
		}
		if changed {
			f.notify()
		}
	}
}

func (f *artFiller) store(ctx context.Context) bool {
	f.mu.Lock()
	found := f.found
	f.found = nil
	f.mu.Unlock()
	if len(found) == 0 {
		return false
	}
	var n int64
	err := f.st.InTx(ctx, func(q *db.Queries) error {
		for _, t := range found {
			rows, err := q.SetTrackArtByRef(ctx, db.SetTrackArtByRefParams{ArtRef: artRef(t), Source: t.Ref.Source, SourceRef: t.Ref.ID})
			if err != nil {
				return err
			}
			n += rows
		}
		return nil
	})
	if err != nil {
		f.log.Warn("store harvested artwork", "err", err)
	}
	return err == nil && n > 0
}

func (f *artFiller) fill(ctx context.Context) (changed bool) {
	rows, err := db.New(f.st.DB).ListQueuedTracksMissingArt(ctx, artBatch)
	if err != nil {
		f.log.Warn("list tracks missing artwork", "err", err)
		return false
	}
	f.forget()
	called := false
	for _, row := range rows {
		src := f.source(row.Source)
		if src == nil || f.recentlyTried(row.ID) {
			continue
		}
		if called {
			if f.sleep(ctx, artGap) != nil {
				return changed
			}
		}
		called = true
		f.mu.Lock()
		f.tried[row.ID] = f.now()
		f.mu.Unlock()
		art, err := f.resolve(ctx, src, row)
		switch {
		case errors.Is(err, source.ErrNotFound):
			continue
		case err != nil:
			f.log.Info("artwork lookup paused", "source", row.Source, "err", err)
			return changed
		case !art.Valid:
			continue
		}
		n, err := db.New(f.st.DB).SetTrackArt(ctx, db.SetTrackArtParams{ArtRef: art, ID: row.ID})
		if err != nil {
			f.log.Warn("store artwork", "track", row.ID, "err", err)
			return changed
		}
		changed = changed || n > 0
	}
	return changed
}

func (f *artFiller) resolve(ctx context.Context, src source.MusicSource, row db.ListQueuedTracksMissingArtRow) (sql.NullString, error) {
	ctx, cancel := context.WithTimeout(ctx, artTimeout)
	defer cancel()
	t, err := src.Resolve(ctx, source.TrackRef{Source: row.Source, ID: row.SourceRef})
	if err != nil {
		return sql.NullString{}, err
	}
	return artRef(t), nil
}

func (f *artFiller) recentlyTried(id int64) bool {
	f.mu.Lock()
	defer f.mu.Unlock()
	at, ok := f.tried[id]
	return ok && f.now().Sub(at) < artRetry
}

func (f *artFiller) forget() {
	f.mu.Lock()
	defer f.mu.Unlock()
	for id, at := range f.tried {
		if f.now().Sub(at) >= artRetry {
			delete(f.tried, id)
		}
	}
}

func sleepCtx(ctx context.Context, d time.Duration) error {
	t := time.NewTimer(d)
	defer t.Stop()
	select {
	case <-ctx.Done():
		return ctx.Err()
	case <-t.C:
		return nil
	}
}
