package web

import (
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"
	"testing/fstest"

	"github.com/coder/websocket"
)

const wasmBody = "\x00asm-identity-bytes"

func compressedClient() fstest.MapFS {
	return fstest.MapFS{
		"index.html":                 {Data: []byte(shellHTML)},
		"index.html.br":              {Data: []byte("br-shell")},
		"index.html.gz":              {Data: []byte("gz-shell")},
		"main.dart.a1b2c3d4.wasm":    {Data: []byte(wasmBody)},
		"main.dart.a1b2c3d4.wasm.br": {Data: []byte("br-wasm")},
		"main.dart.a1b2c3d4.wasm.gz": {Data: []byte("gz-wasm")},
		"only-gzip.js":               {Data: []byte("plain js")},
		"only-gzip.js.gz":            {Data: []byte("gz-js")},
		"favicon.png":                {Data: []byte("png")},
	}
}

func request(h http.Handler, method, target string, header http.Header) *httptest.ResponseRecorder {
	req := httptest.NewRequest(method, target, nil)
	for k, v := range header {
		req.Header[k] = v
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func TestNegotiation(t *testing.T) {
	h := NewHandler(compressedClient())
	const wasm = "/main.dart.a1b2c3d4.wasm"

	for _, tc := range []struct {
		accept   string
		target   string
		status   int
		encoding string
		body     string
	}{
		{"", wasm, 200, "", wasmBody},
		{"br", wasm, 200, "br", "br-wasm"},
		{"gzip, deflate, br, zstd", wasm, 200, "br", "br-wasm"},
		{"gzip", wasm, 200, "gzip", "gz-wasm"},
		{"x-gzip", wasm, 200, "gzip", "gz-wasm"},
		{"br;q=0.2, gzip;q=1", wasm, 200, "gzip", "gz-wasm"},
		{"br;q=0, gzip;q=0", wasm, 200, "", wasmBody},
		{"identity", wasm, 200, "", wasmBody},
		{"*", wasm, 200, "br", "br-wasm"},
		{"*;q=0", wasm, 406, "", ""},
		{"*;q=0, identity", wasm, 200, "", wasmBody},
		{"identity;q=0", wasm, 406, "", ""},
		{"identity;q=0, gzip", wasm, 200, "gzip", "gz-wasm"},
		{"identity;q=0, br;q=0, gzip;q=0", wasm, 406, "", ""},
		{"identity;q=0", "/favicon.png", 406, "", ""},
		{"br", "/only-gzip.js", 200, "", "plain js"},
		{"br, gzip", "/only-gzip.js", 200, "gzip", "gz-js"},
		{"br", "/display", 200, "br", "br-shell"},
		{"br;q=bogus, gzip", wasm, 200, "gzip", "gz-wasm"},
	} {
		rec := request(h, http.MethodGet, tc.target, http.Header{"Accept-Encoding": {tc.accept}})
		name := tc.target + " [" + tc.accept + "]"
		if rec.Code != tc.status {
			t.Errorf("%s: status %d, want %d", name, rec.Code, tc.status)
			continue
		}
		if tc.status != 200 {
			continue
		}
		if got := rec.Header().Get("Content-Encoding"); got != tc.encoding {
			t.Errorf("%s: encoding %q, want %q", name, got, tc.encoding)
		}
		if rec.Body.String() != tc.body {
			t.Errorf("%s: body %q, want %q", name, rec.Body.String(), tc.body)
		}
	}
}

func TestEncodedResponseHeaders(t *testing.T) {
	h := NewHandler(compressedClient())

	rec := request(h, http.MethodGet, "/main.dart.a1b2c3d4.wasm", http.Header{"Accept-Encoding": {"br"}})
	want := map[string]string{
		"Content-Type":     "application/wasm",
		"Content-Encoding": "br",
		"Content-Length":   "7",
		"Accept-Ranges":    "none",
		"Vary":             "Accept-Encoding",
		"Cache-Control":    cacheImmutable,
	}
	for k, v := range want {
		if got := rec.Header().Get(k); got != v {
			t.Errorf("%s = %q, want %q", k, got, v)
		}
	}

	shell := request(h, http.MethodGet, "/", http.Header{"Accept-Encoding": {"gzip"}})
	if shell.Header().Get("Cache-Control") != "no-cache" || shell.Header().Get("Content-Type") != "text/html; charset=utf-8" {
		t.Errorf("shell headers %v", shell.Header())
	}

	identity := request(h, http.MethodGet, "/main.dart.a1b2c3d4.wasm", nil)
	if identity.Header().Get("Vary") != "Accept-Encoding" {
		t.Error("identity response missing Vary")
	}
	if plain := request(h, http.MethodGet, "/favicon.png", nil); plain.Header().Get("Vary") != "" {
		t.Error("Vary set on a file without variants")
	}

	head := request(h, http.MethodHead, "/main.dart.a1b2c3d4.wasm", http.Header{"Accept-Encoding": {"br"}})
	if head.Code != 200 || head.Body.Len() != 0 || head.Header().Get("Content-Length") != "7" {
		t.Errorf("HEAD: %d %q %v", head.Code, head.Body.String(), head.Header())
	}

	for _, path := range []string{"/main.dart.a1b2c3d4.wasm.br", "/index.html.gz"} {
		if rec := request(h, http.MethodGet, path, nil); rec.Code != 404 {
			t.Errorf("%s: status %d", path, rec.Code)
		}
	}
}

func TestETags(t *testing.T) {
	h := NewHandler(compressedClient())
	const wasm = "/main.dart.a1b2c3d4.wasm"
	tags := map[string]string{}
	for _, enc := range []string{"", "br", "gzip"} {
		rec := request(h, http.MethodGet, wasm, http.Header{"Accept-Encoding": {enc}})
		tag := rec.Header().Get("ETag")
		if !strings.HasPrefix(tag, `"`) || !strings.HasSuffix(tag, `"`) {
			t.Fatalf("%q: etag %q", enc, tag)
		}
		tags[enc] = tag
		again := request(h, http.MethodGet, wasm, http.Header{"Accept-Encoding": {enc}})
		if again.Header().Get("ETag") != tag {
			t.Errorf("%q: etag not stable", enc)
		}
	}
	if tags[""] == tags["br"] || tags["br"] == tags["gzip"] {
		t.Fatalf("variant etags collide: %v", tags)
	}

	for enc, tag := range tags {
		rec := request(h, http.MethodGet, wasm, http.Header{"Accept-Encoding": {enc}, "If-None-Match": {tag}})
		if rec.Code != http.StatusNotModified {
			t.Errorf("%q: If-None-Match status %d", enc, rec.Code)
		}
		if rec.Header().Get("Vary") != "Accept-Encoding" {
			t.Errorf("%q: 304 without Vary", enc)
		}
	}
	if rec := request(h, http.MethodGet, wasm, http.Header{"Accept-Encoding": {"br"}, "If-Match": {`"stale"`}}); rec.Code != http.StatusPreconditionFailed {
		t.Errorf("stale If-Match on encoded: %d", rec.Code)
	}
	if rec := request(h, http.MethodGet, wasm, http.Header{"Accept-Encoding": {"br"}, "If-Match": {tags["br"]}}); rec.Code != http.StatusOK {
		t.Errorf("matching If-Match on encoded: %d", rec.Code)
	}
	if rec := request(h, http.MethodGet, wasm, http.Header{"Accept-Encoding": {"br"}, "If-Match": {`"stale"`, tags["br"]}}); rec.Code != http.StatusOK {
		t.Errorf("If-Match across fields: %d", rec.Code)
	}
	stale := request(h, http.MethodGet, wasm, http.Header{"Accept-Encoding": {"br"}, "If-Match": {`"old,*,tag"`}})
	if stale.Code != http.StatusPreconditionFailed || stale.Header().Get("Cache-Control") != "no-store" {
		t.Errorf("quoted comma If-Match: %d %q", stale.Code, stale.Header().Get("Cache-Control"))
	}
	if rec := request(h, http.MethodGet, wasm, http.Header{"Accept-Encoding": {"br"}, "If-Match": {"W/" + tags["br"]}}); rec.Code != http.StatusPreconditionFailed {
		t.Errorf("weak If-Match: %d", rec.Code)
	}
	if rec := request(h, http.MethodGet, wasm, http.Header{"Accept-Encoding": {"br"}, "If-Match": {"*"}}); rec.Code != http.StatusOK {
		t.Errorf("wildcard If-Match: %d", rec.Code)
	}
	cross := request(h, http.MethodGet, wasm, http.Header{"Accept-Encoding": {"br"}, "If-None-Match": {tags["gzip"]}})
	if cross.Code != 200 {
		t.Errorf("cross-variant etag matched: %d", cross.Code)
	}
	weak := request(h, http.MethodGet, wasm, http.Header{"Accept-Encoding": {"br"}, "If-None-Match": {`"x", W/` + tags["br"]}})
	if weak.Code != http.StatusNotModified {
		t.Errorf("weak list match: %d", weak.Code)
	}

	shell := request(h, http.MethodGet, "/", nil)
	if shell.Header().Get("ETag") == "" {
		t.Error("shell has no etag")
	}
}

func TestRanges(t *testing.T) {
	h := NewHandler(compressedClient())
	const wasm = "/main.dart.a1b2c3d4.wasm"

	encoded := request(h, http.MethodGet, wasm, http.Header{"Accept-Encoding": {"br"}, "Range": {"bytes=0-1"}})
	if encoded.Code != 200 || encoded.Body.String() != "br-wasm" {
		t.Errorf("encoded range: %d %q", encoded.Code, encoded.Body.String())
	}

	partial := request(h, http.MethodGet, wasm, http.Header{"Range": {"bytes=0-3"}})
	if partial.Code != http.StatusPartialContent || partial.Body.String() != wasmBody[:4] {
		t.Errorf("identity range: %d %q", partial.Code, partial.Body.String())
	}
	if partial.Header().Get("Accept-Ranges") != "bytes" {
		t.Errorf("identity Accept-Ranges %q", partial.Header().Get("Accept-Ranges"))
	}

	unsatisfiable := request(h, http.MethodGet, wasm, http.Header{"Range": {"bytes=999-"}})
	if unsatisfiable.Code != http.StatusRequestedRangeNotSatisfiable {
		t.Errorf("unsatisfiable range: %d", unsatisfiable.Code)
	}

	tag := request(h, http.MethodGet, wasm, nil).Header().Get("ETag")
	stale := request(h, http.MethodGet, wasm, http.Header{"Range": {"bytes=0-3"}, "If-Range": {`"stale"`}})
	fresh := request(h, http.MethodGet, wasm, http.Header{"Range": {"bytes=0-3"}, "If-Range": {tag}})
	if stale.Code != 200 || fresh.Code != http.StatusPartialContent {
		t.Errorf("If-Range: stale %d, fresh %d", stale.Code, fresh.Code)
	}
}

func TestDevProxy(t *testing.T) {
	var seen *http.Request
	upstream := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/debug-ws" {
			c, err := websocket.Accept(w, r, &websocket.AcceptOptions{InsecureSkipVerify: true})
			if err == nil {
				_ = c.Write(r.Context(), websocket.MessageText, []byte("hello"))
				_ = c.Close(websocket.StatusNormalClosure, "")
			}
			return
		}
		seen = r.Clone(r.Context())
		seen.Host = r.Host
		w.Header().Set("Set-Cookie", "upstream=1")
		w.Header().Set("Cross-Origin-Embedder-Policy", "unsafe-none")
		_, _ = w.Write([]byte("from flutter " + r.URL.Path))
	}))
	defer upstream.Close()
	target, _ := url.Parse(upstream.URL)
	proxy := httptest.NewServer(NewDevProxy(target))
	defer proxy.Close()

	req, _ := http.NewRequest(http.MethodGet, proxy.URL+"/main.dart.js", nil)
	req.Header.Set("Cookie", "kookbox_dev=secret")
	req.Header.Set("Authorization", "Bearer secret")
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("status %d", resp.StatusCode)
	}
	if seen.Host != strings.TrimPrefix(proxy.URL, "http://") || seen.Header.Get("X-Forwarded-Host") == "" {
		t.Errorf("public host not preserved: Host=%q X-Forwarded-Host=%q", seen.Host, seen.Header.Get("X-Forwarded-Host"))
	}
	if seen.Header.Get("Cookie") != "" || seen.Header.Get("Authorization") != "" {
		t.Errorf("credentials forwarded: %v", seen.Header)
	}
	if resp.Header.Get("Set-Cookie") != "" {
		t.Error("upstream Set-Cookie passed through")
	}
	if got := resp.Header.Values("Cross-Origin-Embedder-Policy"); len(got) != 1 || got[0] != "require-corp" {
		t.Errorf("COEP %v", got)
	}
	if resp.Header.Get("Cross-Origin-Opener-Policy") != "same-origin" {
		t.Error("COOP missing")
	}

	seen = nil
	for _, path := range []string{"/rooms/1/stream.mp3", "/debug/rooms/x", "/api/dev/session", "/art/1", "/ws"} {
		resp, err := http.Get(proxy.URL + path)
		if err != nil {
			t.Fatal(err)
		}
		_ = resp.Body.Close()
		if resp.StatusCode != http.StatusNotFound || seen != nil {
			t.Errorf("%s: status %d, reached upstream %v", path, resp.StatusCode, seen != nil)
		}
	}

	ctx := t.Context()
	conn, resp, err := websocket.Dial(ctx, "ws"+strings.TrimPrefix(proxy.URL, "http")+"/debug-ws", nil)
	if resp != nil && resp.Body != nil {
		_ = resp.Body.Close()
	}
	if err != nil {
		t.Fatalf("upgrade through proxy: %v", err)
	}
	defer func() { _ = conn.CloseNow() }()
	if _, msg, err := conn.Read(ctx); err != nil || string(msg) != "hello" {
		t.Errorf("proxied websocket: %q %v", msg, err)
	}
}
