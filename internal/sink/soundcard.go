package sink

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"os/exec"
	"path/filepath"
	"runtime"
	"strconv"
	"sync/atomic"
	"time"

	"github.com/jpmarr/kookbox/internal/mixer"
	"github.com/jpmarr/kookbox/internal/procio"
)

var errOutputStalled = errors.New("sink: sound card stopped accepting audio")

// SoundCard plays the room's PCM on the server's own audio output: through ffmpeg with AudioToolbox on macOS
// or ALSA on Linux, and through ffplay on Windows, where ffmpeg has no audio output device.
// Device is an ALSA device name, or an AudioToolbox device index; empty means the default output.
type SoundCard struct {
	FFmpeg string
	FFplay string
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

// Player returns the program ("ffmpeg" or "ffplay") and the arguments that play the room's PCM from stdin
// on the device on goos.
func Player(goos, device string) (string, []string, error) {
	if goos == "windows" {
		if device != "" {
			return "", nil, fmt.Errorf("sound card %q: on Windows, soundcard: plays to the default output; set SDL_AUDIO_DEVICE_NAME to pick another", device)
		}
		return "ffplay", []string{"-nodisp", "-autoexit", "-nostats", "-hide_banner", "-loglevel", "error",
			"-f", "s16le", "-sample_rate", strconv.Itoa(mixer.SampleRate), "-ch_layout", "stereo", "-i", "pipe:0"}, nil
	}
	out, err := outputArgs(goos, device)
	if err != nil {
		return "", nil, err
	}
	return "ffmpeg", ffmpegArgs(out), nil
}

func ffmpegArgs(output []string) []string {
	return append([]string{"-nostdin", "-hide_banner", "-loglevel", "error",
		"-f", "s16le", "-ar", strconv.Itoa(mixer.SampleRate), "-ac", "2", "-i", "pipe:0"}, output...)
}

func outputArgs(goos, device string) ([]string, error) {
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
	prog, args, err := Player(runtime.GOOS, s.Device)
	if s.output != nil {
		prog, args, err = "ffmpeg", ffmpegArgs(s.output), nil
	}
	if err != nil {
		return err
	}
	bin := s.FFmpeg
	if prog == "ffplay" {
		bin = s.FFplay
	}
	parent := ctx
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	cmd := exec.CommandContext(ctx, bin, args...)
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
	cancel()
	werr := cmd.Wait()
	if parent.Err() != nil {
		return nil
	}
	if stalled.Load() {
		err = errOutputStalled
	}
	return fmt.Errorf("%s: %w: %s", filepath.Base(bin), errors.Join(err, werr), stderr.Text())
}
