package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net"
	"net/http"
	"runtime"
	"runtime/pprof"
	"time"
)

var profiles = []string{"goroutine", "heap"}

func profileMux() *http.ServeMux {
	mux := http.NewServeMux()
	for _, name := range profiles {
		mux.HandleFunc("GET /debug/pprof/"+name, func(w http.ResponseWriter, r *http.Request) {
			if r.URL.Query().Get("gc") == "1" && name == "heap" {
				runtime.GC()
			}
			w.Header().Set("Content-Type", "text/plain; charset=utf-8")
			debug := 1
			if r.URL.Query().Get("debug") == "2" && name == "goroutine" {
				debug = 2
			}
			_ = pprof.Lookup(name).WriteTo(w, debug)
		})
	}
	return mux
}

// servePprof serves the goroutine and heap profiles, as text, on their own unauthenticated listener until ctx ends.
func servePprof(ctx context.Context, logger *slog.Logger, addr string) (stop func(), err error) {
	ln, err := net.Listen("tcp", addr)
	if err != nil {
		return nil, fmt.Errorf("KOOKBOX_PPROF_ADDR: %w", err)
	}
	srv := &http.Server{Handler: profileMux(), ReadHeaderTimeout: 10 * time.Second}
	done := make(chan struct{})
	go func() {
		defer close(done)
		if err := srv.Serve(ln); !errors.Is(err, http.ErrServerClosed) {
			logger.Error("profile listener stopped", "err", err)
		}
	}()
	logger.Warn("profiles listening without authentication; keep this address private", "addr", ln.Addr().String())
	stopCtx, cancel := context.WithCancel(ctx)
	go func() {
		<-stopCtx.Done()
		shutdown, cancelShutdown := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancelShutdown()
		_ = srv.Shutdown(shutdown)
	}()
	return func() { cancel(); <-done }, nil
}
