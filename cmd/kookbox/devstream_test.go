package main

import (
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"
	"testing/fstest"

	"github.com/jpmarr/kookbox/internal/mixer"
)

func TestStreamRoutes(t *testing.T) {
	mux := newMux(fstest.MapFS{"index.html": {Data: []byte("shell")}}, "dev")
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
	t.Setenv("KOOKBOX_CROSSFADE", "soon")
	if _, err := startDevStream(t.Context(), discard(), streams); err == nil {
		t.Fatal("bad crossfade: want error")
	}
}
