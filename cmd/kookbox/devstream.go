package main

import (
	"bytes"
	"context"
	"errors"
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
	"sync"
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
		if crossfade, err = time.ParseDuration(v); err != nil || crossfade < 0 || crossfade > mixer.MaxCrossfade {
			return nil, fmt.Errorf("KOOKBOX_CROSSFADE: want a duration from 0s to %v, got %q", mixer.MaxCrossfade, v)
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
	ffmpeg, err := exec.LookPath(envOr("KOOKBOX_FFMPEG", "ffmpeg"))
	if err != nil {
		return nil, fmt.Errorf("KOOKBOX_DEV_STREAM needs ffmpeg: %w", err)
	}
	next := func() *mixer.Item {
		p := files[rand.IntN(len(files))]
		return &mixer.Item{ID: p, Open: func(ctx context.Context, _ time.Duration) (io.ReadCloser, error) {
			return decodeFile(ctx, ffmpeg, p)
		}}
	}
	var m *mixer.Mixer
	failures := 0
	m = mixer.New(mixer.Config{
		Crossfade: crossfade,
		Encoder:   mixer.FFmpegEncoder(ffmpeg),
		Logger:    logger,
		OnEvent: func(e mixer.Event) {
			switch e.Kind {
			case mixer.Started:
				failures = 0
				logger.Info("dev stream: playing", "file", filepath.Base(e.ItemID), "at", e.StreamPos.Duration().Round(time.Millisecond))
				m.Cue(next())
			case mixer.Failed:
				failures++
				logger.Warn("dev stream: failed", "file", e.ItemID, "err", e.Err)
				time.AfterFunc(min(time.Duration(failures)*100*time.Millisecond, 10*time.Second), func() { m.Cue(next()) })
			}
		},
	})
	streams.Add(devRoom, m)
	ctx, cancel := context.WithCancel(ctx)
	done := make(chan struct{})
	go func() {
		_ = m.Run(ctx)
		close(done)
	}()
	m.Cue(next())
	logger.Warn("dev stream enabled", "url", "/rooms/"+devRoom+"/stream.mp3", "files", len(files), "crossfade", crossfade)
	return func() {
		cancel()
		<-done
	}, nil
}

func decodeFile(ctx context.Context, ffmpeg, path string) (io.ReadCloser, error) {
	ctx, cancel := context.WithCancel(ctx)
	cmd := exec.CommandContext(ctx, ffmpeg, "-nostdin", "-hide_banner", "-loglevel", "error",
		"-i", "file:"+path, "-map", "0:a:0", "-vn", "-f", "s16le", "-acodec", "pcm_s16le",
		"-ac", "2", "-ar", strconv.Itoa(mixer.SampleRate), "pipe:1")
	cmd.WaitDelay = 2 * time.Second
	stderr := &cappedWriter{limit: 4 << 10}
	cmd.Stderr = stderr
	out, err := cmd.StdoutPipe()
	if err != nil {
		cancel()
		return nil, err
	}
	if err := cmd.Start(); err != nil {
		cancel()
		return nil, err
	}
	return &decodeProc{out: out, cmd: cmd, cancel: cancel, stderr: stderr}, nil
}

type decodeProc struct {
	out     io.Reader
	cmd     *exec.Cmd
	cancel  context.CancelFunc
	stderr  *cappedWriter
	once    sync.Once
	waitErr error
}

func (d *decodeProc) wait() error {
	d.once.Do(func() { d.waitErr = d.cmd.Wait() })
	return d.waitErr
}

func (d *decodeProc) Read(p []byte) (int, error) {
	n, err := d.out.Read(p)
	if errors.Is(err, io.EOF) {
		if werr := d.wait(); werr != nil {
			return n, fmt.Errorf("ffmpeg: %w: %s", werr, bytes.TrimSpace(d.stderr.Bytes()))
		}
	}
	return n, err
}

func (d *decodeProc) Close() error {
	d.cancel()
	_ = d.wait()
	return nil
}

type cappedWriter struct {
	buf   bytes.Buffer
	limit int
}

func (c *cappedWriter) Write(p []byte) (int, error) {
	if room := c.limit - c.buf.Len(); room > 0 {
		c.buf.Write(p[:min(len(p), room)])
	}
	return len(p), nil
}

func (c *cappedWriter) Bytes() []byte { return c.buf.Bytes() }
