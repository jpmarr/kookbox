package local

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/library"
	"github.com/jpmarr/kookbox/internal/library/fixture"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/decode"
	"github.com/jpmarr/kookbox/internal/store"
)

var jpeg = []byte{0xff, 0xd8, 0xff, 0xe0, 0, 0x10, 'J', 'F', 'I', 'F'}

func setup(t *testing.T, tracks ...fixture.Track) (*Source, *store.Store, string) {
	t.Helper()
	root := t.TempDir()
	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	for _, tr := range tracks {
		if tr.Duration == 0 {
			tr.Duration = 100 * time.Second
		}
		if err := fixture.Write(root, tr); err != nil {
			t.Fatal(err)
		}
	}
	return New(st, ""), st, root
}

func scanAll(t *testing.T, st *store.Store, root string) {
	t.Helper()
	sc := library.NewScanner(st, []string{root}, slog.New(slog.NewTextHandler(io.Discard, nil)))
	if _, err := sc.Scan(t.Context(), root); err != nil {
		t.Fatal(err)
	}
}

func titles(nodes []source.Node) []string {
	var out []string
	for _, n := range nodes {
		out = append(out, n.Title)
	}
	return out
}

func TestBrowseTree(t *testing.T) {
	src, st, root := setup(t,
		fixture.Track{Path: "Abba/Gold/01.mp3", Title: "Dancing Queen", Artist: "Abba", Album: "Gold", TrackNo: 1, Picture: jpeg},
		fixture.Track{Path: "Abba/Gold/02.mp3", Title: "SOS", Artist: "Abba", Album: "Gold", TrackNo: 2},
		fixture.Track{Path: "loose.mp3", Title: "Loose", Artist: "Abba"},
		fixture.Track{Path: "Zed/Z/01.mp3", Title: "Zzz", Artist: "Zed", Album: "Z"},
		fixture.Track{Path: "orphan.mp3", Title: "Orphan", Album: "Nowhere"},
	)
	scanAll(t, st, root)
	ctx := t.Context()

	rootRes, err := src.Browse(ctx, source.NodeRef{Source: "local"}, source.Page{Limit: 10})
	if err != nil {
		t.Fatal(err)
	}
	if got := titles(rootRes.Nodes); len(got) != 3 || got[0] != unknownTitle || got[1] != "Abba" || got[2] != "Zed" {
		t.Fatalf("root = %v", got)
	}
	p1, _ := src.Browse(ctx, source.NodeRef{Source: "local"}, source.Page{Limit: 2})
	p2, _ := src.Browse(ctx, source.NodeRef{Source: "local"}, source.Page{Offset: 2, Limit: 2})
	if !p1.More || p2.More || len(p1.Nodes) != 2 || len(p2.Nodes) != 1 || p2.Nodes[0].Title != "Zed" {
		t.Fatalf("root paging: %v more=%v / %v more=%v", titles(p1.Nodes), p1.More, titles(p2.Nodes), p2.More)
	}

	abba := rootRes.Nodes[1].Ref
	albums, err := src.Browse(ctx, abba, source.Page{Limit: 10})
	if err != nil {
		t.Fatal(err)
	}
	if got := titles(albums.Nodes); len(got) != 2 || got[0] != looseTitle || got[1] != "Gold" {
		t.Fatalf("abba = %v", got)
	}
	loose, err := src.Browse(ctx, albums.Nodes[0].Ref, source.Page{Limit: 10})
	if err != nil || len(loose.Tracks) != 1 || loose.Tracks[0].Title != "Loose" {
		t.Fatalf("loose = %+v, %v", loose, err)
	}
	gold, err := src.Browse(ctx, albums.Nodes[1].Ref, source.Page{Limit: 10})
	if err != nil || len(gold.Tracks) != 2 || gold.Tracks[0].Title != "Dancing Queen" || gold.Tracks[0].Art == nil {
		t.Fatalf("gold = %+v, %v", gold, err)
	}

	unknown, err := src.Browse(ctx, rootRes.Nodes[0].Ref, source.Page{Limit: 10})
	if err != nil || len(unknown.Nodes) != 1 || unknown.Nodes[0].Title != "Nowhere" {
		t.Fatalf("unknown artist = %+v, %v", unknown, err)
	}

	for _, ref := range []source.NodeRef{
		{Source: "spotify", Kind: source.NodeAlbum, ID: albums.Nodes[1].Ref.ID},
		{Source: "local", Kind: source.NodeAlbum, ID: "999"},
		{Source: "local", Kind: source.NodeArtist, ID: "nope"},
	} {
		if _, err := src.Browse(ctx, ref, source.Page{}); !errors.Is(err, source.ErrNotFound) {
			t.Errorf("browse %+v: %v", ref, err)
		}
	}

	r, typ, err := src.Art(ctx, *gold.Tracks[0].Art)
	if err != nil {
		t.Fatal(err)
	}
	data, _ := io.ReadAll(r)
	_ = r.Close()
	if typ != "image/jpeg" || string(data) != string(jpeg) {
		t.Errorf("embedded art %q %x", typ, data)
	}
}

