package library

import (
	"context"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestInotifyWatcherFollowsNewDirectories(t *testing.T) {
	root := t.TempDir()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	seen := make(chan string, 64)
	ready := make(chan struct{})
	go func() {
		_ = inotifyWatcher{log: quiet}.watch(ctx, []string{root}, func(p string) { seen <- p }, func() {}, func() { close(ready) })
	}()
	<-ready

	dir := filepath.Join(root, "New", "Album")
	if err := os.MkdirAll(dir, 0o755); err != nil {
		t.Fatal(err)
	}
	time.Sleep(100 * time.Millisecond)
	file := filepath.Join(dir, "01.mp3")
	if err := os.WriteFile(file, []byte("x"), 0o644); err != nil {
		t.Fatal(err)
	}
	deadline := time.After(5 * time.Second)
	for {
		select {
		case p := <-seen:
			if p == file {
				return
			}
		case <-deadline:
			t.Fatal("no event for a file in a newly created directory")
		}
	}
}
