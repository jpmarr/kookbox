package main

import (
	"bytes"
	"compress/gzip"
	"crypto/rand"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/andybalholm/brotli"
)

func TestPrecompress(t *testing.T) {
	dir := t.TempDir()
	big := []byte(strings.Repeat("export const x = 1;\n", 200))
	random := make([]byte, 4096)
	_, _ = rand.Read(random)
	files := map[string][]byte{
		"main.dart.a1b2c3d4.mjs":  big,
		"assets/NOTICES":          big,
		"small.js":                []byte("tiny"),
		"icon.png":                big,
		"noise.wasm":              random,
		"already.js.gz":           big,
		"canvaskit/skwasm.js":     big,
		"canvaskit/skwasm.js.old": big,
	}
	for name, data := range files {
		path := filepath.Join(dir, name)
		if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(path, data, 0o644); err != nil {
			t.Fatal(err)
		}
	}

	for run := range 2 {
		n, err := precompress(dir)
		if err != nil {
			t.Fatal(err)
		}
		if n != 3 {
			t.Errorf("run %d: compressed %d files, want 3", run, n)
		}
	}

	for _, name := range []string{"main.dart.a1b2c3d4.mjs", "assets/NOTICES", "canvaskit/skwasm.js"} {
		checkRoundTrip(t, filepath.Join(dir, name), big)
	}

	shrunk := filepath.Join(dir, "main.dart.a1b2c3d4.mjs")
	if err := os.WriteFile(shrunk, []byte("tiny"), 0o644); err != nil {
		t.Fatal(err)
	}
	if _, err := precompress(dir); err != nil {
		t.Fatal(err)
	}
	for _, suffix := range []string{".br", ".gz"} {
		if _, err := os.Stat(shrunk + suffix); err == nil {
			t.Errorf("stale %s left after the source shrank", suffix)
		}
	}
	for _, name := range []string{"small.js", "icon.png", "noise.wasm", "already.js.gz", "canvaskit/skwasm.js.old"} {
		for _, suffix := range []string{".br", ".gz"} {
			if _, err := os.Stat(filepath.Join(dir, name+suffix)); err == nil {
				t.Errorf("%s%s should not exist", name, suffix)
			}
		}
	}
}

func checkRoundTrip(t *testing.T, path string, want []byte) {
	t.Helper()
	br, err := os.ReadFile(path + ".br")
	if err != nil {
		t.Fatal(err)
	}
	got, err := io.ReadAll(brotli.NewReader(bytes.NewReader(br)))
	if err != nil || !bytes.Equal(got, want) {
		t.Errorf("%s.br does not round-trip: %v", path, err)
	}
	gz, err := os.ReadFile(path + ".gz")
	if err != nil {
		t.Fatal(err)
	}
	zr, err := gzip.NewReader(bytes.NewReader(gz))
	if err != nil {
		t.Fatal(err)
	}
	got, err = io.ReadAll(zr)
	if err != nil || !bytes.Equal(got, want) {
		t.Errorf("%s.gz does not round-trip: %v", path, err)
	}
}
