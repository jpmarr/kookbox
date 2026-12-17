package subsonic

import (
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"testing"

	"github.com/jpmarr/kookbox/internal/source/decode"
)

func TestAudioFormatsDecodeCommonFiles(t *testing.T) {
	ffmpeg, err := exec.LookPath("ffmpeg")
	if err != nil {
		t.Skip("ffmpeg not installed")
	}
	for _, ext := range []string{"mp3", "flac", "ogg", "opus", "m4a", "wav", "aiff", "mka", "wv"} {
		t.Run(ext, func(t *testing.T) {
			path := filepath.Join(t.TempDir(), "tone."+ext)
			if out, err := exec.Command(ffmpeg, "-hide_banner", "-loglevel", "error", "-f", "lavfi", "-i",
				"sine=duration=1", "-ac", "2", path).CombinedOutput(); err != nil {
				t.Skipf("encode %s: %v: %s", ext, err, out)
			}
			ins := map[string]decode.Input{"file": {Path: path, Formats: audioFormats}}
			if ext != "m4a" {
				f, err := os.Open(path)
				if err != nil {
					t.Fatal(err)
				}
				ins["stream"] = decode.Input{Stream: f, Formats: audioFormats}
			}
			for name, in := range ins {
				d, err := decode.Start(t.Context(), ffmpeg, in, 0)
				if err != nil {
					t.Fatal(err)
				}
				n, err := io.Copy(io.Discard, d)
				d.Close()
				if err != nil || n < 48000*4*9/10 {
					t.Errorf("%s: decoded %d bytes, err %v", name, n, err)
				}
			}
		})
	}
}
