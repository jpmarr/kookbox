package library

import (
	"cmp"
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"errors"
	"io/fs"
	"log/slog"
	"os"
	"path/filepath"
	"runtime"
	"slices"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

// Source is the tracks.source value for local files.
const Source = "local"

const batchSize = 500

var (
	audioExts = map[string]bool{".mp3": true, ".flac": true, ".ogg": true, ".oga": true, ".opus": true, ".m4a": true, ".mp4": true}
	imageExts = map[string]bool{".jpg": true, ".jpeg": true, ".png": true}
	coverStem = map[string]bool{"cover": true, "folder": true, "front": true}
)

// Result counts what one scan changed.
type Result struct {
	Added, Updated, Removed, Unchanged, Failed int
	NeedsProbe                                 int
	ArtChanged                                 int
	// Retry lists files that changed while being read.
	Retry []string
	// Albums is the net change in tracks per album id; 0 holds tracks without an album.
	Albums map[int64]AlbumDelta
}

// AlbumDelta is how many tracks an album gained, negative when it lost them.
type AlbumDelta struct {
	Tracks        int
	Album, Artist string
	mixedArtists  bool
}

func (r *Result) album(id int64, d AlbumDelta) {
	if r.Albums == nil {
		r.Albums = map[int64]AlbumDelta{}
	}
	cur := r.Albums[id]
	cur.Tracks += d.Tracks
	cur.Album = cmp.Or(cur.Album, d.Album)
	cur.mixedArtists = cur.mixedArtists || d.mixedArtists || (cur.Artist != "" && d.Artist != "" && cur.Artist != d.Artist)
	if cur.mixedArtists {
		cur.Artist = ""
	} else {
		cur.Artist = cmp.Or(cur.Artist, d.Artist)
	}
	r.Albums[id] = cur
}

// Changed reports whether the scan altered the library.
func (r Result) Changed() bool { return r.Added+r.Updated+r.Removed+r.ArtChanged > 0 }

type fileStat struct {
	size    int64
	mtimeNs int64
}

type scanned struct {
	path string
	stat fileStat
	meta Meta
}

// Scanner indexes audio files under a set of roots into the store.
type Scanner struct {
	st      *store.Store
	roots   []string
	workers int
	now     func() time.Time
	log     *slog.Logger
	mu      sync.Mutex
}

// NewScanner returns a scanner for the given absolute, cleaned roots.
func NewScanner(st *store.Store, roots []string, log *slog.Logger) *Scanner {
	return &Scanner{st: st, roots: roots, workers: runtime.NumCPU(), now: time.Now, log: log}
}

// Scan reconciles each scope (a root, a directory or a file below a root) with the store.
func (s *Scanner) Scan(ctx context.Context, scopes ...string) (Result, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	var total Result
	for _, scope := range coalesceScopes(scopes) {
		root := s.rootOf(scope)
		if root == "" {
			continue
		}
		r, err := s.scanScope(ctx, root, scope)
		total.add(r)
		if err != nil {
			return total, err
		}
	}
	return total, nil
}

// PruneOutsideRoots tombstones indexed files that no longer sit under any configured root.
func (s *Scanner) PruneOutsideRoots(ctx context.Context) (Result, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	var res Result
	paths, err := s.st.ListLocalFilePaths(ctx)
	if err != nil {
		return res, err
	}
	var outside []string
	for _, p := range paths {
		if s.rootOf(p) == "" {
			outside = append(outside, p)
		}
	}
	touched := map[int64]bool{}
	if err := s.removeAll(ctx, outside, touched, &res); err != nil {
		return res, err
	}
	res.Removed = len(outside)
	res.ArtChanged, err = s.refreshArt(ctx, touched)
	return res, err
}

func (r *Result) add(o Result) {
	r.Added += o.Added
	r.Updated += o.Updated
	r.Removed += o.Removed
	r.Unchanged += o.Unchanged
	r.Failed += o.Failed
	r.NeedsProbe += o.NeedsProbe
	r.ArtChanged += o.ArtChanged
	r.Retry = append(r.Retry, o.Retry...)
	for id, d := range o.Albums {
		r.album(id, d)
	}
}

func (s *Scanner) rootOf(path string) string { return rootFor(s.roots, path) }

func rootFor(roots []string, path string) string {
	for _, r := range roots {
		if path == r || strings.HasPrefix(path, r+string(filepath.Separator)) {
			return r
		}
	}
	return ""
}

func coalesceScopes(scopes []string) []string {
	sorted := append([]string(nil), scopes...)
	sort.Strings(sorted)
	var out []string
	for _, p := range sorted {
		if n := len(out); n > 0 && (p == out[n-1] || strings.HasPrefix(p, out[n-1]+string(filepath.Separator))) {
			continue
		}
		out = append(out, p)
	}
	return out
}

func rangeOf(dir string) (lo, hi string) {
	sep := string(filepath.Separator)
	return dir + sep, dir + string(rune(filepath.Separator)+1)
}

func (s *Scanner) scanScope(ctx context.Context, root, scope string) (Result, error) {
	var res Result
	files, failed, scopeOK := walkScope(root, scope)
	known, err := s.knownFiles(ctx, scope)
	if err != nil {
		return res, err
	}
	work, removed := diffFiles(files, known, failed, scopeOK)
	res.Unchanged = len(files) - len(work)

	touched := map[int64]bool{}
	artScope := scope
	if !isDir(scope) {
		artScope = filepath.Dir(scope)
	}
	if isDir(scope) || isImage(scope) {
		if err := s.touchAlbumsIn(ctx, artScope, touched); err != nil {
			return res, err
		}
	}
	if err := s.ingest(ctx, root, work, known, touched, &res); err != nil {
		return res, err
	}
	if err := ctx.Err(); err != nil {
		return res, err
	}
	if err := s.removeAll(ctx, removed, touched, &res); err != nil {
		return res, err
	}
	res.Removed += len(removed)
	res.ArtChanged, err = s.refreshArt(ctx, touched)
	return res, err
}

func diffFiles(files, known map[string]fileStat, failed failures, scopeOK bool) (work, removed []string) {
	for path, st := range files {
		if k, ok := known[path]; !ok || k != st {
			work = append(work, path)
		}
	}
	sort.Strings(work)
	if scopeOK {
		for path := range known {
			if _, ok := files[path]; !ok && !failed.covers(path) {
				removed = append(removed, path)
			}
		}
		sort.Strings(removed)
	}
	return work, removed
}

func (s *Scanner) ingest(ctx context.Context, root string, work []string, known map[string]fileStat, touched map[int64]bool, res *Result) error {
	results := s.readAll(ctx, root, work)
	defer drain(results)
	cache := map[string]int64{}
	batch := make([]scanned, 0, batchSize)
	flush := func() error {
		if len(batch) == 0 {
			return nil
		}
		var staged Result
		err := s.st.InTx(ctx, func(q *db.Queries) error {
			for _, f := range batch {
				if err := s.upsert(ctx, q, f, known, cache, touched, &staged); err != nil {
					return err
				}
			}
			return nil
		})
		batch = batch[:0]
		if err == nil {
			res.add(staged)
		}
		return err
	}
	for r := range results {
		switch {
		case r.err != nil:
			res.Failed++
			s.log.Warn("library: read failed", "path", r.path, "err", r.err)
		case r.changed:
			res.Retry = append(res.Retry, r.path)
		default:
			if r.meta.TagErr != nil {
				s.log.Debug("library: unreadable tags, using folder names", "path", r.path, "err", r.meta.TagErr)
			}
			batch = append(batch, scanned{path: r.path, stat: r.stat, meta: r.meta})
			if len(batch) == batchSize {
				if err := flush(); err != nil {
					return err
				}
			}
		}
	}
	return flush()
}

func (s *Scanner) removeAll(ctx context.Context, removed []string, touched map[int64]bool, res *Result) error {
	if len(removed) == 0 {
		return nil
	}
	var staged Result
	err := s.st.InTx(ctx, func(q *db.Queries) error {
		for _, path := range removed {
			if err := s.remove(ctx, q, path, touched, &staged); err != nil {
				return err
			}
		}
		return nil
	})
	if err == nil {
		res.add(staged)
	}
	return err
}

func drain[T any](ch <-chan T) {
	for range ch {
	}
}

type failures struct {
	dirs  []string
	files map[string]bool
}

func (f failures) add(path string, dir bool) failures {
	if dir {
		f.dirs = append(f.dirs, path)
		return f
	}
	if f.files == nil {
		f.files = map[string]bool{}
	}
	f.files[path] = true
	return f
}

func (f failures) covers(path string) bool {
	if f.files[path] {
		return true
	}
	for _, d := range f.dirs {
		if path == d || strings.HasPrefix(path, d+string(filepath.Separator)) {
			return true
		}
	}
	return false
}

// scopeOK is false when nothing may be removed: the root is missing or unreadable, or the walk was cut short.
func walkScope(root, scope string) (files map[string]fileStat, failed failures, scopeOK bool) {
	files = map[string]fileStat{}
	if _, err := os.Stat(root); err != nil || hidden(root, scope) {
		return files, failed, false
	}
	info, err := os.Stat(scope)
	switch {
	case errors.Is(err, fs.ErrNotExist):
		return files, failed, true
	case err != nil:
		return files, failed, false
	case !info.IsDir():
		if isAudio(scope) && info.Mode().IsRegular() {
			files[scope] = statOf(info)
		}
		return files, failed, true
	}
	err = filepath.WalkDir(scope, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			if path == scope {
				return err
			}
			isDir := d == nil || d.IsDir()
			failed = failed.add(path, isDir)
			if isDir {
				return fs.SkipDir
			}
			return nil
		}
		if path != scope && strings.HasPrefix(d.Name(), ".") {
			if d.IsDir() {
				return fs.SkipDir
			}
			return nil
		}
		if d.IsDir() || !isAudio(path) {
			return nil
		}
		info, err := os.Stat(path)
		switch {
		case errors.Is(err, fs.ErrNotExist):
		case err != nil:
			failed = failed.add(path, false)
		case info.Mode().IsRegular():
			files[path] = statOf(info)
		}
		return nil
	})
	return files, failed, err == nil
}

