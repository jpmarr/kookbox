package main

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"net"
	"net/http"
	"net/http/httptest"
	"testing"
	"testing/fstest"
	"time"
)

func TestHealthz(t *testing.T) {
	mux := newMux(fstest.MapFS{}, "v1.2.3")
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/healthz", nil))

	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d", rec.Code)
	}
	var body map[string]string
	if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil {
		t.Fatal(err)
	}
	if body["status"] != "ok" || body["version"] != "v1.2.3" {
		t.Errorf("body = %v", body)
	}
}

func TestMuxServesClient(t *testing.T) {
	mux := newMux(fstest.MapFS{"index.html": {Data: []byte("shell")}}, "dev")
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/", nil))

	if rec.Code != http.StatusOK || rec.Body.String() != "shell" {
		t.Fatalf("status = %d, body = %q", rec.Code, rec.Body.String())
	}
}

func TestServeShutsDownOnCancel(t *testing.T) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	done := make(chan error, 1)
	go func() { done <- serve(ctx, discard(), ln, newMux(fstest.MapFS{}, "dev")) }()

	waitHealthy(t, "http://"+ln.Addr().String()+"/healthz", done)
	cancel()

	select {
	case err := <-done:
		if err != nil {
			t.Fatalf("serve returned %v", err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("serve did not stop after cancel")
	}
}

func TestRunCancelledDuringStartupIsClean(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if err := run(ctx, discard(), "127.0.0.1:0", t.TempDir()); err != nil {
		t.Fatalf("run returned %v", err)
	}
}

func discard() *slog.Logger { return slog.New(slog.NewTextHandler(io.Discard, nil)) }

func waitHealthy(t *testing.T, url string, done <-chan error) {
	t.Helper()
	client := &http.Client{Timeout: time.Second}
	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		select {
		case err := <-done:
			t.Fatalf("server exited before serving: %v", err)
		default:
		}
		resp, err := client.Get(url)
		if err == nil {
			_ = resp.Body.Close()
			if resp.StatusCode == http.StatusOK {
				return
			}
		}
		time.Sleep(10 * time.Millisecond)
	}
	t.Fatal("server did not become healthy")
}

func TestEnvOr(t *testing.T) {
	t.Setenv("KOOKBOX_TEST_ADDR", "")
	if got := envOr("KOOKBOX_TEST_ADDR", ":8080"); got != ":8080" {
		t.Errorf("empty env: got %q", got)
	}
	t.Setenv("KOOKBOX_TEST_ADDR", ":9000")
	if got := envOr("KOOKBOX_TEST_ADDR", ":8080"); got != ":9000" {
		t.Errorf("set env: got %q", got)
	}
}
