package subsonic

import (
	"bufio"
	"cmp"
	"context"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"mime"
	"net/http"
	"net/url"
	"os"
	"slices"
	"strconv"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/decode"
)

const (
	// Prefix starts every Subsonic source id.
	Prefix = "subsonic:"

	maxPage     = 500
	artSize     = 600
	maxArt      = 10 << 20
	maxSpool    = 1 << 30
	rootTTL     = time.Minute
	minBackoff  = time.Second
	maxBackoff  = 5 * time.Minute
	defaultIdle = 30 * time.Second
)

// Config describes one server.
type Config struct {
	Name       string
	BaseURL    *url.URL
	APIKey     Secret
	Format     string
	MaxBitRate int
	FFmpeg     string
	Logger     *slog.Logger
	// Zero Transport and IdleTimeout use the defaults.
	Transport   http.RoundTripper
	IdleTimeout time.Duration
}

// Source is one OpenSubsonic server.
type Source struct {
	id   string
	cfg  Config
	c    *client
	log  *slog.Logger
	now  func() time.Time
	idle time.Duration

	mu        sync.Mutex
	ready     bool
	authErr   error
	nextProbe time.Time
	backoff   time.Duration
	lastErr   string
	probing   chan struct{}

	rootMu      sync.Mutex
	root        []source.Node
	rootAt      time.Time
	rootLoading chan struct{}
}

var _ source.AudioStreamSource = (*Source)(nil)

// New returns the source "subsonic:<name>". It does not contact the server; Probe or any call does.
func New(cfg Config) *Source {
	log := cfg.Logger
	if log == nil {
		log = slog.New(slog.DiscardHandler)
	}
	id := Prefix + cfg.Name
	log = log.With("source", id)
	if cfg.BaseURL.Scheme == "http" && !isPrivateHost(cfg.BaseURL.Hostname()) {
		log.Warn("the subsonic server is reached over plain http on a public address; its API key can be intercepted")
	}
	return &Source{
		id: id, cfg: cfg, c: newClient(cfg.BaseURL, cfg.APIKey, cfg.Transport), log: log, now: time.Now,
		idle: cmp.Or(cfg.IdleTimeout, defaultIdle),
	}
}

// String names the source and server without the key.
func (s *Source) String() string { return s.id + " at " + s.c.String() }

// GoString keeps the key out of %#v.
func (s *Source) GoString() string { return s.String() }

// ID returns "subsonic:<name>".
func (s *Source) ID() string { return s.id }

// BaseURL is the server's address, without the key.
func (s *Source) BaseURL() string { return s.c.String() }

// Health reports the outcome of the latest contact with the server without contacting it.
// Not ready with no problem means it hasn't been reached yet.
func (s *Source) Health() (ready bool, problem string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.authErr != nil {
		return false, s.authErr.Error()
	}
	return s.ready, s.lastErr
}

// Capabilities reports search, browse, art and ISRC support.
func (s *Source) Capabilities() source.Caps {
	return source.Caps{Search: true, Browse: true, Art: true, ISRC: true}
}

// Delivery reports that tracks are decoded into the room stream.
func (s *Source) Delivery() source.DeliveryKind { return source.AudioStream }

// Probe checks the server now and logs whether it is ready.
func (s *Source) Probe(ctx context.Context) error {
	err := s.ensure(ctx)
	if err == nil {
		s.log.Info("subsonic source ready", "server", s.c)
	}
	return err
}

// ensure probes the server when needed, one probe at a time. After an auth failure it refuses everything.
func (s *Source) ensure(ctx context.Context) error {
	for {
		s.mu.Lock()
		switch {
		case s.authErr != nil:
			err := s.authErr
			s.mu.Unlock()
			return err
		case s.ready:
			s.mu.Unlock()
			return nil
		case s.probing != nil:
			wait := s.probing
			s.mu.Unlock()
			select {
			case <-wait:
				continue
			case <-ctx.Done():
				return ctx.Err()
			}
		case s.now().Before(s.nextProbe):
			s.mu.Unlock()
			return fmt.Errorf("%w: %s is unreachable; retrying later", source.ErrUnavailable, s.id)
		}
		done := make(chan struct{})
		s.probing = done
		s.mu.Unlock()

		err := s.probe(ctx)

		s.mu.Lock()
		s.probing = nil
		close(done)
		switch {
		case err == nil:
			s.ready, s.lastErr = true, ""
		case ctx.Err() != nil:
		case errors.Is(err, ErrAuth):
			s.authFailedLocked(err)
		default:
			s.backoff = min(max(s.backoff*2, minBackoff), maxBackoff)
			s.downLocked(err)
			err = fmt.Errorf("%w: %s", source.ErrUnavailable, err.Error())
		}
		s.mu.Unlock()
		return err
	}
}

