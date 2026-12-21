// Package web serves the embedded Flutter web client.
package web

import (
	"bytes"
	"crypto/sha256"
	"embed"
	"encoding/hex"
	"io"
	"io/fs"
	"mime"
	"net/http"
	"path"
	"regexp"
	"strconv"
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

// BuildID returns the id stamped on the client build in files, or "" when it has none.
func BuildID(files fs.FS) string {
	data, err := fs.ReadFile(files, "build-id")
	if err != nil {
		return ""
	}
	return strings.TrimSpace(string(data))
}

var noCacheFiles = map[string]bool{
	shellName:                   true,
	"flutter_bootstrap.js":      true,
	"flutter_service_worker.js": true,
	"manifest.json":             true,
	"precache_manifest.json":    true,
	"version.json":              true,
}

// Pinned because a host's MIME database can override Go's built-in table.
var contentTypes = map[string]string{
	".wasm": "application/wasm",
	".mjs":  "text/javascript; charset=utf-8",
	".js":   "text/javascript; charset=utf-8",
	".json": "application/json",
	".html": "text/html; charset=utf-8",
}

var contentHashed = regexp.MustCompile(`\.[0-9a-f]{8}(\.[^./]+)?$`)

const (
	cacheImmutable = "public, max-age=31536000, immutable"
	cacheShort     = "public, max-age=300"
)

var reservedPrefixes = []string{"/ws/", "/api/", "/rooms/", "/art/", "/debug/"}

// Guard sets isolation headers, allows GET and HEAD, and 404s reserved paths.
func Guard(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		header := w.Header()
		header.Set("Cross-Origin-Opener-Policy", "same-origin")
		header.Set("Cross-Origin-Embedder-Policy", "require-corp")
		header.Set("Cross-Origin-Resource-Policy", "same-origin")
		header.Set("Referrer-Policy", "no-referrer")

		if isReserved(path.Clean("/" + r.URL.Path)) {
			http.NotFound(w, r)
			return
		}
		if r.Method != http.MethodGet && r.Method != http.MethodHead {
			header.Set("Allow", "GET, HEAD")
			http.Error(w, http.StatusText(http.StatusMethodNotAllowed), http.StatusMethodNotAllowed)
			return
		}
		next.ServeHTTP(w, r)
	})
}

// NewHandler serves files as a single-page app: real files as themselves,
// extensionless paths as the shell, and everything else as 404.
func NewHandler(files fs.FS) http.Handler {
	return Guard(&handler{files: files, index: indexFiles(files)})
}

type handler struct {
	files fs.FS
	index map[string]*entry
}

type entry struct {
	etag        string
	contentType string
	variants    []variant
}

type variant struct {
	encoding string
	name     string
	etag     string
	size     int64
}

var encodings = []struct{ name, suffix string }{
	{"br", ".br"},
	{"gzip", ".gz"},
}

func indexFiles(files fs.FS) map[string]*entry {
	index := map[string]*entry{}
	_ = fs.WalkDir(files, ".", func(name string, d fs.DirEntry, err error) error {
		if err != nil || d.IsDir() || isVariant(name) {
			return nil
		}
		sum, head, _, err := digest(files, name)
		if err != nil {
			return nil
		}
		e := &entry{etag: `"` + sum + `"`, contentType: contentType(name, head)}
		for _, enc := range encodings {
			if vsum, _, size, err := digest(files, name+enc.suffix); err == nil {
				e.variants = append(e.variants, variant{
					encoding: enc.name,
					name:     name + enc.suffix,
					etag:     `"` + vsum + "-" + enc.name + `"`,
					size:     size,
				})
			}
		}
		index[name] = e
		return nil
	})
	return index
}

func isVariant(name string) bool {
	return strings.HasSuffix(name, ".br") || strings.HasSuffix(name, ".gz")
}

func digest(files fs.FS, name string) (sum string, head []byte, size int64, err error) {
	f, err := files.Open(name)
	if err != nil {
		return "", nil, 0, err
	}
	defer f.Close()
	var sniff bytes.Buffer
	h := sha256.New()
	size, err = io.Copy(io.MultiWriter(h, &limitedWriter{&sniff, 512}), f)
	if err != nil {
		return "", nil, 0, err
	}
	return hex.EncodeToString(h.Sum(nil)[:8]), sniff.Bytes(), size, nil
}

type limitedWriter struct {
	buf *bytes.Buffer
	n   int
}

func (l *limitedWriter) Write(p []byte) (int, error) {
	if room := l.n - l.buf.Len(); room > 0 {
		l.buf.Write(p[:min(room, len(p))])
	}
	return len(p), nil
}

func (h *handler) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	name := strings.TrimPrefix(path.Clean("/"+r.URL.Path), "/")
	if name == "" || name == shellName {
		h.serveShell(w, r)
		return
	}
	if e, ok := h.index[name]; ok {
		h.serveFile(w, r, name, e)
		return
	}
	if path.Ext(name) != "" {
		http.NotFound(w, r)
		return
	}
	h.serveShell(w, r)
}