func hidden(root, path string) bool {
	rel, err := filepath.Rel(root, path)
	if err != nil || rel == "." {
		return false
	}
	for _, part := range strings.Split(rel, string(filepath.Separator)) {
		if strings.HasPrefix(part, ".") {
			return true
		}
	}
	return false
}

func isDir(path string) bool {
	info, err := os.Stat(path)
	return err == nil && info.IsDir()
}

func isImage(path string) bool {
	return imageExts[strings.ToLower(filepath.Ext(path))]
}

func isAudio(path string) bool {
	return audioExts[strings.ToLower(filepath.Ext(path))]
}

func statOf(info fs.FileInfo) fileStat {
	return fileStat{size: info.Size(), mtimeNs: info.ModTime().UnixNano()}
}

func (s *Scanner) knownFiles(ctx context.Context, scope string) (map[string]fileStat, error) {
	out := map[string]fileStat{}
	lo, hi := rangeOf(scope)
	rows, err := s.st.ListLocalFilesInRange(ctx, db.ListLocalFilesInRangeParams{Lo: lo, Hi: hi})
	if err != nil {
		return nil, err
	}
	for _, r := range rows {
		out[r.Path] = fileStat{size: r.Size, mtimeNs: r.MtimeNs}
	}
	if f, err := s.st.GetLocalFile(ctx, scope); err == nil {
		out[f.Path] = fileStat{size: f.Size, mtimeNs: f.MtimeNs}
	} else if !errors.Is(err, sql.ErrNoRows) {
		return nil, err
	}
	return out, nil
}

