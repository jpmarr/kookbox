package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strconv"
	"time"

	"github.com/jpmarr/kookbox/internal/rules"
)

const backupLayout = "20060102-150405"

var backupName = regexp.MustCompile(`^kookbox-\d{8}-\d{6}\.db$`)

type backupConfig struct {
	enabled      bool
	dir          string
	hour, minute int
	keep         int
	loc          *time.Location
}

func backupFromEnv(e env, dataDir string) (backupConfig, error) {
	cfg := backupConfig{enabled: e.get("KOOKBOX_BACKUP") != "0", dir: e.get("KOOKBOX_BACKUP_DIR"), hour: 3, minute: 30, keep: 7, loc: time.Local}
	if cfg.dir == "" {
		cfg.dir = filepath.Join(dataDir, "backups")
	}
	if at := e.get("KOOKBOX_BACKUP_AT"); at != "" {
		t, err := time.Parse("15:04", at)
		if err != nil {
			return cfg, fmt.Errorf("KOOKBOX_BACKUP_AT: want HH:MM, got %q", at)
		}
		cfg.hour, cfg.minute = t.Hour(), t.Minute()
	}
	if raw := e.get("KOOKBOX_BACKUP_KEEP"); raw != "" {
		n, err := strconv.Atoi(raw)
		if err != nil || n < 1 {
			return cfg, fmt.Errorf("KOOKBOX_BACKUP_KEEP: want a whole number of at least 1, got %q", raw)
		}
		cfg.keep = n
	}
	return cfg, nil
}

func (c backupConfig) next(now time.Time) time.Time {
	local := now.In(c.loc)
	t := rules.At(local.Year(), local.Month(), local.Day(), c.hour, c.minute, c.loc)
	for !t.After(now) {
		local = local.AddDate(0, 0, 1)
		t = rules.At(local.Year(), local.Month(), local.Day(), c.hour, c.minute, c.loc)
	}
	return t
}

func backupPath(dir string, at time.Time, loc *time.Location) string {
	return filepath.Join(dir, "kookbox-"+at.In(loc).Format(backupLayout)+".db")
}

type backupper interface {
	Backup(ctx context.Context, dest string) error
}

type backupScheduler struct {
	cfg   backupConfig
	st    backupper
	log   *slog.Logger
	now   func() time.Time
	after func(time.Duration) <-chan time.Time
}

func (b *backupScheduler) run(ctx context.Context) {
	for {
		at := b.cfg.next(b.now())
		select {
		case <-ctx.Done():
			return
		case <-b.after(at.Sub(b.now())):
		}
		_ = b.once(ctx)
	}
}

func (b *backupScheduler) once(ctx context.Context) error {
	start := b.now()
	dest := backupPath(b.cfg.dir, start, b.cfg.loc)
	if err := b.st.Backup(ctx, dest); err != nil {
		backupFailures.Inc()
		b.log.Error("database backup failed", "dest", dest, "err", err)
		return err
	}
	backupLastSuccess.Set(float64(b.now().Unix()))
	attrs := []any{"dest", dest, "took", b.now().Sub(start).Round(time.Millisecond)}
	if fi, err := os.Stat(dest); err == nil {
		attrs = append(attrs, "bytes", fi.Size())
	}
	b.log.Info("database backed up", attrs...)
	if err := pruneBackups(b.cfg.dir, b.cfg.keep); err != nil {
		b.log.Warn("pruning old backups failed", "dir", b.cfg.dir, "err", err)
	}
	return nil
}

// pruneBackups keeps the newest keep backups. Names sort chronologically, and other files are left alone.
func pruneBackups(dir string, keep int) error {
	entries, err := os.ReadDir(dir)
	if err != nil {
		return err
	}
	var names []string
	for _, e := range entries {
		if e.Type().IsRegular() && backupName.MatchString(e.Name()) {
			names = append(names, e.Name())
		}
	}
	slices.Sort(names)
	var errs []error
	for _, name := range names[:max(0, len(names)-keep)] {
		if err := os.Remove(filepath.Join(dir, name)); err != nil {
			errs = append(errs, err)
		}
	}
	return errors.Join(errs...)
}