func TestSearchResolveAndSidecarArt(t *testing.T) {
	src, st, root := setup(t,
		fixture.Track{Path: "Bowie/Low/01.flac", Title: "Speed of Life", Artist: "David Bowie", Album: "Low", ISRC: "GBAYE7700001"},
	)
	cover := filepath.Join(root, "Bowie", "Low", "folder.png")
	png := []byte("\x89PNG\r\n\x1a\n")
	if err := os.WriteFile(cover, png, 0o644); err != nil {
		t.Fatal(err)
	}
	scanAll(t, st, root)
	ctx := t.Context()

	res, err := src.Search(ctx, source.Query{Text: "bowie speed"}, source.Page{Limit: 5})
	if err != nil || len(res.Tracks) != 1 {
		t.Fatalf("search %+v %v", res, err)
	}
	hit := res.Tracks[0]
	if hit.Artist != "David Bowie" || hit.Album != "Low" || hit.Art == nil || hit.Art.Rev == "" || hit.Ref.Source != "local" {
		t.Fatalf("hit %+v", hit)
	}
	tr, err := src.Resolve(ctx, hit.Ref)
	if err != nil || tr.ISRC != "GBAYE7700001" || tr.Duration != 100*time.Second {
		t.Fatalf("resolve %+v %v", tr, err)
	}
	lib, err := src.SearchLibrary(ctx, LibraryQuery{Text: "bowie speed"}, source.Page{Limit: 5})
	if err != nil || len(lib.Tracks) != 1 {
		t.Fatalf("library search %+v %v", lib, err)
	}
	album, err := src.Browse(ctx, source.NodeRef{Source: "local", Kind: source.NodeAlbum, ID: tr.Art.ID}, source.Page{Limit: 5})
	if err != nil || len(album.Tracks) != 1 {
		t.Fatalf("browse album %+v %v", album, err)
	}
	for _, got := range []*source.ArtRef{tr.Art, lib.Tracks[0].Art, album.Tracks[0].Art} {
		if want := hit.Art.Path(); got == nil || got.Path() != want || !strings.Contains(want, "?v=") {
			t.Errorf("art %+v, want path %q", got, want)
		}
	}
	r, typ, err := src.Art(ctx, *tr.Art)
	if err != nil {
		t.Fatal(err)
	}
	_ = r.Close()
	if typ != "image/png" {
		t.Errorf("sidecar art type %q", typ)
	}

	for _, ref := range []source.TrackRef{{Source: "spotify", ID: hit.Ref.ID}, {Source: "local", ID: "x"}, {Source: "local", ID: "424242"}} {
		if _, err := src.Resolve(ctx, ref); !errors.Is(err, source.ErrNotFound) {
			t.Errorf("resolve %+v: %v", ref, err)
		}
	}
	if err := os.RemoveAll(filepath.Join(root, "Bowie")); err != nil {
		t.Fatal(err)
	}
	scanAll(t, st, root)
	if _, err := src.Resolve(ctx, hit.Ref); !errors.Is(err, source.ErrNotFound) {
		t.Errorf("removed track resolves: %v", err)
	}
	if _, err := src.Open(ctx, hit.Ref, 0); !errors.Is(err, source.ErrUnavailable) {
		t.Errorf("open without ffmpeg: %v", err)
	}
}

func ffmpegOrSkip(t *testing.T) string {
	t.Helper()
	p, err := exec.LookPath("ffmpeg")
	if err != nil {
		t.Skip("ffmpeg not installed")
	}
	return p
}

