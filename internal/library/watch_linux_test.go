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
		_ = inotifyWatcher{log: quiet, rootCheck: time.Hour}.watch(ctx, []string{root}, func(p string) { seen <- p }, func() {}, func() { close(ready) })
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

func TestInotifyWatcherRewatchesReturningRootAndSkipsHidden(t *testing.T) {
	root := filepath.Join(t.TempDir(), "music")
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	seen := make(chan string, 64)
	resynced := make(chan struct{}, 8)
	ready := make(chan struct{})
	go func() {
		_ = inotifyWatcher{log: quiet, rootCheck: 20 * time.Millisecond}.watch(ctx, []string{root},
			func(p string) { seen <- p }, func() { resynced <- struct{}{} }, func() { close(ready) })
	}()
	<-ready

	if err := os.MkdirAll(filepath.Join(root, ".hidden"), 0o755); err != nil {
		t.Fatal(err)
	}
	select {
	case <-resynced:
	case <-time.After(5 * time.Second):
		t.Fatal("no resync after the root appeared")
	}
	time.Sleep(50 * time.Millisecond)
	if err := os.WriteFile(filepath.Join(root, ".hidden", "a.mp3"), []byte("x"), 0o644); err != nil {
		t.Fatal(err)
	}
	visible := filepath.Join(root, "b.mp3")
	if err := os.WriteFile(visible, []byte("x"), 0o644); err != nil {
		t.Fatal(err)
	}
	deadline := time.After(5 * time.Second)
	for {
		select {
		case p := <-seen:
			if hidden(root, p) {
				t.Fatalf("hidden path reported: %s", p)
			}
			if p == visible {
				return
			}
		case <-deadline:
			t.Fatal("no event for a file in the returned root")
		}
	}
}
