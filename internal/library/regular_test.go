//go:build unix

package library

import (
	"errors"
	"os"
	"path/filepath"
	"syscall"
	"testing"
	"time"
)

func TestOpenRegular(t *testing.T) {
	dir := t.TempDir()
	file := filepath.Join(dir, "cover.jpg")
	if err := os.WriteFile(file, []byte("x"), 0o600); err != nil {
		t.Fatal(err)
	}
	f, err := OpenRegular(file)
	if err != nil {
		t.Fatal(err)
	}
	f.Close()
	fifo := filepath.Join(dir, "fifo.jpg")
	if err := syscall.Mkfifo(fifo, 0o600); err != nil {
		t.Skip(err)
	}
	done := make(chan error, 1)
	go func() {
		_, err := OpenRegular(fifo)
		done <- err
	}()
	select {
	case err := <-done:
		if !errors.Is(err, os.ErrNotExist) {
			t.Fatalf("fifo: %v", err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("opening a FIFO blocked")
	}
	if _, err := OpenRegular(dir); !errors.Is(err, os.ErrNotExist) {
		t.Fatalf("directory: %v", err)
	}
}

func TestOpenRegularRefusesSymlinks(t *testing.T) {
	dir := t.TempDir()
	private := filepath.Join(t.TempDir(), "private.jpg")
	if err := os.WriteFile(private, []byte("x"), 0o600); err != nil {
		t.Fatal(err)
	}
	link := filepath.Join(dir, "cover.jpg")
	if err := os.Symlink(private, link); err != nil {
		t.Fatal(err)
	}
	if _, err := OpenRegular(link); !errors.Is(err, os.ErrNotExist) {
		t.Fatalf("symlink: %v", err)
	}
	if got, err := findSidecar(dir); err != nil || got != "" {
		t.Fatalf("sidecar via symlink: %q, %v", got, err)
	}
}
