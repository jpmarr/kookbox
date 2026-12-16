package main

import (
	"context"
	"fmt"
	"io"
	"io/fs"
	"log/slog"
	"math/rand/v2"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"github.com/jpmarr/kookbox/internal/mixer"
)

const devRoom = "dev"

var devAudioExts = map[string]bool{".mp3": true, ".flac": true, ".m4a": true, ".ogg": true, ".opus": true, ".wav": true}

// startDevStream plays the audio files under KOOKBOX_DEV_STREAM in random order at /rooms/dev/stream.mp3.
func startDevStream(ctx context.Context, logger *slog.Logger, streams *mixer.Streams) (stop func(), err error) {
	dir := os.Getenv("KOOKBOX_DEV_STREAM")
	if dir == "" {
		return func() {}, nil
	}
	crossfade := time.Duration(0)
	if v := os.Getenv("KOOKBOX_CROSSFADE"); v != "" {
		if crossfade, err = time.ParseDuration(v); err != nil || crossfade < 0 {
			return nil, fmt.Errorf("KOOKBOX_CROSSFADE: want a duration like 3s, got %q", v)
		}
	}
	var files []string
	err = filepath.WalkDir(dir, func(p string, d fs.DirEntry, err error) error {
		if err == nil && !d.IsDir() && devAudioExts[strings.ToLower(filepath.Ext(p))] {
			files = append(files, p)
		}
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("KOOKBOX_DEV_STREAM: %w", err)
	}
	if len(files) == 0 {
		return nil, fmt.Errorf("KOOKBOX_DEV_STREAM: no audio files under %s", dir)
	}
	ffmpeg := envOr("KOOKBOX_FFMPEG", "ffmpeg")
	next := func() *mixer.Item {
		p := files[rand.IntN(len(files))]
		return &mixer.Item{ID: p, Open: func(ctx context.Context, _ time.Duration) (io.ReadCloser, error) {
			return decodeFile(ctx, ffmpeg, p)
		}}
	}
	var m *mixer.Mixer
	m = mixer.New(mixer.Config{
		Crossfade: crossfade,
		Encoder:   mixer.FFmpegEncoder(ffmpeg),
		Logger:    logger,
		OnEvent: func(e mixer.Event) {
			switch e.Kind {
			case mixer.Started:
				logger.Info("dev stream: playing", "file", filepath.Base(e.ItemID), "at", e.StreamPos.Duration().Round(time.Millisecond))
				m.Cue(next())
			case mixer.Failed:
				logger.Warn("dev stream: failed", "file", e.ItemID, "err", e.Err)
				m.Cue(next())
			}
		},
	})
	streams.Add(devRoom, m)
	done := make(chan struct{})
	go func() {
		_ = m.Run(ctx)
		close(done)
	}()
	m.Cue(next())
	logger.Warn("dev stream enabled", "url", "/rooms/"+devRoom+"/stream.mp3", "files", len(files), "crossfade", crossfade)
	return func() { <-done }, nil
}

func decodeFile(ctx context.Context, ffmpeg, path string) (io.ReadCloser, error) {
	ctx, cancel := context.WithCancel(ctx)
	cmd := exec.CommandContext(ctx, ffmpeg, "-nostdin", "-hide_banner", "-loglevel", "error",
		"-i", "file:"+path, "-map", "0:a:0", "-vn", "-f", "s16le", "-acodec", "pcm_s16le",
		"-ac", "2", "-ar", strconv.Itoa(mixer.SampleRate), "pipe:1")
	cmd.WaitDelay = 2 * time.Second
	out, err := cmd.StdoutPipe()
	if err != nil {
		cancel()
		return nil, err
	}
	if err := cmd.Start(); err != nil {
		cancel()
		return nil, err
	}
	return &decodeProc{ReadCloser: out, cmd: cmd, cancel: cancel}, nil
}

type decodeProc struct {
	io.ReadCloser
	cmd    *exec.Cmd
	cancel context.CancelFunc
}

func (d *decodeProc) Close() error {
	d.cancel()
	_ = d.cmd.Wait()
	return nil
}
