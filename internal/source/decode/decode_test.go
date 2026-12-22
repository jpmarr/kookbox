package decode

import (
	"bytes"
	"errors"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
)

const bytesPerSecond = 48000 * 2 * 2

func ffmpegOrSkip(t *testing.T) string {
	t.Helper()
	p, err := exec.LookPath("ffmpeg")
	if err != nil {
		t.Skip("ffmpeg not installed")
	}
	return p
}

func encode(t *testing.T, ffmpeg, ext string, seconds float64) []byte {
	t.Helper()
	path := filepath.Join(t.TempDir(), "tone."+ext)
	out, err := exec.Command(ffmpeg, "-hide_banner", "-loglevel", "error", "-f", "lavfi", "-i",
		"sine=frequency=440:sample_rate=44100:duration="+strconv.FormatFloat(seconds, 'f', -1, 64),
		"-ac", "2", path).CombinedOutput()
	if err != nil {
		t.Fatalf("encode: %v: %s", err, out)
	}
	b, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	return b
}

func pcmSeconds(t *testing.T, d *Decoder) float64 {
	t.Helper()
	defer d.Close()
	n, err := io.Copy(io.Discard, d)
	if err != nil {
		t.Fatal(err)
	}
	return float64(n) / bytesPerSecond
}

func TestStreamOffsetIsExact(t *testing.T) {
	ffmpeg := ffmpegOrSkip(t)
	for _, ext := range []string{"flac", "mp3", "ogg"} {
		t.Run(ext, func(t *testing.T) {
			audio := encode(t, ffmpeg, ext, 6)
			d, err := Start(t.Context(), ffmpeg, Input{Stream: io.NopCloser(bytes.NewReader(audio))}, 3500*time.Millisecond)
			if err != nil {
				t.Fatal(err)
			}
			if got := pcmSeconds(t, d); got < 2.4 || got > 2.6 {
				t.Fatalf("remaining after 3.5 s of a 6 s %s: %.3f s", ext, got)
			}
		})
	}
}

func TestStreamFromStart(t *testing.T) {
	ffmpeg := ffmpegOrSkip(t)
	d, err := Start(t.Context(), ffmpeg, Input{Stream: io.NopCloser(bytes.NewReader(encode(t, ffmpeg, "flac", 2)))}, 0)
	if err != nil {
		t.Fatal(err)
	}
	if got := pcmSeconds(t, d); got < 1.95 || got > 2.05 {
		t.Fatalf("decoded %.3f s of a 2 s tone", got)
	}
}

type failingReader struct {
	r      io.Reader
	closed bool
}

var errBroken = errors.New("connection reset")

func (f *failingReader) Read(p []byte) (int, error) {
	n, err := f.r.Read(p)
	if errors.Is(err, io.EOF) {
		return n, errBroken
	}
	return n, err
}

func (f *failingReader) Close() error { f.closed = true; return nil }

func TestStreamErrorIsNotEOF(t *testing.T) {
	ffmpeg := ffmpegOrSkip(t)
	audio := encode(t, ffmpeg, "flac", 4)
	in := &failingReader{r: bytes.NewReader(audio[:len(audio)/2])}
	d, err := Start(t.Context(), ffmpeg, Input{Stream: in}, 0)
	if err != nil {
		t.Fatal(err)
	}
	defer d.Close()
	if _, err := io.Copy(io.Discard, d); !errors.Is(err, errBroken) {
		t.Fatalf("truncated input: got %v, want %v", err, errBroken)
	}
	if !in.closed {
		t.Fatal("input not closed")
	}
}

type blockingReader struct {
	release chan struct{}
}

func (b *blockingReader) Read([]byte) (int, error) {
	<-b.release
	return 0, io.ErrClosedPipe
}

func (b *blockingReader) Close() error {
	select {
	case <-b.release:
	default:
		close(b.release)
	}
	return nil
}

func TestCloseUnblocksStream(t *testing.T) {
	ffmpeg := ffmpegOrSkip(t)
	in := &blockingReader{release: make(chan struct{})}
	d, err := Start(t.Context(), ffmpeg, Input{Stream: in}, 0)
	if err != nil {
		t.Fatal(err)
	}
	done := make(chan struct{})
	go func() {
		_ = d.Close()
		close(done)
	}()
	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("Close hung on a blocked input")
	}
	if !d.Reaped() {
		t.Fatal("ffmpeg not reaped")
	}
}

func TestStartValidatesInput(t *testing.T) {
	if _, err := Start(t.Context(), "ffmpeg", Input{}, 0); err == nil {
		t.Fatal("empty input accepted")
	}
	if _, err := Start(t.Context(), "ffmpeg", Input{Path: "a", Stream: io.NopCloser(nil)}, 0); err == nil {
		t.Fatal("both inputs accepted")
	}
}

func TestStartClosesStreamOnFailure(t *testing.T) {
	in := &failingReader{r: bytes.NewReader(nil)}
	if _, err := Start(t.Context(), filepath.Join(t.TempDir(), "missing"), Input{Stream: in}, 0); err == nil {
		t.Fatal("missing ffmpeg: want error")
	}
	if !in.closed {
		t.Fatal("stream not closed when Start failed")
	}
}