func (h *handler) serveShell(w http.ResponseWriter, r *http.Request) {
	e, ok := h.index[shellName]
	if !ok {
		w.Header().Set("Cache-Control", "no-store")
		http.Error(w, "web client not built; run make build", http.StatusServiceUnavailable)
		return
	}
	h.serveFile(w, r, shellName, e)
}

func (h *handler) serveFile(w http.ResponseWriter, r *http.Request, name string, e *entry) {
	header := w.Header()
	if len(e.variants) > 0 {
		header.Add("Vary", "Accept-Encoding")
	}
	v, ok := negotiate(r.Header.Values("Accept-Encoding"), e.variants)
	if !ok {
		http.Error(w, "no acceptable content encoding", http.StatusNotAcceptable)
		return
	}
	header.Set("Content-Type", e.contentType)
	header.Set("Cache-Control", cacheControl(name))

	if v == nil {
		header.Set("ETag", e.etag)
		h.serveIdentity(w, r, name)
		return
	}
	header.Set("ETag", v.etag)
	h.serveEncoded(w, r, v)
}

func (h *handler) serveIdentity(w http.ResponseWriter, r *http.Request, name string) {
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
	http.ServeContent(w, r, name, time.Time{}, content)
}

// serveEncoded ignores Range.
func (h *handler) serveEncoded(w http.ResponseWriter, r *http.Request, v *variant) {
	header := w.Header()
	if im := r.Header.Values("If-Match"); len(im) > 0 && !etagMatches(im, v.etag, true) {
		header.Set("Cache-Control", "no-store")
		http.Error(w, http.StatusText(http.StatusPreconditionFailed), http.StatusPreconditionFailed)
		return
	}
	if etagMatches(r.Header.Values("If-None-Match"), v.etag, false) {
		header.Del("Content-Type")
		w.WriteHeader(http.StatusNotModified)
		return
	}
	f, err := h.files.Open(v.name)
	if err != nil {
		http.Error(w, http.StatusText(http.StatusInternalServerError), http.StatusInternalServerError)
		return
	}
	defer f.Close()
	header.Set("Content-Encoding", v.encoding)
	header.Set("Content-Length", strconv.FormatInt(v.size, 10))
	header.Set("Accept-Ranges", "none")
	w.WriteHeader(http.StatusOK)
	if r.Method != http.MethodHead {
		_, _ = io.Copy(w, f)
	}
}

func etagMatches(values []string, etag string, strong bool) bool {
	for _, value := range values {
		if strings.TrimSpace(value) == "*" {
			return true
		}
		for rest := value; ; {
			rest = strings.TrimLeft(rest, " \t,")
			weak := strings.HasPrefix(rest, "W/")
			rest = strings.TrimPrefix(rest, "W/")
			if !strings.HasPrefix(rest, `"`) {
				break
			}
			end := strings.IndexByte(rest[1:], '"')
			if end < 0 {
				break
			}
			if rest[:end+2] == etag && (!strong || !weak) {
				return true
			}
			rest = rest[end+2:]
		}
	}
	return false
}

// negotiate returns nil for identity and false when nothing is acceptable.
func negotiate(accept []string, variants []variant) (*variant, bool) {
	if len(accept) == 0 {
		return nil, true
	}
	q, star, hasStar := parseAcceptEncoding(accept)
	var best *variant
	bestQ := 0.0
	for i := range variants {
		vq, ok := q[variants[i].encoding]
		if !ok && hasStar {
			vq = star
		}
		if vq > bestQ {
			best, bestQ = &variants[i], vq
		}
	}
	identityQ, ok := q["identity"]
	if !ok {
		identityQ = 1
		if hasStar && star == 0 {
			identityQ = 0
		}
	}
	if best != nil && bestQ >= identityQ {
		return best, true
	}
	if identityQ > 0 {
		return nil, true
	}
	return nil, false
}

func parseAcceptEncoding(values []string) (q map[string]float64, star float64, hasStar bool) {
	q = map[string]float64{}
	for _, value := range values {
		for item := range strings.SplitSeq(value, ",") {
			coding, params, _ := strings.Cut(item, ";")
			coding = strings.ToLower(strings.TrimSpace(coding))
			if coding == "" {
				continue
			}
			if coding == "x-gzip" {
				coding = "gzip"
			}
			weight := 1.0
			for param := range strings.SplitSeq(params, ";") {
				k, v, _ := strings.Cut(strings.TrimSpace(param), "=")
				if strings.EqualFold(k, "q") {
					f, err := strconv.ParseFloat(strings.TrimSpace(v), 64)
					if err != nil || f < 0 || f > 1 {
						f = 0
					}
					weight = f
				}
			}
			if coding == "*" {
				star, hasStar = weight, true
				continue
			}
			q[coding] = weight
		}
	}
	return q, star, hasStar
}

func contentType(name string, head []byte) string {
	ext := path.Ext(name)
	if ct, ok := contentTypes[ext]; ok {
		return ct
	}
	if ct := mime.TypeByExtension(ext); ct != "" {
		return ct
	}
	return http.DetectContentType(head)
}

func cacheControl(name string) string {
	switch {
	case noCacheFiles[name]:
		return "no-cache"
	case !strings.HasPrefix(name, "canvaskit/") && contentHashed.MatchString(path.Base(name)):
		return cacheImmutable
	default:
		return cacheShort
	}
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
