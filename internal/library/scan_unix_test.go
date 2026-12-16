//go:build unix

package library

import (
	"os"
	"path/filepath"
	"syscall"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/library/fixture"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func TestFIFOScopeDoesNotBlock(t *testing.T) {
	root := t.TempDir()
	st := openStore(t)
	s := NewScanner(st, []string{root}, quiet)
	fifo := filepath.Join(root, "pipe.mp3")
	if err := syscall.Mkfifo(fifo, 0o644); err != nil {
		t.Skip(err)
	}
	done := make(chan Result, 1)
	go func() { done <- scan(t, s, fifo) }()
	select {
	case r := <-done:
		if r.Added != 0 || r.Failed != 0 {
			t.Errorf("fifo scanned as a track: %+v", r)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("scanning a FIFO blocked")
	}
}

func TestUnreadableAlbumDirKeepsArt(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("root ignores permissions")
	}
	root := t.TempDir()
	st := openStore(t)
	s := NewScanner(st, []string{root}, quiet)
	track := write(t, root, fixture.Track{Path: "A/B/01.mp3", Title: "1", Artist: "A", Album: "B"})
	cover := filepath.Join(root, "A", "B", "cover.jpg")
	if err := os.WriteFile(cover, []byte{0xff, 0xd8}, 0o644); err != nil {
		t.Fatal(err)
	}
	scan(t, s, root)
	dir := filepath.Dir(cover)
	if err := os.Chmod(dir, 0o300); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.Chmod(dir, 0o755) })
	scan(t, s, root)
	if got := artOf(t, st, track); got != cover {
		t.Fatalf("art %q after the album dir became unreadable, want %q", got, cover)
	}
}

func TestProbeSkipsUnreadableFiles(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("root ignores permissions")
	}
	st := openStore(t)
	ctx := t.Context()
	path := filepath.Join(t.TempDir(), "a.opus")
	if err := os.WriteFile(path, []byte("x"), 0o000); err != nil {
		t.Fatal(err)
	}
	id, err := st.UpsertTrack(ctx, db.UpsertTrackParams{Source: Source, SourceRef: path, Title: "A", Now: 1})
	if err != nil {
		t.Fatal(err)
	}
	if err := st.UpsertLocalFile(ctx, db.UpsertLocalFileParams{Path: path, TrackID: id, Size: 1, MtimeNs: 1, NeedsProbe: 1, ScannedAt: 1}); err != nil {
		t.Fatal(err)
	}
	p := &prober{st: st, ffprobe: "/nonexistent/ffprobe", workers: 1, log: quiet, attempts: map[string]int{}}
	for range probeAttempts + 1 {
		if _, err := p.drainOnce(ctx, ""); err != nil {
			t.Fatal(err)
		}
	}
	if f, err := st.GetLocalFile(ctx, path); err != nil || f.NeedsProbe != 1 {
		t.Fatalf("unreadable file dropped from the probe queue: %+v %v", f, err)
	}
}

func TestMultiDirAlbumArtSkipsUnreadableDir(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("root ignores permissions")
	}
	root := t.TempDir()
	st := openStore(t)
	s := NewScanner(st, []string{root}, quiet)
	write(t, root, fixture.Track{Path: "A/B/CD1/01.mp3", Title: "1", Artist: "A", Album: "B", DiscNo: 1})
	second := write(t, root, fixture.Track{Path: "A/B/CD2/01.mp3", Title: "2", Artist: "A", Album: "B", DiscNo: 2})
	cover := filepath.Join(root, "A", "B", "CD2", "cover.jpg")
	if err := os.WriteFile(cover, []byte{0xff, 0xd8}, 0o644); err != nil {
		t.Fatal(err)
	}
	scan(t, s, root)
	cd1 := filepath.Join(root, "A", "B", "CD1")
	if err := os.Chmod(cd1, 0o300); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.Chmod(cd1, 0o755) })
	front := filepath.Join(filepath.Dir(cover), "front.png")
	if err := os.Rename(cover, front); err != nil {
		t.Fatal(err)
	}
	scan(t, s, root)
	if got := artOf(t, st, second); got != front {
		t.Fatalf("art %q, want %q", got, front)
	}
}

func TestProbeSkipsFIFO(t *testing.T) {
	st := openStore(t)
	ctx := t.Context()
	path := filepath.Join(t.TempDir(), "a.opus")
	if err := syscall.Mkfifo(path, 0o644); err != nil {
		t.Skip(err)
	}
	id, err := st.UpsertTrack(ctx, db.UpsertTrackParams{Source: Source, SourceRef: path, Title: "A", Now: 1})
	if err != nil {
		t.Fatal(err)
	}
	if err := st.UpsertLocalFile(ctx, db.UpsertLocalFileParams{Path: path, TrackID: id, Size: 1, MtimeNs: 1, NeedsProbe: 1, ScannedAt: 1}); err != nil {
		t.Fatal(err)
	}
	p := &prober{st: st, ffprobe: "/nonexistent/ffprobe", workers: 1, log: quiet, attempts: map[string]int{}}
	done := make(chan error, 1)
	go func() { _, err := p.drainOnce(ctx, ""); done <- err }()
	select {
	case err := <-done:
		if err != nil {
			t.Fatal(err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("probing a FIFO blocked")
	}
	if p.attempts[path] != 0 {
		t.Fatalf("FIFO used %d probe attempts", p.attempts[path])
	}
}
