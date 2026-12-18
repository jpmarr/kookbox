package main

import (
	"context"
	"database/sql"
	"errors"
	"log/slog"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/spotify"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

const (
	artBatch      = 20
	artRetry      = 6 * time.Hour
	artGap        = time.Second
	artBackoff    = 5 * time.Minute
	artTimeout    = 10 * time.Second
	artHarvestCap = 200
)

type artFiller struct {
	st *store.Store
	// source returns the source to resolve a track queued in roomID with, or nil if the room may not use it.
	source func(ctx context.Context, roomID int64, id string) source.MusicSource
	notify func()
	log    *slog.Logger
	now    func() time.Time
	sleep  func(context.Context, time.Duration) error
	later  func(time.Duration, func())

	wakeCh chan struct{}
	mu     sync.Mutex
	found  []source.Track
	tried  map[int64]time.Time
	next   time.Time
	timed  bool
}

func newArtFiller(st *store.Store, lookup func(ctx context.Context, roomID int64, id string) source.MusicSource, logger *slog.Logger) *artFiller {
	return &artFiller{st: st, source: lookup, notify: func() {}, log: logger, now: time.Now, sleep: sleepCtx,
		later: func(d time.Duration, f func()) { time.AfterFunc(d, f) }, wakeCh: make(chan struct{}, 1), tried: map[int64]time.Time{}}
}

func (f *artFiller) wake() {
	select {
	case f.wakeCh <- struct{}{}:
	default:
	}
}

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
		if f.store(ctx) {
			f.notify()
		}
		f.fill(ctx)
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

func (f *artFiller) fill(ctx context.Context) {
	rows, err := db.New(f.st.DB).ListQueuedTracksMissingArt(ctx)
	if err != nil {
		f.log.Warn("list tracks missing artwork", "err", err)
		return
	}
	f.forget()
	done := map[int64]bool{}
	budget := artBatch
	for _, row := range rows {
		if budget == 0 || ctx.Err() != nil {
			return
		}
		if done[row.ID] || f.recentlyTried(row.ID) {
			continue
		}
		src := f.source(ctx, row.RoomID, row.Source)
		if src == nil {
			continue
		}
		if !f.await(ctx) {
			return
		}
		done[row.ID] = true
		budget--
		f.mu.Lock()
		f.tried[row.ID] = f.now()
		f.mu.Unlock()
		art, err := f.resolve(ctx, src, row)
		f.pause(err)
		switch {
		case errors.Is(err, source.ErrNotFound):
			continue
		case err != nil:
			f.log.Info("artwork lookup paused", "source", row.Source, "err", err)
			return
		case !art.Valid:
			continue
		}
		n, err := db.New(f.st.DB).SetTrackArt(ctx, db.SetTrackArtParams{ArtRef: art, ID: row.ID})
		if err != nil {
			f.log.Warn("store artwork", "track", row.ID, "err", err)
			return
		}
		if n > 0 {
			f.notify()
		}
	}
}

// await waits out the gap between lookups; after a source error it schedules a later wake instead of blocking.
func (f *artFiller) await(ctx context.Context) bool {
	f.mu.Lock()
	wait := f.next.Sub(f.now())
	if wait > artGap {
		if !f.timed {
			f.timed = true
			f.later(wait, func() {
				f.mu.Lock()
				f.timed = false
				f.mu.Unlock()
				f.wake()
			})
		}
		f.mu.Unlock()
		return false
	}
	f.mu.Unlock()
	return wait <= 0 || f.sleep(ctx, wait) == nil
}

func (f *artFiller) pause(err error) {
	wait := artGap
	var apiErr *spotify.APIError
	switch {
	case errors.As(err, &apiErr):
		wait = max(artBackoff, apiErr.RetryAfter)
	case err != nil && !errors.Is(err, source.ErrNotFound):
		wait = artBackoff
	}
	f.mu.Lock()
	f.next = f.now().Add(wait)
	f.mu.Unlock()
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
