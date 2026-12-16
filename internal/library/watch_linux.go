package library

import (
	"context"
	"errors"
	"io/fs"
	"log/slog"
	"path/filepath"
	"slices"
	"time"

	"github.com/fsnotify/fsnotify"
)

const rootCheckInterval = time.Minute

func defaultWatcher(_ time.Duration, log *slog.Logger) watcher {
	return inotifyWatcher{log: log, rootCheck: rootCheckInterval}
}

type inotifyWatcher struct {
	log       *slog.Logger
	rootCheck time.Duration
}

func (w inotifyWatcher) watch(ctx context.Context, roots []string, notify func(string), resync, ready func()) error {
	fw, err := fsnotify.NewBufferedWatcher(4096)
	if err != nil {
		return err
	}
	defer fw.Close()
	rootOf := func(path string) string { return rootFor(roots, path) }
	addTree := func(dir string) {
		root := rootOf(dir)
		_ = filepath.WalkDir(dir, func(path string, d fs.DirEntry, err error) error {
			if err != nil || !d.IsDir() {
				return nil
			}
			if hidden(root, path) {
				return fs.SkipDir
			}
			if err := fw.Add(path); err != nil {
				w.log.Warn("library: watch failed; relying on periodic reconcile", "dir", path, "err", err)
				resync()
			}
			return nil
		})
	}
	watchRoots := func() bool {
		list := fw.WatchList()
		added := false
		for _, r := range roots {
			if !slices.Contains(list, r) && isDir(r) {
				addTree(r)
				added = true
			}
		}
		return added
	}
	watchRoots()
	ready()

	check := time.NewTicker(w.rootCheck)
	defer check.Stop()
	for {
		select {
		case <-ctx.Done():
			return nil
		case <-check.C:
			if watchRoots() {
				resync()
			}
		case ev, ok := <-fw.Events:
			if !ok {
				return nil
			}
			root := rootOf(ev.Name)
			if root == "" || hidden(root, ev.Name) {
				continue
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
