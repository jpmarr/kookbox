package library

import (
	"context"
	"log/slog"
	"os"
	"os/exec"
	"strconv"
	"strings"
	"time"

	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

const (
	probeBatch    = 64
	probeAttempts = 3
	probeTimeout  = 30 * time.Second
	probeRevisit  = 10 * time.Minute
)

type prober struct {
	st        *store.Store
	ffprobe   string
	workers   int
	log       *slog.Logger
	onUpdated func(n int)
	attempts  map[string]int
}

func (p *prober) run(ctx context.Context, wake <-chan struct{}) {
	p.attempts = map[string]int{}
	after := ""
	for {
		last, err := p.drainOnce(ctx, after)
		if err != nil && ctx.Err() == nil {
			p.log.Warn("library: probe queue", "err", err)
		}
		if last != "" && err == nil {
			after = last
			continue
		}
		after = ""
		select {
		case <-ctx.Done():
			return
		case <-wake:
		case <-time.After(probeRevisit):
		}
	}
}

type probeOutcome struct {
	row     db.ListProbeQueueRow
	d       time.Duration
	err     error
	missing bool
}

// drainOnce probes one page of the queue after the given path and returns the last path seen ("" at the end).
func (p *prober) drainOnce(ctx context.Context, after string) (string, error) {
	rows, err := p.st.ListProbeQueue(ctx, db.ListProbeQueueParams{After: after, Lim: probeBatch})
	if err != nil || len(rows) == 0 {
		return "", err
	}
	done, err := p.probeAll(ctx, rows)
	if err != nil {
		return "", err
	}
	updated := 0
	err = p.st.InTx(ctx, func(q *db.Queries) error {
		for _, o := range done {
			if o.missing {
				continue
			}
			if o.err != nil {
				p.attempts[o.row.Path]++
				if p.attempts[o.row.Path] < probeAttempts {
					continue
				}
				p.log.Warn("library: ffprobe failed; duration unknown", "path", o.row.Path, "err", o.err)
			} else {
				n, err := q.SetProbedDuration(ctx, db.SetProbedDurationParams{
					DurationMs: o.d.Milliseconds(), Path: o.row.Path, Size: o.row.Size, MtimeNs: o.row.MtimeNs,
				})
				if err != nil {
					return err
				}
				updated += int(n)
			}
			delete(p.attempts, o.row.Path)
			if err := q.ClearNeedsProbe(ctx, db.ClearNeedsProbeParams{Path: o.row.Path, Size: o.row.Size, MtimeNs: o.row.MtimeNs}); err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
		return "", err
	}
	if updated > 0 && p.onUpdated != nil {
		p.onUpdated(updated)
	}
	return rows[len(rows)-1].Path, nil
}

func (p *prober) probeAll(ctx context.Context, rows []db.ListProbeQueueRow) ([]probeOutcome, error) {
	jobs := make(chan db.ListProbeQueueRow)
	results := make(chan probeOutcome, len(rows))
	for range max(p.workers, 1) {
		go func() {
			for r := range jobs {
				if !readable(r.Path) {
					results <- probeOutcome{row: r, missing: true}
					continue
				}
				d, err := p.probe(ctx, r.Path)
				results <- probeOutcome{row: r, d: d, err: err}
			}
		}()
	}
	go func() {
		defer close(jobs)
		for _, r := range rows {
			select {
			case jobs <- r:
			case <-ctx.Done():
				return
			}
		}
	}()
	done := make([]probeOutcome, 0, len(rows))
	for range rows {
		select {
		case o := <-results:
			done = append(done, o)
		case <-ctx.Done():
			return nil, ctx.Err()
		}
	}
	return done, nil
}

func (p *prober) probe(ctx context.Context, path string) (time.Duration, error) {
	ctx, cancel := context.WithTimeout(ctx, probeTimeout)
	defer cancel()
	out, err := exec.CommandContext(ctx, p.ffprobe, "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", "file:"+path).Output()
	if err != nil {
		return 0, err
	}
	secs, err := strconv.ParseFloat(strings.TrimSpace(string(out)), 64)
	if err != nil {
		return 0, err
	}
	return time.Duration(secs * float64(time.Second)), nil
}

func readable(path string) bool {
	if info, err := os.Stat(path); err != nil || !info.Mode().IsRegular() {
		return false
	}
	f, err := openNonblocking(path)
	if err != nil {
		return false
	}
	defer f.Close()
	info, err := f.Stat()
	return err == nil && info.Mode().IsRegular()
}
