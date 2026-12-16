// Command precompress writes smaller .br and .gz siblings of compressible files.
package main

import (
	"bytes"
	"compress/gzip"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"strings"

	"github.com/andybalholm/brotli"
)

const minSize = 1 << 10

var compressible = map[string]bool{
	".js": true, ".mjs": true, ".wasm": true, ".json": true, ".html": true,
	".css": true, ".svg": true, ".txt": true, ".otf": true, ".ttf": true,
	".map": true, ".frag": true,
}

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintln(os.Stderr, "usage: precompress <dir>")
		os.Exit(2)
	}
	n, err := precompress(os.Args[1])
	if err != nil {
		fmt.Fprintln(os.Stderr, "precompress:", err)
		os.Exit(1)
	}
	fmt.Printf("precompressed %d files\n", n)
}

func precompress(root string) (int, error) {
	count := 0
	err := filepath.WalkDir(root, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() || !shouldCompress(d.Name()) {
			return nil
		}
		data, err := os.ReadFile(path)
		if err != nil {
			return err
		}
		if len(data) < minSize {
			return removeSiblings(path)
		}
		wrote := false
		for _, enc := range []struct {
			suffix string
			encode func([]byte) ([]byte, error)
		}{{".br", encodeBrotli}, {".gz", encodeGzip}} {
			out, err := enc.encode(data)
			if err != nil {
				return fmt.Errorf("%s: %w", path, err)
			}
			target := path + enc.suffix
			if len(out) >= len(data) {
				if err := removeIfExists(target); err != nil {
					return err
				}
				continue
			}
			if err := os.WriteFile(target, out, 0o644); err != nil {
				return err
			}
			wrote = true
		}
		if wrote {
			count++
		}
		return nil
	})
	return count, err
}

func removeSiblings(path string) error {
	return errors.Join(removeIfExists(path+".br"), removeIfExists(path+".gz"))
}

func removeIfExists(path string) error {
	if err := os.Remove(path); err != nil && !errors.Is(err, fs.ErrNotExist) {
		return err
	}
	return nil
}

func shouldCompress(name string) bool {
	if strings.HasSuffix(name, ".br") || strings.HasSuffix(name, ".gz") {
		return false
	}
	return compressible[strings.ToLower(filepath.Ext(name))] || strings.HasPrefix(name, "NOTICES")
}

func encodeBrotli(data []byte) ([]byte, error) {
	return encode(data, func(w io.Writer) io.WriteCloser {
		return brotli.NewWriterLevel(w, brotli.BestCompression)
	})
}

func encodeGzip(data []byte) ([]byte, error) {
	return encode(data, func(w io.Writer) io.WriteCloser {
		zw, _ := gzip.NewWriterLevel(w, gzip.BestCompression)
		return zw
	})
}

func encode(data []byte, newWriter func(io.Writer) io.WriteCloser) ([]byte, error) {
	var buf bytes.Buffer
	w := newWriter(&buf)
	if _, err := w.Write(data); err != nil {
		return nil, err
	}
	if err := w.Close(); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}
