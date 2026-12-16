package library

import (
	"context"
	"io/fs"
	"path/filepath"
	"strings"
	"time"
)

// watcher reports changed paths under roots until ctx ends. It calls ready once it is observing, and resync when
// events were lost and a full reconcile is needed.
type watcher interface {
	watch(ctx context.Context, roots []string, notify func(path string), resync, ready func()) error
}

// pollWatcher diffs periodic stat walks. It is used where per-directory kernel watches are unavailable or costly.
type pollWatcher struct {
	interval time.Duration
}

func (p pollWatcher) watch(ctx context.Context, roots []string, notify func(string), _, ready func()) error {
	prev := snapshot(roots)
	ready()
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
			if d.IsDir() || !isAudio(path) && !imageExts[strings.ToLower(filepath.Ext(path))] {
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
