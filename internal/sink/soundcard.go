package sink

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"os/exec"
	"runtime"
	"strconv"
	"sync/atomic"
	"time"

	"github.com/jpmarr/kookbox/internal/mixer"
	"github.com/jpmarr/kookbox/internal/procio"
)

var errOutputStalled = errors.New("sink: sound card stopped accepting audio")

// SoundCard plays the room's PCM on the server's own audio output through ffmpeg: AudioToolbox on macOS, ALSA on Linux.
// Device is an ALSA device name, or an AudioToolbox device index; empty means the default output.
type SoundCard struct {
	FFmpeg string
	Device string
	Log    *slog.Logger

	output []string
}

// Name implements Sink.
func (s *SoundCard) Name() string {
	if s.Device == "" {
		return "soundcard"
	}
	return "soundcard " + s.Device
}

// OutputArgs returns ffmpeg's output arguments for the device on goos.
func OutputArgs(goos, device string) ([]string, error) {
	switch goos {
	case "darwin":
		if device == "" {
			return []string{"-f", "audiotoolbox", "-"}, nil
		}
		n, err := strconv.Atoi(device)
		if err != nil || n < 0 {
			return nil, fmt.Errorf("sound card %q: want an AudioToolbox device index (0 or more) on macOS", device)
		}
		return []string{"-f", "audiotoolbox", "-audio_device_index", strconv.Itoa(n), "-"}, nil
	case "linux":
		if device == "" {
			device = "default"
		}
		return []string{"-f", "alsa", device}, nil
	}
	return nil, fmt.Errorf("sound card output is not supported on %s", goos)
}

// Run implements Sink.
func (s *SoundCard) Run(ctx context.Context, subscribe Subscribe) error {
	out := s.output
	if out == nil {
		var err error
		if out, err = OutputArgs(runtime.GOOS, s.Device); err != nil {
			return err
		}
	}
	parent := ctx
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	args := append([]string{"-nostdin", "-hide_banner", "-loglevel", "error",
		"-f", "s16le", "-ar", strconv.Itoa(mixer.SampleRate), "-ac", "2", "-i", "pipe:0"}, out...)
	cmd := exec.CommandContext(ctx, s.FFmpeg, args...)
	cmd.WaitDelay = 2 * time.Second
	stderr := procio.NewStderr()
	cmd.Stderr = stderr
	stdin, err := cmd.StdinPipe()
	if err != nil {
		return err
	}
	if err := cmd.Start(); err != nil {
		return err
	}
	s.Log.Info("soundcard: playing", "device", s.Device)

	var stalled atomic.Bool
	blocks, unsubscribe := subscribe()
	err = pump(ctx, blocks, func(p []byte) error {
		watchdog := time.AfterFunc(writeTimeout, func() {
			stalled.Store(true)
			cancel()
		})
		defer watchdog.Stop()
		_, err := stdin.Write(p)
		return err
	})
	unsubscribe()
	_ = stdin.Close()
	if parent.Err() != nil {
		cancel()
		_ = cmd.Wait()
		return nil
	}
	werr := waitWithin(cmd, writeTimeout, cancel)
	if stalled.Load() {
		err = errOutputStalled
	}
	return fmt.Errorf("ffmpeg: %w: %s", errors.Join(err, werr), stderr.Text())
}

func waitWithin(cmd *exec.Cmd, d time.Duration, kill func()) error {
	t := time.AfterFunc(d, kill)
	defer t.Stop()
	return cmd.Wait()
}