type readResult struct {
	path    string
	stat    fileStat
	meta    Meta
	err     error
	changed bool
}

func (s *Scanner) readAll(ctx context.Context, root string, paths []string) <-chan readResult {
	jobs := make(chan string)
	out := make(chan readResult, s.workers)
	var wg sync.WaitGroup
	for range s.workers {
		wg.Go(func() {
			for path := range jobs {
				out <- readOne(root, path)
			}
		})
	}
	go func() {
		defer close(jobs)
		for _, p := range paths {
			select {
			case jobs <- p:
			case <-ctx.Done():
				return
			}
		}
	}()
	go func() {
		wg.Wait()
		close(out)
	}()
	return out
}

var afterReadHook func(path string)

func readOne(root, path string) readResult {
	before, err := os.Stat(path)
	if err != nil {
		return readResult{path: path, err: err}
	}
	meta, err := readMeta(root, path)
	if err != nil {
		return readResult{path: path, err: err}
	}
	if afterReadHook != nil {
		afterReadHook(path)
	}
	after, err := os.Stat(path)
	if err != nil || statOf(after) != statOf(before) {
		return readResult{path: path, changed: true}
	}
	return readResult{path: path, stat: statOf(before), meta: meta}
}

func nullInt(v int) sql.NullInt64 {
	return sql.NullInt64{Int64: int64(v), Valid: v > 0}
}

func (s *Scanner) artistID(ctx context.Context, q *db.Queries, name string, cache map[string]int64) (sql.NullInt64, error) {
	key := store.NameKey(name)
	if key == "" {
		return sql.NullInt64{}, nil
	}
	if id, ok := cache["a\x00"+key]; ok {
		return sql.NullInt64{Int64: id, Valid: true}, nil
	}
	id, err := store.PutArtist(ctx, q, name)
	if err != nil {
		return sql.NullInt64{}, err
	}
	cache["a\x00"+key] = id
	return sql.NullInt64{Int64: id, Valid: true}, nil
}

