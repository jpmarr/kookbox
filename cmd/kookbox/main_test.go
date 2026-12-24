package main

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"
	"testing/fstest"
	"time"

	"github.com/coder/websocket"
	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/protocol"
)

func TestHealthz(t *testing.T) {
	mux, _ := newMux(fstest.MapFS{}, "v1.2.3", options{})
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
	mux, _ := newMux(fstest.MapFS{"index.html": {Data: []byte("shell")}}, "dev", options{})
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
	mux, gw := newMux(fstest.MapFS{}, "dev", options{})
	go func() { done <- serve(ctx, discard(), mux, gw.Shutdown, ln) }()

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

func wsURL(srv *httptest.Server, query string) string {
	return "ws" + strings.TrimPrefix(srv.URL, "http") + "/ws" + query
}

func dialWS(t *testing.T, url string) (*websocket.Conn, int, error) {
	t.Helper()
	conn, resp, err := websocket.Dial(t.Context(), url, nil)
	status := 0
	if resp != nil {
		status = resp.StatusCode
		if resp.Body != nil {
			_ = resp.Body.Close()
		}
	}
	if conn != nil {
		t.Cleanup(func() { _ = conn.CloseNow() })
	}
	return conn, status, err
}

func TestWebSocketRequiresAuth(t *testing.T) {
	mux, _ := newMux(fstest.MapFS{}, "dev", options{})
	srv := httptest.NewServer(mux)
	defer srv.Close()

	_, status, err := dialWS(t, wsURL(srv, "?dev_name=bot"))
	if err == nil || status != http.StatusUnauthorized {
		t.Fatalf("err=%v status=%d", err, status)
	}
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/api/dev/session", strings.NewReader("name=x")))
	if rec.Code != http.StatusNotFound {
		t.Errorf("dev session route without dev auth: %d", rec.Code)
	}
}

func TestDevAuthJoinsUnknownRoom(t *testing.T) {
	_, svc := testAuth(t, true)
	mux, gw := newMux(fstest.MapFS{}, "dev", options{devAuth: true, auth: svc})
	srv := httptest.NewServer(mux)
	defer srv.Close()
	defer func() { _ = gw.Shutdown(context.Background()) }()

	conn, _, err := dialWS(t, wsURL(srv, "?dev_name=bot"))
	if err != nil {
		t.Fatal(err)
	}
	data, _ := proto.Marshal(&kookboxv1.Envelope{Protocol: protocol.Version, Body: &kookboxv1.Envelope_Command{Command: &kookboxv1.Command{
		Id: "1", Kind: &kookboxv1.Command_JoinRoom{JoinRoom: &kookboxv1.JoinRoom{RoomId: "main"}},
	}}})
	if err := conn.Write(t.Context(), websocket.MessageBinary, data); err != nil {
		t.Fatal(err)
	}
	_, data, err = conn.Read(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	var env kookboxv1.Envelope
	if err := proto.Unmarshal(data, &env); err != nil {
		t.Fatal(err)
	}
	if env.GetResult().GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
		t.Errorf("result %v", env.GetResult())
	}
	if err := conn.Close(websocket.StatusNormalClosure, ""); err != nil {
		t.Errorf("close: %v", err)
	}

	rec := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodPost, "/api/dev/session", strings.NewReader(`{"name":"Jim"}`))
	req.Header.Set("Content-Type", "application/json")
	mux.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK || len(rec.Result().Cookies()) != 1 {
		t.Errorf("dev session: %d %v", rec.Code, rec.Result().Cookies())
	}
}

func TestDevProxyOption(t *testing.T) {
	upstream := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		_, _ = w.Write([]byte("flutter"))
	}))
	defer upstream.Close()
	target, _ := url.Parse(upstream.URL)
	mux, _ := newMux(fstest.MapFS{}, "dev", options{devProxy: target})

	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/", nil))
	if rec.Body.String() != "flutter" {
		t.Errorf("body %q", rec.Body.String())
	}
	health := httptest.NewRecorder()
	mux.ServeHTTP(health, httptest.NewRequest(http.MethodGet, "/healthz", nil))
	if health.Code != http.StatusOK {
		t.Errorf("healthz %d", health.Code)
	}
}

