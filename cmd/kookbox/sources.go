package main

import (
	"bytes"
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"net/url"
	"time"

	"github.com/jpmarr/kookbox/internal/library"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type trackViews interface {
	GetTrackView(ctx context.Context, id int64) (db.GetTrackViewRow, error)
}

// sourceSet routes library tracks and artwork to the source that owns them.
type sourceSet struct {
	byID    map[string]source.MusicSource
	tracks  trackViews
	artSlot chan struct{}
}

func newSourceSet(tracks trackViews, srcs ...source.MusicSource) *sourceSet {
	s := &sourceSet{byID: map[string]source.MusicSource{}, tracks: tracks, artSlot: make(chan struct{}, maxArtInFlight)}
	for _, src := range srcs {
		if src != nil {
			s.byID[src.ID()] = src
		}
	}
	return s
}

// open decodes a library track. Local refs are library ids; other sources get the row's source_ref.
func (s *sourceSet) open(ctx context.Context, t room.Track, offset time.Duration) (io.ReadCloser, error) {
	src, ok := s.byID[t.Source].(source.AudioStreamSource)
	if !ok {
		return nil, fmt.Errorf("%w: no playable source %q", source.ErrUnavailable, t.Source)
	}
	ref := source.TrackRef{Source: t.Source, ID: t.Ref()}
	if t.Source != library.Source {
		v, err := s.tracks.GetTrackView(ctx, t.ID)
		switch {
		case errors.Is(err, sql.ErrNoRows), err == nil && (v.Source != t.Source || v.RemovedAt.Valid):
			return nil, source.ErrNotFound
		case err != nil:
			return nil, err
		}
		ref.ID = v.SourceRef
	}
	return src.Open(ctx, ref, offset)
}

const (
	maxArtBytes    = 10 << 20
	maxArtInFlight = 8
	artWriteWait   = 30 * time.Second
)

var artTypes = map[string]bool{"image/jpeg": true, "image/png": true, "image/gif": true, "image/webp": true}

// artPath is the proxied URL for a source's artwork.
func artPath(ref *source.ArtRef) string {
	if ref == nil {
		return ""
	}
	return "/art/" + url.PathEscape(ref.Source) + "/" + url.PathEscape(ref.ID)
}

// serveArt proxies artwork so source credentials stay on the server. Only raster images are served.
func (s *sourceSet) serveArt(logger *slog.Logger) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		ref := source.ArtRef{Source: r.PathValue("source"), ID: r.PathValue("id")}
		src, ok := s.byID[ref.Source]
		if !ok || ref.ID == "" {
			http.NotFound(w, r)
			return
		}
		select {
		case s.artSlot <- struct{}{}:
			defer func() { <-s.artSlot }()
		case <-r.Context().Done():
			return
		}
		_ = http.NewResponseController(w).SetWriteDeadline(time.Now().Add(artWriteWait))
		body, typ, err := s.readArt(r.Context(), src, ref)
		switch {
		case errors.Is(err, source.ErrNotFound):
			http.NotFound(w, r)
			return
		case errors.Is(err, source.ErrUnavailable):
			http.Error(w, "artwork unavailable", http.StatusServiceUnavailable)
			return
		case err != nil:
			logger.Warn("artwork failed", "source", ref.Source, "err", err)
			http.Error(w, "artwork unavailable", http.StatusBadGateway)
			return
		}
		sum := sha256.Sum256(body)
		h := w.Header()
		h.Set("Content-Type", typ)
		h.Set("ETag", `"`+hex.EncodeToString(sum[:16])+`"`)
		h.Set("Cache-Control", "private, no-cache")
		h.Set("X-Content-Type-Options", "nosniff")
		h.Set("Cross-Origin-Resource-Policy", "same-origin")
		http.ServeContent(w, r, "", time.Time{}, bytes.NewReader(body))
	})
}

var errNotImage = errors.New("artwork is not a supported image")

func (s *sourceSet) readArt(ctx context.Context, src source.MusicSource, ref source.ArtRef) ([]byte, string, error) {
	rc, _, err := src.Art(ctx, ref)
	if err != nil {
		return nil, "", err
	}
	defer rc.Close()
	body, err := io.ReadAll(io.LimitReader(rc, maxArtBytes+1))
	if err != nil {
		return nil, "", err
	}
	if len(body) > maxArtBytes {
		return nil, "", fmt.Errorf("artwork over %d bytes", maxArtBytes)
	}
	typ := http.DetectContentType(body[:min(len(body), 512)])
	if !artTypes[typ] || len(bytes.TrimSpace(body)) == 0 {
		return nil, "", errNotImage
	}
	return body, typ, nil
}