func (s *Scanner) albumID(ctx context.Context, q *db.Queries, artist sql.NullInt64, m Meta, cache map[string]int64) (sql.NullInt64, error) {
	key := store.NameKey(m.Album)
	if key == "" {
		return sql.NullInt64{}, nil
	}
	ck := "l\x00" + strconv.FormatInt(artist.Int64, 10) + "\x00" + key
	_, dated := cache[ck+"\x00dated"]
	if id, ok := cache[ck]; ok && (dated || m.Year == 0) {
		return sql.NullInt64{Int64: id, Valid: true}, nil
	}
	id, err := store.PutAlbum(ctx, q, artist, m.Album, nullInt(m.Year))
	if err != nil {
		return sql.NullInt64{}, err
	}
	cache[ck] = id
	if m.Year > 0 {
		cache[ck+"\x00dated"] = 1
	}
	return sql.NullInt64{Int64: id, Valid: true}, nil
}

func (s *Scanner) upsert(ctx context.Context, q *db.Queries, f scanned, known map[string]fileStat, cache map[string]int64, touched map[int64]bool, res *Result) error {
	m := f.meta
	trackArtist := firstNonEmpty(m.Artist, m.AlbumArtist)
	artist, err := s.artistID(ctx, q, trackArtist, cache)
	if err != nil {
		return err
	}
	albumArtist := artist
	if aa := firstNonEmpty(m.AlbumArtist, m.Artist); aa != trackArtist {
		if albumArtist, err = s.artistID(ctx, q, aa, cache); err != nil {
			return err
		}
	}
	album, err := s.albumID(ctx, q, albumArtist, m, cache)
	if err != nil {
		return err
	}

	_, existed := known[f.path]
	if existed {
		if prev, err := q.GetLocalFile(ctx, f.path); err == nil {
			if t, err := q.GetTrack(ctx, prev.TrackID); err == nil && t.AlbumID.Valid {
				touched[t.AlbumID.Int64] = true
			}
		}
	}

	var isrc sql.NullString
	if m.ISRC != "" {
		isrc = sql.NullString{String: m.ISRC, Valid: true}
	}
	id, err := q.UpsertTrack(ctx, db.UpsertTrackParams{
		Source: Source, SourceRef: f.path, Title: m.Title,
		ArtistID: artist, AlbumID: album, DiscNo: nullInt(m.DiscNo), TrackNo: nullInt(m.TrackNo),
		DurationMs: m.Duration.Milliseconds(), Year: nullInt(m.Year), Isrc: isrc, Now: s.now().UnixMilli(),
	})
	if err != nil {
		return err
	}
	if err := q.UpsertLocalFile(ctx, db.UpsertLocalFileParams{
		Path: f.path, TrackID: id, Size: f.stat.size, MtimeNs: f.stat.mtimeNs,
		HasPicture: boolInt(m.HasPicture), NeedsProbe: boolInt(m.NeedsProbe), ScannedAt: s.now().UnixMilli(),
	}); err != nil {
		return err
	}
	if album.Valid {
		touched[album.Int64] = true
	}
	if m.NeedsProbe {
		res.NeedsProbe++
	}
	if existed {
		res.Updated++
	} else {
		res.Added++
		res.album(album.Int64, AlbumDelta{Tracks: 1, Album: m.Album, Artist: firstNonEmpty(m.AlbumArtist, m.Artist)})
	}
	return nil
}

func (s *Scanner) remove(ctx context.Context, q *db.Queries, path string, touched map[int64]bool, res *Result) error {
	f, err := q.GetLocalFile(ctx, path)
	if errors.Is(err, sql.ErrNoRows) {
		return nil
	}
	if err != nil {
		return err
	}
	var album int64
	if t, err := q.GetTrack(ctx, f.TrackID); err == nil && t.AlbumID.Valid {
		album = t.AlbumID.Int64
		touched[album] = true
	}
	if err := q.RemoveTrack(ctx, db.RemoveTrackParams{ID: f.TrackID, Now: s.now().UnixMilli()}); err != nil {
		return err
	}
	if err := q.DeleteLocalFile(ctx, path); err != nil {
		return err
	}
	res.album(album, AlbumDelta{Tracks: -1})
	return nil
}

func (s *Scanner) touchAlbumsIn(ctx context.Context, dir string, touched map[int64]bool) error {
	lo, hi := rangeOf(dir)
	ids, err := s.st.ListAlbumsInRange(ctx, db.ListAlbumsInRangeParams{Lo: lo, Hi: hi})
	if err != nil {
		return err
	}
	for _, id := range ids {
		touched[id.Int64] = true
	}
	return nil
}