func TestOptionsFromEnv(t *testing.T) {
	t.Setenv("KOOKBOX_PUBLIC_URL", "")
	t.Setenv("KOOKBOX_JOIN_URL", "")
	t.Setenv("KOOKBOX_BOOTSTRAP", "")
	t.Setenv("KOOKBOX_DEV_AUTH", "1")
	t.Setenv("KOOKBOX_DEV_PROXY", "http://localhost:5050")
	t.Setenv("KOOKBOX_ALLOWED_ORIGINS", "https://box.example.ts.net")
	t.Setenv("KOOKBOX_TRUSTED_PROXIES", "127.0.0.1")
	t.Setenv("KOOKBOX_NAME_SERVICE", "off")
	t.Setenv("KOOKBOX_HTTPS_ADDR", "")
	t.Setenv("KOOKBOX_LAN_IP", "")
	t.Setenv("KOOKBOX_LAN_URL", "")
	opts, err := optionsFromEnv(":9090")
	if err != nil || !opts.devAuth || opts.devProxy.Host != "localhost:5050" || len(opts.allowedOrigins) != 1 ||
		opts.publicURL != "http://localhost:9090" || len(opts.trustedProxies) != 1 || opts.port != "9090" ||
		opts.nameService != "" || opts.httpsAddr != ":8443" {
		t.Fatalf("opts=%+v err=%v", opts, err)
	}
	t.Setenv("KOOKBOX_NAME_SERVICE", "https://names.example")
	if opts, _ := optionsFromEnv(":9090"); opts.nameService != "https://names.example" {
		t.Errorf("name service %q", opts.nameService)
	}
	t.Setenv("KOOKBOX_NAME_SERVICE", "")
	if opts, _ := optionsFromEnv(":9090"); opts.nameService != "https://api.kookbox.direct" {
		t.Errorf("default name service %q", opts.nameService)
	}
	for _, c := range []struct{ addr, env, val string }{
		{"127.0.0.1:9090", "", ""},
		{":8443", "", ""},
		{":9090", "KOOKBOX_PUBLIC_URL", "https://box.example.ts.net"},
		{":9090", "KOOKBOX_JOIN_URL", "https://box.example.ts.net"},
	} {
		if c.env != "" {
			t.Setenv(c.env, c.val)
		}
		if opts, _ := optionsFromEnv(c.addr); opts.nameService != "" {
			t.Errorf("%s %s=%s: name service on by default", c.addr, c.env, c.val)
		}
		if c.env != "" {
			t.Setenv(c.env, "")
		}
	}
	t.Setenv("KOOKBOX_LAN_IP", "192.168.1.20")
	if opts, _ := optionsFromEnv(":9090"); opts.join() != "http://192.168.1.20:9090" {
		t.Errorf("join %q", opts.join())
	}
	if opts, _ := optionsFromEnv("127.0.0.1:9090"); opts.join() != "http://localhost:9090" || opts.nameLANIP == nil {
		t.Errorf("loopback bind: join %q", opts.join())
	} else if ip, _ := opts.nameLANIP(); ip.String() != "192.168.1.20" {
		t.Errorf("https name LAN IP %v", ip)
	}
	t.Setenv("KOOKBOX_LAN_IP", "")
	t.Setenv("KOOKBOX_PUBLIC_URL", "https://box.example.ts.net")
	if opts, _ := optionsFromEnv(":9090"); opts.publicURL != "https://box.example.ts.net" || opts.join() != opts.publicURL {
		t.Errorf("public url %q join url %q", opts.publicURL, opts.joinURL)
	}
	t.Setenv("KOOKBOX_PUBLIC_URL", "")
	t.Setenv("KOOKBOX_JOIN_URL", "https://box.example.ts.net")
	if opts, _ := optionsFromEnv(":9090"); opts.publicURL != "http://localhost:9090" || opts.join() != "https://box.example.ts.net" {
		t.Errorf("public url %q join url %q", opts.publicURL, opts.joinURL)
	}
	t.Setenv("KOOKBOX_JOIN_URL", "https://box.example/?source=qr")
	if _, err := optionsFromEnv(":9090"); err == nil {
		t.Error("join URL with a query accepted")
	}
	t.Setenv("KOOKBOX_JOIN_URL", "")
	for key, bad := range map[string]string{
		"KOOKBOX_DEV_PROXY":       "localhost:5050",
		"KOOKBOX_ALLOWED_ORIGINS": "not an origin",
		"KOOKBOX_PUBLIC_URL":      "box.example",
		"KOOKBOX_JOIN_URL":        "ftp://box.example",
		"KOOKBOX_TRUSTED_PROXIES": "nope",
		"KOOKBOX_NAME_SERVICE":    "http://names.example",
		"KOOKBOX_LAN_IP":          "8.8.8.8",
		"KOOKBOX_LAN_URL":         "https://box.example",
	} {
		t.Run(key, func(t *testing.T) {
			t.Setenv(key, bad)
			if _, err := optionsFromEnv(":9090"); err == nil {
				t.Errorf("bad %s accepted", key)
			}
		})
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

func TestIsLocalhost(t *testing.T) {
	for raw, want := range map[string]bool{
		"http://localhost:8080": true, "http://LOCALHOST": true, "http://127.0.0.2:8080": true, "http://[::1]:8080": true,
		"https://box.example.ts.net": false, "http://192.168.1.156:8080": false,
	} {
		if got := isLocalhost(raw); got != want {
			t.Errorf("isLocalhost(%q) = %v", raw, got)
		}
	}
}

func TestIsOrigin(t *testing.T) {
	for raw, want := range map[string]bool{
		"https://box.example": true, "https://box.example/": true, "http://localhost:8080": true,
		"https://box.example/kook": false, "https://box.example/?a=1": false, "https://box.example/?": false,
		"https://box.example/#x": false, "https://box.example#": false, "https://u@box.example": false,
		"ftp://box.example": false, "https://:443": false, "box.example": false,
	} {
		if got := isOrigin(raw); got != want {
			t.Errorf("isOrigin(%q) = %v", raw, got)
		}
	}
}

func TestOwnerLinks(t *testing.T) {
	split := options{publicURL: "http://localhost:8080", joinURL: "https://box.example.ts.net/"}
	if scan, here := ownerLinks(split, "/join#t=a"); scan != "https://box.example.ts.net/join#t=a" || here != "http://localhost:8080/join#t=a" {
		t.Errorf("split hosts: %q %q", scan, here)
	}
	same := options{publicURL: "https://box.example.ts.net", joinURL: "https://box.example.ts.net"}
	if scan, here := ownerLinks(same, "/join#t=a"); scan != "https://box.example.ts.net/join#t=a" || here != "" {
		t.Errorf("one host: %q %q", scan, here)
	}
	var out strings.Builder
	printLink(&out, split, "/join#t=a")
	if !strings.Contains(out.String(), "or on this computer: http://localhost:8080/join#t=a") {
		t.Errorf("printed %q", out.String())
	}
}
