package main

import (
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestProfileMux(t *testing.T) {
	srv := httptest.NewServer(profileMux())
	defer srv.Close()
	for path, want := range map[string]string{
		"/debug/pprof/goroutine?debug=1": "goroutine profile: total ",
		"/debug/pprof/goroutine?debug=2": "goroutine 1 [",
		"/debug/pprof/heap?debug=1&gc=1": "# HeapInuse = ",
		"/debug/pprof/profile?seconds=1": "404 page not found",
		"/debug/pprof/cmdline":           "404 page not found",
	} {
		resp, err := http.Get(srv.URL + path)
		if err != nil {
			t.Fatal(err)
		}
		body, _ := io.ReadAll(resp.Body)
		_ = resp.Body.Close()
		if !strings.Contains(string(body), want) {
			t.Errorf("%s: %d %.80q, want %q", path, resp.StatusCode, body, want)
		}
	}
}
