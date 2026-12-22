package sink

import (
	"bytes"
	"context"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/mixer"
)

func TestPlayer(t *testing.T) {
	ffplay := []string{"-nodisp", "-autoexit", "-nostats", "-hide_banner", "-loglevel", "error",
		"-f", "s16le", "-sample_rate", "48000", "-ch_layout", "stereo", "-i", "pipe:0"}
	for _, tc := range []struct {
		goos, device string
		prog         string
		tail         []string
	}{
		{"darwin", "", "ffmpeg", []string{"-f", "audiotoolbox", "-"}},
		{"darwin", "2", "ffmpeg", []string{"-f", "audiotoolbox", "-audio_device_index", "2", "-"}},
		{"darwin", "02", "ffmpeg", []string{"-f", "audiotoolbox", "-audio_device_index", "2", "-"}},
		{"darwin", "-1", "", nil},
		{"darwin", "hw:1", "", nil},
		{"linux", "", "ffmpeg", []string{"-f", "alsa", "default"}},
		{"linux", "plughw:1,0", "ffmpeg", []string{"-f", "alsa", "plughw:1,0"}},
		{"windows", "", "ffplay", ffplay},
		{"windows", "Speakers", "", nil},
		{"plan9", "", "", nil},
	} {
		prog, args, err := Player(tc.goos, tc.device)
		if (err == nil) != (tc.prog != "") || prog != tc.prog || !slices.Equal(args[max(0, len(args)-len(tc.tail)):], tc.tail) {
			t.Errorf("Player(%q, %q) = %q, %q, %v", tc.goos, tc.device, prog, args, err)
		}
	}
}

func ffmpegPath(t *testing.T) string {
	t.Helper()
	p, err := exec.LookPath("ffmpeg")
	if err != nil {
		t.Skip("ffmpeg not installed")
	}
	return p
}

func TestSoundCardPlaysPCM(t *testing.T) {
	out := filepath.Join(t.TempDir(), "out.pcm")
	s := &SoundCard{FFmpeg: ffmpegPath(t), Log: quiet, output: []string{"-f", "s16le", "-y", out}}
	var want []byte
	for i := range 40 {
		want = append(want, block(mixer.StreamPos(i*mixer.BlockFrames)).Data...)
	}
	ctx, cancel := context.WithCancel(t.Context())
	f := &feed{}
	done := make(chan error, 1)
	go func() { done <- s.Run(ctx, f.subscribe(ctx, -1)) }()
	var got []byte
	for deadline := time.Now().Add(5 * time.Second); len(got) < len(want) && time.Now().Before(deadline); {
		time.Sleep(20 * time.Millisecond)
		got, _ = os.ReadFile(out)
	}
	cancel()
	if err := <-done; err != nil {
		t.Fatalf("Run = %v after cancel", err)
	}
	if len(got) < len(want) || !bytes.Equal(got[:len(want)], want) {
		t.Fatalf("ffmpeg wrote %d bytes that are not the PCM sent", len(got))
	}
}

func TestSoundCardStopsAtOnceWhenDropped(t *testing.T) {
	s := &SoundCard{FFmpeg: ffmpegPath(t), Log: quiet, output: []string{"-f", "null", "-"}}
	ch := make(chan mixer.PCMBlock, 1)
	ch <- block(0)
	close(ch)
	start := time.Now()
	err := s.Run(t.Context(), func() (<-chan mixer.PCMBlock, func()) { return ch, func() {} })
	if !errors.Is(err, errUnsubscribed) {
		t.Fatalf("Run = %v, want the end of the subscription", err)
	}
	if d := time.Since(start); d > time.Second {
		t.Fatalf("Run took %v to give up", d)
	}
}

func TestSoundCardBadDeviceShowsStderr(t *testing.T) {
	s := &SoundCard{FFmpeg: ffmpegPath(t), Log: quiet, output: []string{"-f", "no-such-device", "-"}}
	f := &feed{}
	done := make(chan error, 1)
	go func() { done <- s.Run(t.Context(), f.subscribe(t.Context(), -1)) }()
	select {
	case err := <-done:
		if err == nil || !strings.Contains(err.Error(), "no-such-device") {
			t.Fatalf("Run = %v, want ffmpeg's complaint", err)
		}
	case <-time.After(10 * time.Second):
		t.Fatal("Run did not fail")
	}
}

func TestSoundCardKillsStalledFFmpeg(t *testing.T) {
	if runtime.GOOS == "windows" {
		t.Skip("needs a shell script")
	}
	fake := filepath.Join(t.TempDir(), "ffmpeg")
	if err := os.WriteFile(fake, []byte("#!/bin/sh\nexec sleep 60\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	s := &SoundCard{FFmpeg: fake, Log: quiet, output: []string{"-"}}
	f := &feed{}
	start := time.Now()
	err := s.Run(t.Context(), f.subscribe(t.Context(), -1))
	if !errors.Is(err, errOutputStalled) {
		t.Fatalf("Run = %v, want a stall", err)
	}
	if d := time.Since(start); d > 6*time.Second {
		t.Fatalf("stall took %v to detect", d)
	}
}

func TestSoundCardStopsOnCancel(t *testing.T) {
	s := &SoundCard{FFmpeg: ffmpegPath(t), Log: quiet, output: []string{"-f", "null", "-"}}
	ctx, cancel := context.WithCancel(t.Context())
	f := &feed{}
	done := make(chan error, 1)
	go func() { done <- s.Run(ctx, f.subscribe(ctx, 5)) }()
	time.Sleep(300 * time.Millisecond)
	cancel()
	select {
	case err := <-done:
		if err != nil {
			t.Fatalf("Run = %v after cancel", err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("Run did not return after cancel")
	}
}