func TestArgs(t *testing.T) {
	got := strings.Join(args(Input{Path: "/a b.flac"}, 1500*time.Millisecond), " ")
	if !strings.Contains(got, "-ss 1.500 -i file:/a b.flac") {
		t.Errorf("file args: %s", got)
	}
	got = strings.Join(args(Input{Stream: io.NopCloser(nil)}, 1500*time.Millisecond), " ")
	if !strings.Contains(got, "-i pipe:0 -ss 1.500 ") {
		t.Errorf("stream args: %s", got)
	}
	if want := "-ar " + "48000"; !strings.Contains(got, want) || source.PCM.SampleRate != 48000 {
		t.Errorf("stream args missing %q: %s", want, got)
	}
}

type countingCloser struct {
	io.Reader
	mu     sync.Mutex
	closes int
}

func (c *countingCloser) Close() error {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.closes++
	return nil
}

func TestStreamClosedOnce(t *testing.T) {
	ffmpeg := ffmpegOrSkip(t)
	in := &countingCloser{Reader: bytes.NewReader(encode(t, ffmpeg, "flac", 1))}
	d, err := Start(t.Context(), ffmpeg, Input{Stream: in}, 0)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := io.Copy(io.Discard, d); err != nil {
		t.Fatal(err)
	}
	_ = d.Close()
	_ = d.Close()
	if in.closes != 1 {
		t.Fatalf("input closed %d times", in.closes)
	}
}

func TestFormatsRefusePlaylists(t *testing.T) {
	ffmpeg := ffmpegOrSkip(t)
	dir := t.TempDir()
	target := filepath.Join(dir, "secret.flac")
	if err := os.WriteFile(target, encode(t, ffmpeg, "flac", 1), 0o600); err != nil {
		t.Fatal(err)
	}
	playlist := filepath.Join(dir, "remote")
	m3u := "#EXTM3U\n#EXT-X-TARGETDURATION:1\n#EXTINF:1,\nfile:" + target + "\n#EXT-X-ENDLIST\n"
	if err := os.WriteFile(playlist, []byte(m3u), 0o600); err != nil {
		t.Fatal(err)
	}
	for name, in := range map[string]Input{
		"file":   {Path: playlist, Formats: "flac,mp3"},
		"stream": {Stream: io.NopCloser(strings.NewReader(m3u)), Formats: "flac,mp3"},
	} {
		t.Run(name, func(t *testing.T) {
			d, err := Start(t.Context(), ffmpeg, in, 0)
			if err != nil {
				t.Fatal(err)
			}
			defer d.Close()
			n, err := io.Copy(io.Discard, d)
			if err == nil || n > 0 {
				t.Fatalf("playlist decoded %d bytes, err %v", n, err)
			}
		})
	}
}

func TestFormatsArgs(t *testing.T) {
	got := strings.Join(args(Input{Path: "/a", Formats: "mp3"}, 0), " ")
	if !strings.Contains(got, "-protocol_whitelist file -format_whitelist mp3 -i file:/a") {
		t.Errorf("file args: %s", got)
	}
	got = strings.Join(args(Input{Stream: io.NopCloser(nil), Formats: "mp3"}, 0), " ")
	if !strings.Contains(got, "-protocol_whitelist pipe -format_whitelist mp3 -i pipe:0") {
		t.Errorf("stream args: %s", got)
	}
}

func TestDeviceArgs(t *testing.T) {
	got := strings.Join(args(Input{Device: ":BlackHole 2ch", DeviceFormat: "avfoundation"}, 0), " ")
	if !strings.Contains(got, "-f avfoundation -i :BlackHole 2ch -map 0:a:0") {
		t.Errorf("device args: %s", got)
	}
	got = strings.Join(args(Input{Device: "audio=CABLE Output", DeviceFormat: "dshow"}, 0), " ")
	if !strings.Contains(got, "-audio_buffer_size 50 -f dshow -i audio=CABLE Output") {
		t.Errorf("dshow args: %s", got)
	}
}

func TestDeviceInput(t *testing.T) {
	ffmpeg := ffmpegOrSkip(t)
	d, err := Start(t.Context(), ffmpeg, Input{Device: "sine=f=440:d=0.5", DeviceFormat: "lavfi"}, 0)
	if err != nil {
		t.Fatal(err)
	}
	defer d.Close()
	n, err := io.Copy(io.Discard, d)
	if err != nil || n < 40000 {
		t.Fatalf("read %d bytes, err %v", n, err)
	}
}

func TestInputNeedsOneKind(t *testing.T) {
	for name, in := range map[string]Input{
		"none":        {},
		"two":         {Path: "/a", Device: "x", DeviceFormat: "lavfi"},
		"no format":   {Device: "x"},
		"format only": {Path: "/a", DeviceFormat: "lavfi"},
	} {
		if _, err := Start(t.Context(), "ffmpeg", in, 0); err == nil {
			t.Errorf("%s: want an error", name)
		}
	}
}

type closedPipeReader struct{ r io.Reader }

func (c closedPipeReader) Read(p []byte) (int, error) {
	n, err := c.r.Read(p)
	if errors.Is(err, io.EOF) {
		return n, io.ErrClosedPipe
	}
	return n, err
}

func TestStreamReadPipeErrorIsNotEOF(t *testing.T) {
	ffmpeg := ffmpegOrSkip(t)
	audio := encode(t, ffmpeg, "flac", 2)
	d, err := Start(t.Context(), ffmpeg, Input{Stream: io.NopCloser(closedPipeReader{r: bytes.NewReader(audio)})}, 0)
	if err != nil {
		t.Fatal(err)
	}
	defer d.Close()
	if _, err := io.Copy(io.Discard, d); !errors.Is(err, io.ErrClosedPipe) {
		t.Fatalf("upstream closed-pipe error: got %v", err)
	}
}
