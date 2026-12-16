package library

import (
	"context"
	"errors"
	"io/fs"
	"log/slog"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/fsnotify/fsnotify"
)

func defaultWatcher(_ time.Duration, log *slog.Logger) watcher {
	return inotifyWatcher{log: log}
}

type inotifyWatcher struct {
	log *slog.Logger
}

func (w inotifyWatcher) watch(ctx context.Context, roots []string, notify func(string), resync, ready func()) error {
	fw, err := fsnotify.NewBufferedWatcher(4096)
	if err != nil {
		return err
	}
	defer fw.Close()
	addTree := func(dir string) {
		_ = filepath.WalkDir(dir, func(path string, d fs.DirEntry, err error) error {
			if err != nil || !d.IsDir() {
				return nil
			}
			if path != dir && strings.HasPrefix(d.Name(), ".") {
				return fs.SkipDir
			}
			if err := fw.Add(path); err != nil {
				w.log.Warn("library: watch failed; relying on periodic reconcile", "dir", path, "err", err)
				resync()
			}
			return nil
		})
	}
	for _, r := range roots {
		addTree(r)
	}
	ready()
	for {
		select {
		case <-ctx.Done():
			return nil
		case ev, ok := <-fw.Events:
			if !ok {
				return nil
			}
			if ev.Has(fsnotify.Create) && isDir(ev.Name) {
				addTree(ev.Name)
			}
			notify(ev.Name)
		case err, ok := <-fw.Errors:
			if !ok {
				return nil
			}
			if errors.Is(err, fsnotify.ErrEventOverflow) {
				w.log.Warn("library: watch events overflowed; reconciling")
			} else {
				w.log.Warn("library: watch error", "err", err)
			}
			resync()
		}
	}
}

func isDir(path string) bool {
	info, err := os.Stat(path)
	return err == nil && info.IsDir()
}
