package mixer

import (
	"bytes"
	"context"
	"encoding/binary"
	"io"
	"math/rand/v2"
	"os/exec"
	"testing"
)

func ffmpegOrSkip(t *testing.T) string {
	t.Helper()
	p, err := exec.LookPath("ffmpeg")
	if err != nil {
		t.Skip("ffmpeg not installed")
	}
	return p
}

func encodeAll(t *testing.T, ffmpeg string, pcm []byte) []byte {
	t.Helper()
	enc, err := FFmpegEncoder(ffmpeg)(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	go func() {
		_, _ = enc.Write(pcm)
		_ = enc.(*ffmpegEncoder).stdin.Close()
	}()
	out, err := io.ReadAll(enc)
	if err != nil {
		t.Fatal(err)
	}
	_ = enc.Close()
	return out
}

func decode(t *testing.T, ffmpeg string, mp3 []byte) []int16 {
	t.Helper()
	cmd := exec.CommandContext(t.Context(), ffmpeg, "-nostdin", "-hide_banner", "-loglevel", "error",
		"-f", "mp3", "-i", "pipe:0", "-f", "s16le", "-ac", "2", "-ar", "48000", "pipe:1")
	cmd.Stdin = bytes.NewReader(mp3)
	var stderr bytes.Buffer
	cmd.Stderr = &stderr
	out, err := cmd.Output()
	if err != nil || stderr.Len() > 0 {
		t.Fatalf("decode: %v %s", err, stderr.String())
	}
	s := make([]int16, len(out)/frameBytes)
	for i := range s {
		s[i] = int16(binary.LittleEndian.Uint16(out[i*frameBytes:]))
	}
	return s
}

func noisePCM(frames int) []byte {
	r := rand.New(rand.NewPCG(1, 2))
	b := make([]byte, frames*frameBytes)
	for i := 0; i < len(b); i += 2 {
		binary.LittleEndian.PutUint16(b[i:], uint16(int16(r.IntN(16000)-8000)))
	}
	return b
}

func TestFFmpegEncoderFrames(t *testing.T) {
	ffmpeg := ffmpegOrSkip(t)
	out := encodeAll(t, ffmpeg, noisePCM(3*SampleRate))
	if len(out)%mp3FrameBytes != 0 {
		t.Fatalf("output %d bytes is not whole %d-byte frames", len(out), mp3FrameBytes)
	}
	for i := 0; i < len(out); i += mp3FrameBytes {
		if !validFrame(out[i:]) {
			t.Fatalf("frame %d header % x", i/mp3FrameBytes, out[i:i+4])
		}
	}
	if frames := len(out) / mp3FrameBytes; frames < 3*SampleRate/mp3FrameSamples {
		t.Fatalf("only %d frames", frames)
	}

	mid := out[37*mp3FrameBytes : 80*mp3FrameBytes]
	if got := len(decode(t, ffmpeg, mid)); got < 40*mp3FrameSamples {
		t.Fatalf("decoding from a mid-stream frame gave %d samples", got)
	}
}

func TestFFmpegEncoderDelay(t *testing.T) {
	ffmpeg := ffmpegOrSkip(t)
	const at = 20000
	pcm := make([]byte, SampleRate*frameBytes)
	binary.LittleEndian.PutUint16(pcm[at*frameBytes:], uint16(30000))
	binary.LittleEndian.PutUint16(pcm[at*frameBytes+2:], uint16(30000))
	s := decode(t, ffmpeg, encodeAll(t, ffmpeg, pcm))
	peak := 0
	for i, v := range s {
		if abs(v) > abs(s[peak]) {
			peak = i
		}
	}
	if d := peak - at; d < 1103 || d > 1107 {
		t.Fatalf("measured delay %d, encoder reports %d", d, (&ffmpegEncoder{}).Delay())
	}
}

func abs(v int16) int {
	if v < 0 {
		return -int(v)
	}
	return int(v)
}

func TestFFmpegEncoderMissing(t *testing.T) {
	if _, err := FFmpegEncoder("/nonexistent/ffmpeg")(context.Background()); err == nil {
		t.Fatal("want error")
	}
}