func encodeSine(t *testing.T, ffmpeg, path string, seconds float64) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	out, err := exec.Command(ffmpeg, "-hide_banner", "-loglevel", "error", "-f", "lavfi", "-i",
		"sine=d="+strconv.FormatFloat(seconds, 'f', -1, 64), "-metadata", "title=Tone", "-y", path).CombinedOutput()
	if err != nil {
		t.Fatalf("%v: %s", err, out)
	}
}

const bytesPerSecond = 48000 * 2 * 2

func TestOpenDecodesPCM(t *testing.T) {
	ffmpeg := ffmpegOrSkip(t)
	_, st, root := setup(t)
	src := New(st, ffmpeg)
	encodeSine(t, ffmpeg, filepath.Join(root, "A", "B", "tone.flac"), 2)
	colon := "tone:colon.mp3"
	if runtime.GOOS == "windows" {
		colon = "tone-colon.mp3"
	}
	encodeSine(t, ffmpeg, filepath.Join(root, "A", "B", colon), 2)
	scanAll(t, st, root)
	ctx := t.Context()
	res, err := src.Search(ctx, source.Query{Text: "tone"}, source.Page{Limit: 5})
	if err != nil || len(res.Tracks) != 2 {
		t.Fatalf("search %+v %v", res, err)
	}

	for _, tr := range res.Tracks {
		full := readAllPCM(t, src, tr.Ref, 0)
		if d := abs(len(full) - 2*bytesPerSecond); d > bytesPerSecond/10 {
			t.Errorf("%s: %d PCM bytes, want ~%d", tr.Title, len(full), 2*bytesPerSecond)
		}
		tail := readAllPCM(t, src, tr.Ref, 1500*time.Millisecond)
		if d := abs(len(tail) - bytesPerSecond/2); d > bytesPerSecond/10 {
			t.Errorf("%s: offset read %d bytes, want ~%d", tr.Title, len(tail), bytesPerSecond/2)
		}
	}
}

func readAllPCM(t *testing.T, src *Source, ref source.TrackRef, offset time.Duration) []byte {
	t.Helper()
	r, err := src.Open(t.Context(), ref, offset)
	if err != nil {
		t.Fatal(err)
	}
	defer r.Close()
	b, err := io.ReadAll(r)
	if err != nil {
		t.Fatal(err)
	}
	return b
}

func abs(n int) int {
	if n < 0 {
		return -n
	}
	return n
}

func TestOpenFailureAndEarlyClose(t *testing.T) {
	ffmpeg := ffmpegOrSkip(t)
	_, st, root := setup(t)
	src := New(st, ffmpeg)
	if err := os.WriteFile(filepath.Join(root, "Bad.mp3"), []byte("this is not audio at all"), 0o644); err != nil {
		t.Fatal(err)
	}
	encodeSine(t, ffmpeg, filepath.Join(root, "long", "long.flac"), 30)
	scanAll(t, st, root)
	ctx := t.Context()

	bad, _ := src.Search(ctx, source.Query{Text: "bad"}, source.Page{Limit: 1})
	r, err := src.Open(ctx, bad.Tracks[0].Ref, 0)
	if err != nil {
		t.Fatal(err)
	}
	_, err = io.ReadAll(r)
	_ = r.Close()
	if err == nil {
		t.Error("decoding a file with no audio frames succeeded")
	}

	long, _ := src.Search(ctx, source.Query{Text: "tone"}, source.Page{Limit: 1})
	before := runtime.NumGoroutine()
	for range 5 {
		r, err := src.Open(ctx, long.Tracks[0].Ref, 0)
		if err != nil {
			t.Fatal(err)
		}
		buf := make([]byte, 4096)
		if _, err := io.ReadFull(r, buf); err != nil {
			t.Fatal(err)
		}
		if err := r.Close(); err != nil {
			t.Fatal(err)
		}
		if err := r.Close(); err != nil {
			t.Fatal(err)
		}
		if !r.(*decode.Decoder).Reaped() {
			t.Fatal("ffmpeg not reaped after Close")
		}
	}

	cctx, cancel := context.WithCancel(ctx)
	r, err = src.Open(cctx, long.Tracks[0].Ref, 0)
	if err != nil {
		t.Fatal(err)
	}
	cancel()
	if _, err := io.ReadAll(r); err == nil {
		t.Error("cancelled decode ended cleanly")
	}
	_ = r.Close()

	time.Sleep(100 * time.Millisecond)
	if after := runtime.NumGoroutine(); after > before+2 {
		t.Errorf("goroutines grew from %d to %d", before, after)
	}
}
