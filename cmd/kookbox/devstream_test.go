package main

import (
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"testing"
	"testing/fstest"
	"time"

	"github.com/jpmarr/kookbox/internal/mixer"
)

func TestStreamRoutes(t *testing.T) {
	mux, _ := newMux(fstest.MapFS{"index.html": {Data: []byte("shell")}}, "dev", options{})
	mixer.NewStreams().Register(mux)
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/rooms/nope/stream.mp3", nil))
	if rec.Code != http.StatusNotFound {
		t.Fatalf("unknown room stream = %d", rec.Code)
	}
}

func TestDevStreamConfig(t *testing.T) {
	streams := mixer.NewStreams()
	t.Setenv("KOOKBOX_DEV_STREAM", "")
	stop, err := startDevStream(t.Context(), discard(), streams)
	if err != nil {
		t.Fatal(err)
	}
	stop()

	empty := t.TempDir()
	t.Setenv("KOOKBOX_DEV_STREAM", empty)
	if _, err := startDevStream(t.Context(), discard(), streams); err == nil {
		t.Fatal("empty dir: want error")
	}
	if err := os.WriteFile(filepath.Join(empty, "a.mp3"), nil, 0o600); err != nil {
		t.Fatal(err)
	}
	for _, v := range []string{"soon", "-1s", "1h"} {
		t.Setenv("KOOKBOX_CROSSFADE", v)
		if _, err := startDevStream(t.Context(), discard(), streams); err == nil {
			t.Fatalf("crossfade %q: want error", v)
		}
	}
	t.Setenv("KOOKBOX_CROSSFADE", "1s")
	t.Setenv("KOOKBOX_FFMPEG", filepath.Join(empty, "no-ffmpeg"))
	if _, err := startDevStream(t.Context(), discard(), streams); err == nil {
		t.Fatal("missing ffmpeg: want error")
	}
}

func TestRunWithDevStreamReturnsOnListenError(t *testing.T) {
	if _, err := exec.LookPath("ffmpeg"); err != nil {
		t.Skip("ffmpeg not installed")
	}
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = ln.Close() }()
	dir := t.TempDir()
	if err := os.WriteFile(filepath.Join(dir, "a.mp3"), nil, 0o600); err != nil {
		t.Fatal(err)
	}
	t.Setenv("KOOKBOX_DEV_STREAM", dir)
	done := make(chan error, 1)
	go func() { done <- run(t.Context(), discard(), ln.Addr().String(), t.TempDir()) }()
	select {
	case err := <-done:
		if err == nil {
			t.Fatal("want listen error")
		}
	case <-time.After(10 * time.Second):
		t.Fatal("run did not return after a listen error")
	}
}
