package local

import (
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"strconv"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/procio"
	"github.com/jpmarr/kookbox/internal/source"
)

// Open decodes the track to source.PCM via an ffmpeg subprocess, starting offset into the track.
func (s *Source) Open(ctx context.Context, ref source.TrackRef, offset time.Duration) (io.ReadCloser, error) {
	if s.ffmpeg == "" {
		return nil, fmt.Errorf("%w: ffmpeg not configured", source.ErrUnavailable)
	}
	v, err := s.lookup(ctx, ref)
	if err != nil {
		return nil, err
	}
	if _, err := os.Stat(v.SourceRef); err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return nil, source.ErrNotFound
		}
		return nil, err
	}
	return startDecoder(ctx, s.ffmpeg, v.SourceRef, offset)
}

func startDecoder(ctx context.Context, ffmpeg, path string, offset time.Duration) (*decoder, error) {
	ctx, cancel := context.WithCancel(ctx)
	args := []string{"-nostdin", "-hide_banner", "-loglevel", "error"}
	if offset > 0 {
		args = append(args, "-ss", strconv.FormatFloat(offset.Seconds(), 'f', 3, 64))
	}
	args = append(args,
		"-i", "file:"+path, "-map", "0:a:0", "-vn",
		"-f", "s16le", "-acodec", "pcm_s16le",
		"-ac", strconv.Itoa(source.PCM.Channels), "-ar", strconv.Itoa(source.PCM.SampleRate),
		"pipe:1")
	cmd := exec.CommandContext(ctx, ffmpeg, args...)
	cmd.WaitDelay = 2 * time.Second
	stderr := procio.NewStderr()
	cmd.Stderr = stderr
	stdout, err := cmd.StdoutPipe()
	if err != nil {
		cancel()
		return nil, err
	}
	if err := cmd.Start(); err != nil {
		cancel()
		return nil, err
	}
	d := &decoder{cmd: cmd, stdout: stdout, stderr: stderr, cancel: cancel}
	context.AfterFunc(ctx, func() { _ = d.wait() })
	return d, nil
}

type decoder struct {
	cmd     *exec.Cmd
	stdout  io.ReadCloser
	stderr  *procio.CappedBuffer
	cancel  context.CancelFunc
	once    sync.Once
	waitErr error
	closed  bool
}

func (d *decoder) wait() error {
	d.once.Do(func() {
		d.waitErr = d.cmd.Wait()
		d.cancel()
	})
	return d.waitErr
}

// Read returns io.EOF only when ffmpeg exits cleanly; a failed decode surfaces ffmpeg's stderr.
func (d *decoder) Read(p []byte) (int, error) {
	n, err := d.stdout.Read(p)
	if errors.Is(err, io.EOF) {
		if werr := d.wait(); werr != nil {
			return n, fmt.Errorf("ffmpeg: %w: %s", werr, d.stderr.Text())
		}
	}
	return n, err
}

func (d *decoder) Close() error {
	if d.closed {
		return nil
	}
	d.closed = true
	d.cancel()
	_ = d.wait()
	return nil
}
