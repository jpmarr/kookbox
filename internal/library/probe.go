package library

import (
	"context"
	"log/slog"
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
)

// prober fills in durations the native header readers could not, using ffprobe.
type prober struct {
	st       *store.Store
	ffprobe  string
	workers  int
	log      *slog.Logger
	attempts map[string]int
}

func (p *prober) run(ctx context.Context, wake <-chan struct{}) {
	if p.attempts == nil {
		p.attempts = map[string]int{}
	}
	for {
		progressed, err := p.drainOnce(ctx)
		if err != nil && ctx.Err() == nil {
			p.log.Warn("library: probe queue", "err", err)
		}
		if progressed {
			continue
		}
		select {
		case <-ctx.Done():
			return
		case <-wake:
		}
	}
}

func (p *prober) drainOnce(ctx context.Context) (bool, error) {
	rows, err := p.st.ListProbeQueue(ctx, probeBatch)
	if err != nil || len(rows) == 0 {
		return false, err
	}
	type outcome struct {
		row db.ListProbeQueueRow
		d   time.Duration
		err error
	}
	jobs := make(chan db.ListProbeQueueRow)
	results := make(chan outcome, len(rows))
	for range max(p.workers, 1) {
		go func() {
			for r := range jobs {
				d, err := p.probe(ctx, r.Path)
				results <- outcome{r, d, err}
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
	var done []outcome
	for range rows {
		select {
		case o := <-results:
			done = append(done, o)
		case <-ctx.Done():
			return false, ctx.Err()
		}
	}
	err = p.st.InTx(ctx, func(q *db.Queries) error {
		for _, o := range done {
			key := db.ClearNeedsProbeParams{Path: o.row.Path, Size: o.row.Size, MtimeNs: o.row.MtimeNs}
			if o.err != nil {
				p.attempts[o.row.Path]++
				if p.attempts[o.row.Path] < probeAttempts {
					continue
				}
				p.log.Warn("library: ffprobe failed; duration unknown", "path", o.row.Path, "err", o.err)
			} else if _, err := q.SetProbedDuration(ctx, db.SetProbedDurationParams{
				DurationMs: o.d.Milliseconds(), Path: o.row.Path, Size: o.row.Size, MtimeNs: o.row.MtimeNs,
			}); err != nil {
				return err
			}
			delete(p.attempts, o.row.Path)
			if err := q.ClearNeedsProbe(ctx, key); err != nil {
				return err
			}
		}
		return nil
	})
	return err == nil, err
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
