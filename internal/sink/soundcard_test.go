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

func TestOutputArgs(t *testing.T) {
	for _, tc := range []struct {
		goos, device string
		want         []string
		ok           bool
	}{
		{"darwin", "", []string{"-f", "audiotoolbox", "-"}, true},
		{"darwin", "2", []string{"-f", "audiotoolbox", "-audio_device_index", "2", "-"}, true},
		{"darwin", "02", []string{"-f", "audiotoolbox", "-audio_device_index", "2", "-"}, true},
		{"darwin", "-1", nil, false},
		{"darwin", "hw:1", nil, false},
		{"linux", "", []string{"-f", "alsa", "default"}, true},
		{"linux", "plughw:1,0", []string{"-f", "alsa", "plughw:1,0"}, true},
		{"windows", "", nil, false},
	} {
		got, err := OutputArgs(tc.goos, tc.device)
		if (err == nil) != tc.ok || !slices.Equal(got, tc.want) {
			t.Errorf("OutputArgs(%q, %q) = %q, %v", tc.goos, tc.device, got, err)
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
	ch := make(chan mixer.PCMBlock, 20)
	var want []byte
	for i := range 20 {
		b := block(mixer.StreamPos(i * mixer.BlockFrames))
		want = append(want, b.Data...)
		ch <- b
	}
	close(ch)
	err := s.Run(t.Context(), func() (<-chan mixer.PCMBlock, func()) { return ch, func() {} })
	if !errors.Is(err, errUnsubscribed) {
		t.Fatalf("Run = %v, want the end of the subscription", err)
	}
	got, rerr := os.ReadFile(out)
	if rerr != nil || !bytes.Equal(got, want) {
		t.Fatalf("ffmpeg wrote %d bytes (%v), want the %d sent", len(got), rerr, len(want))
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
