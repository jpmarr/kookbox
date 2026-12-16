package library

import (
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/library/fixture"
)

func TestReadMetaFromFixtures(t *testing.T) {
	root := t.TempDir()
	pic := make([]byte, 2048)
	tagged := fixture.Track{
		Title: "Halo", Artist: "Beyoncé", AlbumArtist: "Beyoncé", Album: "I Am... Sasha Fierce",
		TrackNo: 3, DiscNo: 1, Year: 2008, ISRC: "us-sm1-08-01234", Duration: 261 * time.Second, Picture: pic,
	}
	for _, ext := range []string{"mp3", "flac"} {
		t.Run(ext, func(t *testing.T) {
			tr := tagged
			tr.Path = "x/y/song." + ext
			if err := fixture.Write(root, tr); err != nil {
				t.Fatal(err)
			}
			m, err := readMeta(root, filepath.Join(root, tr.Path))
			if err != nil {
				t.Fatal(err)
			}
			if m.TagErr != nil {
				t.Fatal(m.TagErr)
			}
			want := Meta{
				Title: "Halo", Artist: "Beyoncé", AlbumArtist: "Beyoncé", Album: "I Am... Sasha Fierce",
				TrackNo: 3, DiscNo: 1, Year: 2008, ISRC: "USSM10801234", HasPicture: true,
			}
			m.Duration = m.Duration.Round(time.Second)
			want.Duration = 261 * time.Second
			if m != want {
				t.Errorf("got  %+v\nwant %+v", m, want)
			}
		})
	}
}

func TestFolderFallback(t *testing.T) {
	root := t.TempDir()
	cases := []struct {
		path string
		want Meta
	}{
		{"Bowie/Low (1977)/03 - Breaking Glass.mp3", Meta{Title: "Breaking Glass", Artist: "Bowie", Album: "Low", Year: 1977, TrackNo: 3}},
		{"Bowie/1979 - Lodger/7. Boys Keep Swinging.flac", Meta{Title: "Boys Keep Swinging", Artist: "Bowie", Album: "Lodger", Year: 1979, TrackNo: 7}},
		{"Loose/Untitled.mp3", Meta{Title: "Untitled", Album: "Loose"}},
		{"Top.mp3", Meta{Title: "Top"}},
		{"A/B/1979.mp3", Meta{Title: "1979", Artist: "A", Album: "B"}},
	}
	for _, c := range cases {
		if err := fixture.Write(root, fixture.Track{Path: c.path, NoTags: true, Duration: 10 * time.Second}); err != nil {
			t.Fatal(err)
		}
		m, err := readMeta(root, filepath.Join(root, c.path))
		if err != nil {
			t.Fatal(err)
		}
		m.Duration = 0
		if m != c.want {
			t.Errorf("%s:\n got  %+v\n want %+v", c.path, m, c.want)
		}
	}
}

func TestMalformedTagsFallBack(t *testing.T) {
	root := t.TempDir()
	path := filepath.Join(root, "Artist", "Album", "01 Song.mp3")
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte("ID3\x04\x00\x00\x7f\x7f\x7f\x7fgarbage"), 0o644); err != nil {
		t.Fatal(err)
	}
	m, err := readMeta(root, path)
	if err != nil {
		t.Fatal(err)
	}
	if m.TagErr == nil || m.Title != "Song" || m.Artist != "Artist" || !m.NeedsProbe {
		t.Errorf("malformed file: %+v", m)
	}
}

func TestNormaliseISRC(t *testing.T) {
	for in, want := range map[string]string{
		"GBAYE0000351":            "GBAYE0000351",
		"gb-aye-00-00351":         "GBAYE0000351",
		"\x01\x00GBAYE0000351":    "GBAYE0000351",
		"nonsense":                "",
		"GBAYE000035":             "",
		"":                        "",
		"US SM1 08 01234\x00\x00": "USSM10801234",
	} {
		if got := normaliseISRC(in); got != want {
			t.Errorf("normaliseISRC(%q) = %q, want %q", in, got, want)
		}
	}
}

func ffmpegPaths(t *testing.T) (ffmpeg, ffprobe string) {
	t.Helper()
	ffmpeg, err1 := exec.LookPath("ffmpeg")
	ffprobe, err2 := exec.LookPath("ffprobe")
	if err1 != nil || err2 != nil {
		t.Skip("ffmpeg/ffprobe not installed")
	}
	return ffmpeg, ffprobe
}

func encode(t *testing.T, path string, seconds float64, args ...string) {
	t.Helper()
	ffmpeg, _ := ffmpegPaths(t)
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	cmd := append([]string{"-hide_banner", "-loglevel", "error", "-f", "lavfi", "-i", "sine=d=" + strconv.FormatFloat(seconds, 'f', -1, 64)}, args...)
	cmd = append(cmd, "-y", path)
	if out, err := exec.Command(ffmpeg, cmd...).CombinedOutput(); err != nil {
		t.Fatalf("ffmpeg %v: %v\n%s", cmd, err, out)
	}
}

func probeSeconds(t *testing.T, path string) time.Duration {
	t.Helper()
	_, ffprobe := ffmpegPaths(t)
	out, err := exec.Command(ffprobe, "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path).Output()
	if err != nil {
		t.Fatal(err)
	}
	f, err := strconv.ParseFloat(strings.TrimSpace(string(out)), 64)
	if err != nil {
		t.Fatal(err)
	}
	return time.Duration(f * float64(time.Second))
}

func TestRealEncodedFiles(t *testing.T) {
	root := t.TempDir()
	tags := []string{"-metadata", "title=Real", "-metadata", "artist=Encoder", "-metadata", "album=Lab", "-metadata", "track=4/12", "-metadata", "ACOUSTID=abc", "-metadata", "ISRC=GBAYE0000351"}
	cases := []struct {
		name      string
		args      []string
		native    bool
		wantTitle string
		wantISRC  string
		wantTrack int
	}{
		{"cbr.mp3", []string{"-b:a", "128k"}, true, "Real", "GBAYE0000351", 4},
		{"vbr.mp3", []string{"-q:a", "4"}, true, "Real", "GBAYE0000351", 4},
		{"a.flac", nil, true, "Real", "GBAYE0000351", 4},
		{"a.opus", nil, false, "Real", "GBAYE0000351", 4},
		{"a.ogg", []string{"-c:a", "vorbis", "-strict", "-2", "-ac", "2"}, false, "Real", "GBAYE0000351", 4},
		{"a.m4a", nil, false, "Real", "", 4},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			path := filepath.Join(root, "Encoder", "Lab", c.name)
			encode(t, path, 7.3, append(c.args, tags...)...)
			m, err := readMeta(root, path)
			if err != nil {
				t.Fatal(err)
			}
			if m.TagErr != nil {
				t.Fatalf("tag error: %v", m.TagErr)
			}
			if m.Title != c.wantTitle || m.Artist != "Encoder" || m.Album != "Lab" || m.TrackNo != c.wantTrack || m.ISRC != c.wantISRC {
				t.Errorf("meta %+v", m)
			}
			if !c.native {
				if !m.NeedsProbe {
					t.Error("non-native format should need a probe")
				}
				return
			}
			want := probeSeconds(t, path)
			if diff := (m.Duration - want).Abs(); diff > 60*time.Millisecond {
				t.Errorf("duration %v, ffprobe %v", m.Duration, want)
			}
		})
	}
}