func (s *Scanner) refreshArt(ctx context.Context, touched map[int64]bool) (int, error) {
	if len(touched) == 0 {
		return 0, nil
	}
	ids := make([]int64, 0, len(touched))
	for id := range touched {
		ids = append(ids, id)
	}
	sort.Slice(ids, func(i, j int) bool { return ids[i] < ids[j] })
	dirs := sidecarCache{covers: map[string]string{}, revs: map[string]string{}, unreadable: map[string]bool{}}
	art := make(map[int64]albumArt, len(ids))
	for _, id := range ids {
		files, err := s.st.ListAlbumFiles(ctx, sql.NullInt64{Int64: id, Valid: true})
		if err != nil {
			return 0, err
		}
		cur, err := s.st.GetAlbumArt(ctx, id)
		if err != nil {
			return 0, err
		}
		if dirs.keep(cur.ArtPath, files) {
			continue
		}
		a := dirs.choose(files)
		if a.rev == "" && a.path == cur.ArtPath {
			a.rev = cur.ArtRev
		}
		art[id] = a
	}
	changed := 0
	err := s.st.InTx(ctx, func(q *db.Queries) error {
		for _, id := range ids {
			a, ok := art[id]
			if !ok {
				continue
			}
			n, err := q.SetAlbumArt(ctx, db.SetAlbumArtParams{ArtPath: a.path, ArtRev: a.rev, ID: id})
			if err != nil {
				return err
			}
			changed += int(n)
		}
		return nil
	})
	return changed, err
}

type albumArt struct {
	path sql.NullString
	rev  string
}

func artRev(path string, size, mtimeNs int64) string {
	sum := sha256.Sum256([]byte(path + "\x00" + strconv.FormatInt(size, 10) + "\x00" + strconv.FormatInt(mtimeNs, 10)))
	return hex.EncodeToString(sum[:6])
}

type sidecarCache struct {
	covers     map[string]string
	revs       map[string]string
	unreadable map[string]bool
}

func (c sidecarCache) cover(dir string) string {
	if cover, ok := c.covers[dir]; ok || c.unreadable[dir] {
		return cover
	}
	cover, err := findSidecar(dir)
	if err != nil {
		c.unreadable[dir] = true
		return ""
	}
	c.covers[dir] = cover
	if cover != "" {
		if fi, err := os.Stat(cover); err == nil {
			c.revs[dir] = artRev(cover, fi.Size(), fi.ModTime().UnixNano())
		}
	}
	return cover
}

// keep reports whether the current art lives in an album directory that can't be read right now.
func (c sidecarCache) keep(cur sql.NullString, files []db.ListAlbumFilesRow) bool {
	if !cur.Valid {
		return false
	}
	dir := filepath.Dir(cur.String)
	holds := slices.ContainsFunc(files, func(f db.ListAlbumFilesRow) bool {
		if isImage(cur.String) {
			return filepath.Dir(f.Path) == dir
		}
		return f.Path == cur.String && f.HasPicture != 0
	})
	if !holds {
		return false
	}
	c.cover(dir)
	return c.unreadable[dir]
}

func (c sidecarCache) choose(files []db.ListAlbumFilesRow) albumArt {
	for _, f := range files {
		dir := filepath.Dir(f.Path)
		if cover := c.cover(dir); cover != "" {
			return albumArt{path: sql.NullString{String: cover, Valid: true}, rev: c.revs[dir]}
		}
	}
	for _, f := range files {
		if f.HasPicture != 0 && !c.unreadable[filepath.Dir(f.Path)] {
			return albumArt{path: sql.NullString{String: f.Path, Valid: true}, rev: artRev(f.Path, f.Size, f.MtimeNs)}
		}
	}
	return albumArt{}
}

func findSidecar(dir string) (string, error) {
	entries, err := os.ReadDir(dir)
	if err != nil {
		return "", err
	}
	best := ""
	for _, e := range entries {
		name := e.Name()
		ext := strings.ToLower(filepath.Ext(name))
		if !e.Type().IsRegular() || !imageExts[ext] || !coverStem[strings.ToLower(strings.TrimSuffix(name, filepath.Ext(name)))] {
			continue
		}
		if best == "" || name < best {
			best = name
		}
	}
	if best == "" {
		return "", nil
	}
	return filepath.Join(dir, best), nil
}

func firstNonEmpty(vals ...string) string {
	for _, v := range vals {
		if strings.TrimSpace(v) != "" {
			return v
		}
	}
	return ""
}

func boolInt(b bool) int64 {
	if b {
		return 1
	}
	return 0
}
