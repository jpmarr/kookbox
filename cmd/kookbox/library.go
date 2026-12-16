package main

import (
	"context"
	"log/slog"
	"os"
	"os/exec"
	"path/filepath"

	"github.com/jpmarr/kookbox/internal/library"
	"github.com/jpmarr/kookbox/internal/store"
)

// startLibrary scans and watches the KOOKBOX_MUSIC roots in the background. The returned stop waits for it to finish.
func startLibrary(ctx context.Context, logger *slog.Logger, st *store.Store) (stop func(), err error) {
	roots := filepath.SplitList(os.Getenv("KOOKBOX_MUSIC"))
	if len(roots) == 0 {
		logger.Info("no music library configured; set KOOKBOX_MUSIC to scan local files")
		return func() {}, nil
	}
	if lookBinary(logger, "KOOKBOX_FFMPEG", "ffmpeg") == "" {
		logger.Warn("ffmpeg not found; local tracks cannot be played until it is installed or KOOKBOX_FFMPEG is set")
	}
	ffprobe := lookBinary(logger, "KOOKBOX_FFPROBE", "ffprobe")
	if ffprobe == "" {
		logger.Warn("ffprobe not found; m4a/ogg/opus durations will stay unknown")
	}
	lib, err := library.New(st, library.Options{Roots: roots, FFprobe: ffprobe, Logger: logger})
	if err != nil {
		return nil, err
	}
	ctx, cancel := context.WithCancel(ctx)
	done := make(chan struct{})
	go func() {
		defer close(done)
		if err := lib.Run(ctx); err != nil {
			logger.Error("library stopped", "err", err)
		}
	}()
	logger.Info("music library watching", "roots", roots)
	return func() {
		cancel()
		<-done
	}, nil
}

func lookBinary(logger *slog.Logger, env, name string) string {
	path, err := exec.LookPath(envOr(env, name))
	if err != nil {
		logger.Debug("binary lookup failed", "name", name, "err", err)
		return ""
	}
	return path
}
