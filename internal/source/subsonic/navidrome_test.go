package subsonic

import (
	"cmp"
	"errors"
	"io"
	"net/url"
	"os"
	"os/exec"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
)

const pcmPerSecond = 48000 * 2 * 2

// navidrome returns a source for the server started by scripts/navidrome-it.sh.
func navidrome(t *testing.T, mod ...func(*Config)) *Source {
	t.Helper()
	raw, key := os.Getenv("KOOKBOX_NAVIDROME_URL"), os.Getenv("KOOKBOX_NAVIDROME_API_KEY")
	if raw == "" || key == "" {
		if os.Getenv("KOOKBOX_REQUIRE_NAVIDROME") == "1" {
			t.Fatal("KOOKBOX_NAVIDROME_URL and KOOKBOX_NAVIDROME_API_KEY are required")
		}
		t.Skip("no Navidrome; run scripts/navidrome-it.sh")
	}
	u, err := url.Parse(raw)
	if err != nil {
		t.Fatal(err)
	}
	ffmpeg, err := exec.LookPath(cmp.Or(os.Getenv("KOOKBOX_FFMPEG"), "ffmpeg"))
	if err != nil {
		t.Fatalf("ffmpeg is required: %v", err)
	}
	cfg := Config{Name: "it", BaseURL: u, APIKey: Secret(key), FFmpeg: ffmpeg}
	for _, m := range mod {
		m(&cfg)
	}
	return New(cfg)
}

func findTrack(t *testing.T, src *Source, title string) source.Track {
	t.Helper()
	res, err := src.Search(t.Context(), source.Query{Text: title}, source.Page{Limit: 10})
	if err != nil {
		t.Fatal(err)
	}
	for _, tr := range res.Tracks {
		if tr.Title == title {
			return tr
		}
	}
	t.Fatalf("%q not found in %+v", title, res.Tracks)
	return source.Track{}
}

func TestNavidromeCatalogue(t *testing.T) {
	src := navidrome(t)
	if err := src.Probe(t.Context()); err != nil {
		t.Fatal(err)
	}
	if !src.c.form.Load() {
		t.Error("Navidrome 0.65 offers formPost; the key should travel in POST bodies")
	}

	res, err := src.Search(t.Context(), source.Query{Text: "sine"}, source.Page{Limit: 2})
	if err != nil || len(res.Tracks) != 2 || !res.More {
		t.Fatalf("search page: %+v %v", res, err)
	}
	sine1 := findTrack(t, src, "Sine 1")
	if sine1.Artist != "Kookbox Tone" || sine1.Album != "Sines" || sine1.TrackNo != 1 || sine1.Duration != 4*time.Second {
		t.Errorf("Sine 1: %+v", sine1)
	}
	if sine1.ISRC != "GBKBX2600001" {
		t.Errorf("ISRC: %q", sine1.ISRC)
	}

	root, err := src.Browse(t.Context(), source.NodeRef{Source: src.ID()}, source.Page{})
	if err != nil || len(root.Nodes) != 2 {
		t.Fatalf("artists: %+v %v", root, err)
	}
	var tone source.Node
	for _, n := range root.Nodes {
		if n.Title == "Kookbox Tone" {
			tone = n
		}
	}
	albums, err := src.Browse(t.Context(), tone.Ref, source.Page{})
	if err != nil || len(albums.Nodes) != 1 || albums.Nodes[0].Title != "Sines" || albums.Nodes[0].Year != 2026 {
		t.Fatalf("albums: %+v %v", albums, err)
	}
	songs, err := src.Browse(t.Context(), albums.Nodes[0].Ref, source.Page{})
	if err != nil || len(songs.Tracks) != 3 || songs.Tracks[2].Title != "Sine 3" {
		t.Fatalf("album tracks: %+v %v", songs, err)
	}

	got, err := src.Resolve(t.Context(), sine1.Ref)
	if err != nil || got.Title != "Sine 1" {
		t.Fatalf("resolve: %+v %v", got, err)
	}
	if _, err := src.Resolve(t.Context(), source.TrackRef{Source: src.ID(), ID: "no-such-song"}); !errors.Is(err, source.ErrNotFound) {
		t.Fatalf("resolve missing: %v", err)
	}

	if sine1.Art == nil {
		t.Fatal("Sine 1 has no art")
	}
	rc, typ, err := src.Art(t.Context(), *sine1.Art)
	if err != nil {
		t.Fatal(err)
	}
	art, _ := io.ReadAll(rc)
	rc.Close()
	if len(art) < 100 || typ == "" {
		t.Fatalf("art: %d bytes, %q", len(art), typ)
	}
}

func TestNavidromeRejectsBadKey(t *testing.T) {
	src := navidrome(t, func(c *Config) { c.APIKey = "nds_notthekeynotthekey00" })
	if err := src.Probe(t.Context()); !errors.Is(err, ErrAuth) {
		t.Fatalf("bad key: %v", err)
	}
}

func decodedSeconds(t *testing.T, src *Source, ref source.TrackRef, offset time.Duration) float64 {
	t.Helper()
	r, err := src.Open(t.Context(), ref, offset)
	if err != nil {
		t.Fatal(err)
	}
	defer r.Close()
	n, err := io.Copy(io.Discard, r)
	if err != nil {
		t.Fatal(err)
	}
	return float64(n) / pcmPerSecond
}

func TestNavidromeOpenDecodes(t *testing.T) {
	for _, format := range []string{"", "raw", "mp3"} {
		t.Run("format="+format, func(t *testing.T) {
			src := navidrome(t, func(c *Config) { c.Format = format })
			sine3 := findTrack(t, src, "Sine 3")
			if got := decodedSeconds(t, src, sine3.Ref, 0); got < 5.9 || got > 6.2 {
				t.Errorf("whole 6 s track decoded to %.2f s", got)
			}
			if got := decodedSeconds(t, src, sine3.Ref, 2500*time.Millisecond); got < 3.4 || got > 3.7 {
				t.Errorf("from 2.5 s: %.2f s left, want ~3.5", got)
			}
			hiss := findTrack(t, src, "Hiss 2")
			if got := decodedSeconds(t, src, hiss.Ref, 0); got < 4.9 || got > 5.2 {
				t.Errorf("flac: %.2f s", got)
			}
			m4a := findTrack(t, src, "Hiss M4A")
			if got := decodedSeconds(t, src, m4a.Ref, time.Second); got < 2.9 || got > 3.2 {
				t.Errorf("m4a with a trailing index, from 1 s: %.2f s", got)
			}
		})
	}
}
