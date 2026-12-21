package web

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"testing/fstest"
)

const shellHTML = "<!DOCTYPE html><title>kookbox</title>"

func builtClient() fstest.MapFS {
	return fstest.MapFS{
		"index.html":              {Data: []byte(shellHTML)},
		"flutter_bootstrap.js":    {Data: []byte("// bootstrap")},
		"main.dart.a1b2c3d4.wasm": {Data: []byte("\x00asm")},
		"main.dart.a1b2c3d4.mjs":  {Data: []byte("export {}")},
		"favicon.png":             {Data: []byte("png")},
		"assets/fonts/x.otf":      {Data: []byte("font")},
		"canvaskit/skwasm.wasm":   {Data: []byte("\x00asm")},
		"NOTICES.add4568b":        {Data: []byte("notices")},
	}
}

func get(t *testing.T, h http.Handler, method, target string) *httptest.ResponseRecorder {
	t.Helper()
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(method, target, nil))
	return rec
}

func TestHandler(t *testing.T) {
	h := NewHandler(builtClient())

	tests := []struct {
		name        string
		method      string
		target      string
		status      int
		contentType string
		cache       string
		body        string
	}{
		{name: "root serves shell", target: "/", status: 200, contentType: "text/html; charset=utf-8", cache: "no-cache", body: shellHTML},
		{name: "index.html served without redirect", target: "/index.html", status: 200, cache: "no-cache", body: shellHTML},
		{name: "spa route falls back to shell", target: "/display", status: 200, cache: "no-cache", body: shellHTML},
		{name: "nested spa route falls back to shell", target: "/room/abc", status: 200, cache: "no-cache", body: shellHTML},
		{name: "bootstrap is not cached", target: "/flutter_bootstrap.js", status: 200, contentType: "text/javascript; charset=utf-8", cache: "no-cache"},
		{name: "wasm mime type", target: "/main.dart.a1b2c3d4.wasm", status: 200, contentType: "application/wasm", cache: cacheImmutable},
		{name: "mjs mime type", target: "/main.dart.a1b2c3d4.mjs", status: 200, contentType: "text/javascript; charset=utf-8"},
		{name: "nested asset", target: "/assets/fonts/x.otf", status: 200, cache: cacheShort},
		{name: "unhashed canvaskit is not immutable", target: "/canvaskit/skwasm.wasm", status: 200, contentType: "application/wasm", cache: cacheShort},
		{name: "hashed file without extension is immutable", target: "/NOTICES.add4568b", status: 200, cache: cacheImmutable},
		{name: "unhashed asset is short-lived", target: "/favicon.png", status: 200, cache: cacheShort},
		{name: "missing asset is 404", target: "/missing.js", status: 404},
		{name: "websocket path is not the shell", target: "/ws", status: 404},
		{name: "api path is not the shell", target: "/api/rooms", status: 404},
		{name: "stream path is not the shell", target: "/rooms/1/stream.mp3", status: 404},
		{name: "head allowed", method: http.MethodHead, target: "/", status: 200},
		{name: "post rejected", method: http.MethodPost, target: "/", status: 405},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			method := tc.method
			if method == "" {
				method = http.MethodGet
			}
			rec := get(t, h, method, tc.target)

			if rec.Code != tc.status {
				t.Fatalf("status = %d, want %d", rec.Code, tc.status)
			}
			if got := rec.Header().Get("Cross-Origin-Opener-Policy"); got != "same-origin" {
				t.Errorf("COOP = %q", got)
			}
			if got := rec.Header().Get("Cross-Origin-Embedder-Policy"); got != "require-corp" {
				t.Errorf("COEP = %q", got)
			}
			if tc.contentType != "" && rec.Header().Get("Content-Type") != tc.contentType {
				t.Errorf("Content-Type = %q, want %q", rec.Header().Get("Content-Type"), tc.contentType)
			}
			if tc.cache != "" && rec.Header().Get("Cache-Control") != tc.cache {
				t.Errorf("Cache-Control = %q, want %q", rec.Header().Get("Cache-Control"), tc.cache)
			}
			if tc.body != "" && rec.Body.String() != tc.body {
				t.Errorf("body = %q, want %q", rec.Body.String(), tc.body)
			}
		})
	}
}

func TestHandlerWithoutClient(t *testing.T) {
	h := NewHandler(fstest.MapFS{".keep": {}})

	for _, target := range []string{"/", "/display"} {
		rec := get(t, h, http.MethodGet, target)
		if rec.Code != http.StatusServiceUnavailable {
			t.Fatalf("%s: status = %d, want 503", target, rec.Code)
		}
		if !strings.Contains(rec.Body.String(), "make build") {
			t.Errorf("%s: body = %q", target, rec.Body.String())
		}
	}
}

func TestHasClient(t *testing.T) {
	if !HasClient(builtClient()) {
		t.Error("built client not detected")
	}
	if HasClient(fstest.MapFS{".keep": {}}) {
		t.Error("empty dist reported as a client")
	}
}

func TestBuildID(t *testing.T) {
	for _, tc := range []struct {
		files fstest.MapFS
		want  string
	}{
		{fstest.MapFS{"build-id": {Data: []byte("20261221120000\n")}}, "20261221120000"},
		{fstest.MapFS{".keep": {}}, ""},
	} {
		if got := BuildID(tc.files); got != tc.want {
			t.Errorf("BuildID = %q, want %q", got, tc.want)
		}
	}
}

func TestDistIsRooted(t *testing.T) {
	if _, err := Dist().Open(".keep"); err != nil {
		t.Fatalf("Dist() is not rooted at dist/: %v", err)
	}
}