func (s *Source) authFailedLocked(err error) {
	if s.authErr == nil {
		s.authErr = err
		s.log.Error("subsonic server rejected the API key or does not support API-key auth; fix the key and restart", "err", err)
	}
}

func (s *Source) downLocked(err error) {
	s.ready = false
	s.nextProbe = s.now().Add(s.backoff)
	if msg := err.Error(); msg != s.lastErr {
		s.lastErr = msg
		s.log.Warn("subsonic server unreachable", "err", err, "retry_in", s.backoff)
	}
}

func (s *Source) probe(ctx context.Context) error {
	resp, err := s.c.call(ctx, "getOpenSubsonicExtensions", nil, false)
	if err != nil {
		return err
	}
	ext := map[string]bool{}
	for _, e := range resp.Extensions {
		ext[e.Name] = true
	}
	if !ext[extAPIKey] {
		return fmt.Errorf("%w: server does not offer the %s extension", ErrAuth, extAPIKey)
	}
	s.c.form.Store(ext[extFormPost])
	if !ext[extFormPost] {
		s.log.Warn("server lacks formPost; the API key will travel in request URLs")
	}
	_, err = s.c.call(ctx, "ping", nil, true)
	return err
}

// guard records what a call's outcome says about the server. Missing items and the caller's own cancellation say nothing.
func (s *Source) guard(ctx context.Context, err error) error {
	if ctx.Err() != nil || errors.Is(err, source.ErrNotFound) {
		return err
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	switch {
	case err == nil:
		s.backoff = 0
	case errors.Is(err, ErrAuth):
		s.authFailedLocked(err)
	case errors.Is(err, source.ErrUnavailable) && s.ready:
		s.backoff = min(max(s.backoff*2, minBackoff), maxBackoff)
		s.downLocked(err)
	}
	return err
}

func (s *Source) call(ctx context.Context, name string, p url.Values) (*response, error) {
	if err := s.ensure(ctx); err != nil {
		return nil, err
	}
	resp, err := s.c.call(ctx, name, p, true)
	return resp, s.guard(ctx, err)
}

func clampPage(p source.Page) source.Page {
	if p.Limit <= 0 || p.Limit > maxPage {
		p.Limit = maxPage
	}
	p.Offset = max(p.Offset, 0)
	return p
}

func (s *Source) track(x song) source.Track {
	t := source.Track{
		Ref: source.TrackRef{Source: s.id, ID: x.ID}, Title: x.Title, Artist: x.Artist, Album: x.Album,
		DiscNo: x.DiscNumber, TrackNo: x.Track, Duration: time.Duration(x.Duration) * time.Second,
	}
	if len(x.ISRC) > 0 {
		t.ISRC = x.ISRC[0]
	}
	if x.CoverArt != "" {
		t.Art = &source.ArtRef{Source: s.id, ID: x.CoverArt}
	}
	return t
}

// Search runs search3 for songs.
func (s *Source) Search(ctx context.Context, q source.Query, page source.Page) (source.Results, error) {
	page = clampPage(page)
	resp, err := s.call(ctx, "search3", url.Values{
		"query": {q.Text}, "artistCount": {"0"}, "albumCount": {"0"},
		"songCount": {strconv.Itoa(page.Limit + 1)}, "songOffset": {strconv.Itoa(page.Offset)},
	})
	if err != nil {
		return source.Results{}, err
	}
	var songs []song
	if resp.SearchResult3 != nil {
		songs = resp.SearchResult3.Song
	}
	res := source.Results{More: len(songs) > page.Limit}
	for _, x := range songs[:min(len(songs), page.Limit)] {
		res.Tracks = append(res.Tracks, s.track(x))
	}
	return res, nil
}

func window[T any](items []T, page source.Page) ([]T, bool) {
	if page.Offset >= len(items) {
		return nil, false
	}
	end := min(len(items), page.Offset+page.Limit)
	return items[page.Offset:end], end < len(items)
}

// Browse lists artists (root), an artist's albums, or an album's songs.
func (s *Source) Browse(ctx context.Context, node source.NodeRef, page source.Page) (source.Results, error) {
	if node.Source != s.id {
		return source.Results{}, source.ErrNotFound
	}
	page = clampPage(page)
	switch node.Kind {
	case source.NodeRoot:
		nodes, err := s.artists(ctx)
		if err != nil {
			return source.Results{}, err
		}
		w, more := window(nodes, page)
		return source.Results{Nodes: slices.Clone(w), More: more}, nil
	case source.NodeArtist:
		if node.ID == "" {
			return source.Results{}, source.ErrNotFound
		}
		resp, err := s.call(ctx, "getArtist", url.Values{"id": {node.ID}})
		if err != nil || resp.Artist == nil {
			return source.Results{}, orNotFound(err)
		}
		w, more := window(resp.Artist.Album, page)
		res := source.Results{More: more}
		for _, a := range w {
			res.Nodes = append(res.Nodes, source.Node{Ref: source.NodeRef{Source: s.id, Kind: source.NodeAlbum, ID: a.ID}, Title: a.Name, Year: a.Year})
		}
		return res, nil
	case source.NodeAlbum:
		if node.ID == "" {
			return source.Results{}, source.ErrNotFound
		}
		resp, err := s.call(ctx, "getAlbum", url.Values{"id": {node.ID}})
		if err != nil || resp.Album == nil {
			return source.Results{}, orNotFound(err)
		}
		w, more := window(resp.Album.Song, page)
		res := source.Results{More: more}
		for _, x := range w {
			res.Tracks = append(res.Tracks, s.track(x))
		}
		return res, nil
	}
	return source.Results{}, source.ErrNotFound
}

func orNotFound(err error) error {
	if err != nil {
		return err
	}
	return source.ErrNotFound
}

func (s *Source) artists(ctx context.Context) ([]source.Node, error) {
	if err := s.ensure(ctx); err != nil {
		return nil, err
	}
	for {
		s.rootMu.Lock()
		if s.root != nil && s.now().Sub(s.rootAt) < rootTTL {
			nodes := s.root
			s.rootMu.Unlock()
			return nodes, nil
		}
		if wait := s.rootLoading; wait != nil {
			s.rootMu.Unlock()
			select {
			case <-wait:
				continue
			case <-ctx.Done():
				return nil, ctx.Err()
			}
		}
		done := make(chan struct{})
		s.rootLoading = done
		s.rootMu.Unlock()
		nodes, err := s.fetchArtists(ctx)
		s.rootMu.Lock()
		s.rootLoading = nil
		if err == nil {
			s.root, s.rootAt = nodes, s.now()
		}
		s.rootMu.Unlock()
		close(done)
		return nodes, err
	}
}

func (s *Source) fetchArtists(ctx context.Context) ([]source.Node, error) {
	resp, err := s.call(ctx, "getArtists", nil)
	if err != nil {
		return nil, err
	}
	nodes := []source.Node{}
	if resp.Artists != nil {
		for _, ix := range resp.Artists.Index {
			for _, a := range ix.Artist {
				nodes = append(nodes, source.Node{Ref: source.NodeRef{Source: s.id, Kind: source.NodeArtist, ID: a.ID}, Title: a.Name})
			}
		}
	}
	return nodes, nil
}

// Resolve returns a song by id.
func (s *Source) Resolve(ctx context.Context, ref source.TrackRef) (source.Track, error) {
	if ref.Source != s.id || ref.ID == "" {
		return source.Track{}, source.ErrNotFound
	}
	resp, err := s.call(ctx, "getSong", url.Values{"id": {ref.ID}})
	if err != nil || resp.Song == nil {
		return source.Track{}, orNotFound(err)
	}
	return s.track(*resp.Song), nil
}

// Art fetches cover art through the server, so the key never reaches the browser.
func (s *Source) Art(ctx context.Context, ref source.ArtRef) (io.ReadCloser, string, error) {
	if ref.Source != s.id || ref.ID == "" {
		return nil, "", source.ErrNotFound
	}
	if err := s.ensure(ctx); err != nil {
		return nil, "", err
	}
	body, typ, err := s.c.binary(ctx, s.c.api, "getCoverArt", url.Values{"id": {ref.ID}, "size": {strconv.Itoa(artSize)}}, callTimeout)
	if err != nil {
		return nil, "", s.guard(ctx, err)
	}
	guarded := &guardedReader{r: body, fail: func(err error) error { return s.bodyFailed(ctx, s.c.redact(err)) }, ok: func() { _ = s.guard(ctx, nil) }}
	return limitedBody{Reader: io.LimitReader(guarded, maxArt+1), Closer: body}, typ, nil
}

type limitedBody struct {
	io.Reader
	io.Closer
}

// bodyFailed treats a response body that breaks off as the server going down.
func (s *Source) bodyFailed(ctx context.Context, err error) error {
	return s.guard(ctx, fmt.Errorf("%w: %w", source.ErrUnavailable, err))
}

type guardedReader struct {
	r    io.Reader
	fail func(error) error
	ok   func()
}

func (g *guardedReader) Read(p []byte) (int, error) {
	n, err := g.r.Read(p)
	switch {
	case errors.Is(err, io.EOF):
		g.ok()
	case err != nil:
		err = g.fail(err)
	}
	return n, err
}

// Open streams the song from the server and decodes it to source.PCM, starting offset into it.
func (s *Source) Open(ctx context.Context, ref source.TrackRef, offset time.Duration) (io.ReadCloser, error) {
	if s.cfg.FFmpeg == "" {
		return nil, fmt.Errorf("%w: ffmpeg not configured", source.ErrUnavailable)
	}
	if ref.Source != s.id || ref.ID == "" {
		return nil, source.ErrNotFound
	}
	if err := s.ensure(ctx); err != nil {
		return nil, err
	}
	p := url.Values{"id": {ref.ID}}
	if s.cfg.Format != "" {
		p.Set("format", s.cfg.Format)
	}
	if s.cfg.MaxBitRate > 0 {
		p.Set("maxBitRate", strconv.Itoa(s.cfg.MaxBitRate))
	}
	reqCtx, cancel := context.WithCancelCause(ctx)
	stream, typ, err := s.c.binary(reqCtx, s.c.stream, "stream", p, s.idle)
	if err != nil {
		cancel(nil)
		return nil, s.guard(ctx, err)
	}
	idle := &idleReader{body: stream, idle: s.idle, cancel: cancel, ctx: reqCtx, redact: s.c.redact,
		fail: func(err error) error { return s.bodyFailed(ctx, err) }, ok: func() { _ = s.guard(ctx, nil) }}
	buf := bufio.NewReader(idle)
	head, _ := buf.Peek(12)
	body := bufferedBody{Reader: buf, Closer: idle}
	if !needsSeek(typ, head) {
		return decode.Start(ctx, s.cfg.FFmpeg, decode.Input{Stream: body, Formats: audioFormats}, offset)
	}
	path, err := spool(body)
	if err != nil {
		return nil, err
	}
	d, err := decode.Start(ctx, s.cfg.FFmpeg, decode.Input{Path: path, Formats: audioFormats}, offset)
	if err != nil {
		_ = os.Remove(path)
		return nil, err
	}
	return &spooled{Decoder: d, path: path}, nil
}

// audioFormats keeps a server's bytes away from demuxers that open further inputs, such as playlists.
const audioFormats = "mp3,flac,ogg,mov,wav,aiff,aac,matroska,asf,wv,ape"

type bufferedBody struct {
	*bufio.Reader
	io.Closer
}

// needsSeek reports MP4-family containers, whose index may follow the audio and so can't be decoded from a pipe.
func needsSeek(contentType string, head []byte) bool {
	if len(head) >= 8 && string(head[4:8]) == "ftyp" {
		return true
	}
	t, _, _ := mime.ParseMediaType(contentType)
	switch t {
	case "audio/mp4", "audio/x-m4a", "audio/m4a", "audio/x-m4b", "video/mp4", "video/quicktime":
		return true
	}
	return false
}

func spool(body io.ReadCloser) (string, error) {
	defer body.Close()
	f, err := os.CreateTemp("", "kookbox-subsonic-*")
	if err != nil {
		return "", err
	}
	n, err := io.Copy(f, io.LimitReader(body, maxSpool+1))
	if cerr := f.Close(); err == nil {
		err = cerr
	}
	if err == nil && n > maxSpool {
		err = fmt.Errorf("subsonic stream over %d bytes", int64(maxSpool))
	}
	if err != nil {
		_ = os.Remove(f.Name())
		return "", err
	}
	return f.Name(), nil
}

type spooled struct {
	*decode.Decoder
	path string
}

func (s *spooled) Close() error {
	err := s.Decoder.Close()
	_ = os.Remove(s.path)
	return err
}

var errStalled = errors.New("subsonic stream stalled")

// idleReader fails a body read that waits longer than idle. Time spent blocked writing to ffmpeg doesn't count.
type idleReader struct {
	body   io.ReadCloser
	idle   time.Duration
	ctx    context.Context
	cancel context.CancelCauseFunc
	redact func(error) error
	fail   func(error) error
	ok     func()
}

func (r *idleReader) Read(p []byte) (int, error) {
	t := time.AfterFunc(r.idle, func() { r.cancel(errStalled) })
	n, err := r.body.Read(p)
	t.Stop()
	if errors.Is(err, io.EOF) {
		r.ok()
	}
	if err == nil || errors.Is(err, io.EOF) {
		return n, err
	}
	switch cause := context.Cause(r.ctx); {
	case errors.Is(cause, errStalled):
		return n, r.fail(errStalled)
	case cause != nil:
		return n, r.redact(err)
	}
	return n, r.fail(r.redact(err))
}

func (r *idleReader) Close() error {
	r.cancel(nil)
	return r.body.Close()
}
