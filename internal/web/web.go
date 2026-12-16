// Package web serves the embedded Flutter web client.
package web

import (
	"bytes"
	"embed"
	"io"
	"io/fs"
	"net/http"
	"path"
	"strings"
	"time"
)

//go:embed all:dist
var embedded embed.FS

const shellName = "index.html"

// Dist returns the embedded client build, rooted at the build directory.
func Dist() fs.FS {
	sub, err := fs.Sub(embedded, "dist")
	if err != nil {
		panic(err)
	}
	return sub
}

// HasClient reports whether files contains a built client.
func HasClient(files fs.FS) bool {
	info, err := fs.Stat(files, shellName)
	return err == nil && !info.IsDir()
}

var noCacheFiles = map[string]bool{
	shellName:                   true,
	"flutter_bootstrap.js":      true,
	"flutter_service_worker.js": true,
	"manifest.json":             true,
	"precache_manifest.json":    true,
	"version.json":              true,
}

// The system MIME database can override Go's table on Linux hosts, so the
// types the Flutter loader depends on are pinned.
var contentTypes = map[string]string{
	".wasm": "application/wasm",
	".mjs":  "text/javascript; charset=utf-8",
	".js":   "text/javascript; charset=utf-8",
	".json": "application/json",
	".html": "text/html; charset=utf-8",
}

var reservedPrefixes = []string{"/ws/", "/api/", "/rooms/", "/art/", "/debug/"}

// NewHandler serves files as a single-page app: real files as themselves,
// extensionless paths as the shell, and everything else as 404.
func NewHandler(files fs.FS) http.Handler {
	return &handler{files: files}
}

type handler struct {
	files fs.FS
}

func (h *handler) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	header := w.Header()
	header.Set("Cross-Origin-Opener-Policy", "same-origin")
	header.Set("Cross-Origin-Embedder-Policy", "credentialless")

	if r.Method != http.MethodGet && r.Method != http.MethodHead {
		header.Set("Allow", "GET, HEAD")
		http.Error(w, http.StatusText(http.StatusMethodNotAllowed), http.StatusMethodNotAllowed)
		return
	}

	urlPath := path.Clean("/" + r.URL.Path)
	if isReserved(urlPath) {
		http.NotFound(w, r)
		return
	}

	name := strings.TrimPrefix(urlPath, "/")
	if name == "" || name == shellName {
		h.serveShell(w, r)
		return
	}
	if info, err := fs.Stat(h.files, name); err == nil && !info.IsDir() {
		h.serveFile(w, r, name, info.ModTime())
		return
	}
	if path.Ext(name) != "" {
		http.NotFound(w, r)
		return
	}
	h.serveShell(w, r)
}

func (h *handler) serveShell(w http.ResponseWriter, r *http.Request) {
	info, err := fs.Stat(h.files, shellName)
	if err != nil {
		w.Header().Set("Cache-Control", "no-store")
		http.Error(w, "web client not built; run make build", http.StatusServiceUnavailable)
		return
	}
	h.serveFile(w, r, shellName, info.ModTime())
}

func (h *handler) serveFile(w http.ResponseWriter, r *http.Request, name string, modTime time.Time) {
	f, err := h.files.Open(name)
	if err != nil {
		http.Error(w, http.StatusText(http.StatusInternalServerError), http.StatusInternalServerError)
		return
	}
	defer f.Close()
	content, err := seekable(f)
	if err != nil {
		http.Error(w, http.StatusText(http.StatusInternalServerError), http.StatusInternalServerError)
		return
	}
	header := w.Header()
	if ct, ok := contentTypes[path.Ext(name)]; ok {
		header.Set("Content-Type", ct)
	}
	if noCacheFiles[name] {
		header.Set("Cache-Control", "no-cache")
	} else {
		header.Set("Cache-Control", "public, max-age=300")
	}
	http.ServeContent(w, r, name, modTime, content)
}

func seekable(f fs.File) (io.ReadSeeker, error) {
	if rs, ok := f.(io.ReadSeeker); ok {
		return rs, nil
	}
	data, err := io.ReadAll(f)
	if err != nil {
		return nil, err
	}
	return bytes.NewReader(data), nil
}

func isReserved(urlPath string) bool {
	for _, prefix := range reservedPrefixes {
		if strings.HasPrefix(urlPath+"/", prefix) {
			return true
		}
	}
	return false
}
