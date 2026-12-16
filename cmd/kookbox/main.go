// Command kookbox runs the kookbox server.
package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io/fs"
	"log/slog"
	"net"
	"net/http"
	"net/url"
	"os"
	"os/signal"
	"path/filepath"
	"sync/atomic"
	"syscall"
	"time"

	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/mixer"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/source/local"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/web"
)

var version = "dev"

func main() {
	logger := slog.New(slog.NewTextHandler(os.Stderr, nil))
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	err := run(ctx, logger, envOr("KOOKBOX_ADDR", ":8080"), envOr("KOOKBOX_DATA", "data"))
	stop()
	if err != nil {
		logger.Error("kookbox stopped", "err", err)
		os.Exit(1)
	}
}

func run(ctx context.Context, logger *slog.Logger, addr, dataDir string) (err error) {
	opts, err := optionsFromEnv()
	if err != nil {
		return err
	}
	st, err := store.Open(ctx, filepath.Join(dataDir, "kookbox.db"))
	if err != nil {
		if ctx.Err() != nil {
			return nil
		}
		return err
	}
	defer func() { err = errors.Join(err, st.Close()) }()
	logger.Info("database ready", "dir", dataDir, "schema", st.SchemaVersion)

	files := web.Dist()
	if opts.devProxy == nil && !web.HasClient(files) {
		logger.Warn("web client not embedded; run make build")
	}
	var perms rules.Permissions = rules.Listener{}
	if opts.devAuth {
		logger.Warn("dev auth enabled: anyone can sign in with any name and has every permission")
		perms = rules.Everything{}
	}

	var rooms atomic.Pointer[room.Registry]
	stopLibrary, err := startLibrary(ctx, logger, st, func() {
		if r := rooms.Load(); r != nil {
			r.LibraryChanged()
		}
	})
	if err != nil {
		return err
	}
	defer stopLibrary()

	streams := mixer.NewStreams()
	context.AfterFunc(ctx, streams.Close)
	reg, stopRooms, err := startRooms(ctx, logger, st, streams, perms)
	if err != nil {
		return err
	}
	defer stopRooms()
	rooms.Store(reg)
	reg.LibraryChanged()
	opts.hub = reg
	opts.searcher = sourceSearcher{src: local.New(st, "")}

	ln, err := net.Listen("tcp", addr)
	if err != nil {
		return err
	}
	mux, gw := newMux(files, version, opts)
	streams.Register(mux)
	return serve(ctx, logger, ln, mux, gw.Shutdown)
}

func serve(ctx context.Context, logger *slog.Logger, ln net.Listener, handler http.Handler, onShutdown func(context.Context) error) error {
	srv := &http.Server{
		Handler:           handler,
		ReadHeaderTimeout: 10 * time.Second,
	}

	errc := make(chan error, 1)
	go func() { errc <- srv.Serve(ln) }()
	logger.Info("kookbox listening", "addr", ln.Addr().String(), "version", version)

	select {
	case err := <-errc:
		return err
	case <-ctx.Done():
	}

	shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	hookErr := make(chan error, 1)
	go func() { hookErr <- onShutdown(shutdownCtx) }()
	if err := errors.Join(srv.Shutdown(shutdownCtx), <-hookErr); err != nil {
		return err
	}
	if err := <-errc; !errors.Is(err, http.ErrServerClosed) {
		return err
	}
	return nil
}

type options struct {
	hub            gateway.Hub
	searcher       gateway.Searcher
	devAuth        bool
	devProxy       *url.URL
	allowedOrigins []string
	secureCookies  bool
}

func optionsFromEnv() (options, error) {
	opts := options{
		devAuth:       os.Getenv("KOOKBOX_DEV_AUTH") == "1",
		secureCookies: os.Getenv("KOOKBOX_SECURE_COOKIES") == "1",
	}
	if raw := os.Getenv("KOOKBOX_DEV_PROXY"); raw != "" {
		u, err := url.Parse(raw)
		if err != nil || (u.Scheme != "http" && u.Scheme != "https") || u.Host == "" {
			return opts, fmt.Errorf("KOOKBOX_DEV_PROXY: want http(s)://host:port, got %q", raw)
		}
		opts.devProxy = u
	}
	origins, err := gateway.ParseOrigins(os.Getenv("KOOKBOX_ALLOWED_ORIGINS"))
	if err != nil {
		return opts, fmt.Errorf("KOOKBOX_ALLOWED_ORIGINS: %w", err)
	}
	opts.allowedOrigins = origins
	return opts, nil
}

func newMux(files fs.FS, version string, opts options) (*http.ServeMux, *gateway.Gateway) {
	var authn gateway.Authenticator = auth.Deny{}
	mux := http.NewServeMux()
	if opts.devAuth {
		dev := auth.NewDev(opts.secureCookies)
		authn = dev
		mux.Handle("/api/dev/session", dev.Handler())
	}
	var hub gateway.Hub = gateway.NoRooms{}
	if opts.hub != nil {
		hub = opts.hub
	}
	gw := gateway.New(gateway.Config{
		Hub:            hub,
		Searcher:       opts.searcher,
		Auth:           authn,
		AllowedOrigins: opts.allowedOrigins,
	})
	mux.Handle("GET /ws", gw)
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("Cache-Control", "no-store")
		_ = json.NewEncoder(w).Encode(map[string]string{"status": "ok", "version": version})
	})
	if opts.devProxy != nil {
		mux.Handle("/", web.NewDevProxy(opts.devProxy))
	} else {
		mux.Handle("/", web.NewHandler(files))
	}
	return mux, gw
}

func envOr(key, fallback string) string {
	if v, ok := os.LookupEnv(key); ok && v != "" {
		return v
	}
	return fallback
}
