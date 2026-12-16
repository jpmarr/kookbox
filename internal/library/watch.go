package library

import (
	"context"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"time"
)

// watcher reports changed paths under roots until ctx ends. resync asks for a full reconcile when events were lost.
type watcher interface {
	watch(ctx context.Context, roots []string, notify func(path string), resync func()) error
}

// pollWatcher diffs periodic stat walks. It is used where per-directory kernel watches are unavailable or costly.
type pollWatcher struct {
	interval time.Duration
}

func (p pollWatcher) watch(ctx context.Context, roots []string, notify func(string), _ func()) error {
	prev := snapshot(roots)
	t := time.NewTicker(p.interval)
	defer t.Stop()
	for {
		select {
		case <-ctx.Done():
			return nil
		case <-t.C:
		}
		next := snapshot(roots)
		for path, st := range next {
			if old, ok := prev[path]; !ok || old != st {
				notify(path)
			}
		}
		for path := range prev {
			if _, ok := next[path]; !ok {
				notify(path)
			}
		}
		prev = next
	}
}

func snapshot(roots []string) map[string]fileStat {
	out := map[string]fileStat{}
	for _, root := range roots {
		_ = filepath.WalkDir(root, func(path string, d fs.DirEntry, err error) error {
			if err != nil {
				return nil
			}
			if path != root && strings.HasPrefix(d.Name(), ".") {
				if d.IsDir() {
					return fs.SkipDir
				}
				return nil
			}
			if d.IsDir() || !(isAudio(path) || imageExts[strings.ToLower(filepath.Ext(path))]) {
				return nil
			}
			if info, err := d.Info(); err == nil {
				out[path] = statOf(info)
			}
			return nil
		})
	}
	return out
}

func isDir(path string) bool {
	info, err := os.Stat(path)
	return err == nil && info.IsDir()
}
