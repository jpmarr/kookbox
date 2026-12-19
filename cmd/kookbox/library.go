package main

import (
	"context"
	"log/slog"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/library"
	"github.com/jpmarr/kookbox/internal/store"
)

const (
	pruneTimeout = 30 * time.Second
	musicEnv     = "KOOKBOX_MUSIC"
)

func musicRoots() []string {
	var roots []string
	for _, r := range filepath.SplitList(os.Getenv(musicEnv)) {
		if strings.TrimSpace(r) != "" {
			roots = append(roots, r)
		}
	}
	return roots
}

func startLibrary(ctx context.Context, logger *slog.Logger, st *store.Store, onChange func(), onAdded func(library.Additions)) (stop func(), err error) {
	roots := musicRoots()
	if len(roots) == 0 {
		logger.Info("no music library configured; set KOOKBOX_MUSIC to scan local files")
		return func() {}, forgetLocalFiles(ctx, logger, st, onChange)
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
	var wg sync.WaitGroup
	pruned := make(chan bool, 1)
	wg.Go(func() {
		pruned <- lib.Prune(ctx)
		if err := lib.Run(ctx); err != nil {
			logger.Error("library stopped", "err", err)
		}
	})
	wg.Go(func() {
		for {
			select {
			case <-ctx.Done():
				return
			case <-lib.Changes():
				if onChange != nil {
					onChange()
				}
			case a := <-lib.Additions():
				if onAdded != nil {
					onAdded(a)
				}
			}
		}
	})
	logger.Info("music library watching", "roots", roots)
	select {
	case ok := <-pruned:
		if !ok {
			logger.Warn("tracks from removed music roots are not pruned yet and may play until they are")
		}
	case <-time.After(pruneTimeout):
		logger.Warn("still pruning removed music roots; their tracks may play until it finishes")
	}
	return func() {
		cancel()
		wg.Wait()
	}, nil
}

func forgetLocalFiles(ctx context.Context, logger *slog.Logger, st *store.Store, onChange func()) error {
	lib, err := library.New(st, library.Options{Logger: logger})
	if err != nil {
		return err
	}
	res, err := lib.Scanner().PruneOutsideRoots(ctx)
	if err != nil {
		return err
	}
	if res.Removed > 0 {
		logger.Info("no music roots: local tracks are hidden until they are scanned again", "count", res.Removed)
		if onChange != nil {
			onChange()
		}
	}
	return nil
}

func lookBinary(logger *slog.Logger, env, name string) string {
	path, err := exec.LookPath(envOr(env, name))
	if err != nil {
		logger.Debug("binary lookup failed", "name", name, "err", err)
		return ""
	}
	return path
}
