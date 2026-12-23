package main

import (
	"context"
	"database/sql"
	"errors"
	"log/slog"
	"strings"
	"time"

	"github.com/jpmarr/kookbox/internal/library"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/spotify"
	"github.com/jpmarr/kookbox/internal/source/subsonic"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type spotifyRemote interface {
	Admit(ctx context.Context, roomID int64, source, id string) (int64, error)
	Playable(ctx context.Context, roomID int64, source string) error
}

// catalog is every configured source, in the order search shows them.
type catalog struct {
	st      *store.Store
	sources []source.MusicSource
	byID    map[string]source.MusicSource
	spotify spotifyRemote
	spot    *spotifyService
	log     *slog.Logger
	art     *artFiller
}

var _ room.RemoteTracks = (*catalog)(nil)

func newCatalog(st *store.Store, logger *slog.Logger, local source.MusicSource, remote []source.MusicSource, spot *spotifyService) *catalog {
	c := &catalog{st: st, byID: map[string]source.MusicSource{}, spotify: spotifyOff{}, log: logger}
	for _, src := range append([]source.MusicSource{local}, remote...) {
		if src == nil {
			continue
		}
		c.sources = append(c.sources, src)
		c.byID[src.ID()] = src
	}
	if spot != nil {
		c.spotify, c.spot = spot, spot
		c.sources = append(c.sources, spot.Source)
		c.byID[spotify.ID] = spot.Source
	}
	return c
}

// Configured lists the sources that can play now; Spotify drops out while it has no client ID.
func (c *catalog) Configured() []string {
	out := make([]string, 0, len(c.sources))
	for _, s := range c.sources {
		if s.ID() == spotify.ID && c.spot != nil && c.spot.clientID() == "" {
			continue
		}
		out = append(out, s.ID())
	}
	return out
}

func (c *catalog) playableIn(ctx context.Context, roomID int64, id string) source.MusicSource {
	if id == library.Source || c.Playable(ctx, roomID, id) != nil {
		return nil
	}
	return c.byID[id]
}

func (c *catalog) Remote() []source.MusicSource {
	var out []source.MusicSource
	for _, s := range c.sources {
		if s.ID() != library.Source {
			out = append(out, s)
		}
	}
	return out
}

func (c *catalog) Playable(ctx context.Context, roomID int64, src string) error {
	switch {
	case src == spotify.ID:
		return c.spotify.Playable(ctx, roomID, src)
	case c.byID[src] != nil:
		return nil
	}
	return &room.UnavailableError{Reason: sourceLabel(src) + " isn't set up on this server"}
}

func (c *catalog) Unplayable(ctx context.Context, roomID int64) []string {
	var out []string
	for _, id := range c.Configured() {
		if id == library.Source {
			continue
		}
		if err := c.Playable(ctx, roomID, id); err != nil {
			var ue *room.UnavailableError
			if !errors.As(err, &ue) {
				c.log.Debug("source availability", "source", id, "err", err)
			}
			out = append(out, id)
		}
	}
	return out
}

func (c *catalog) Admit(ctx context.Context, roomID int64, src, id string) (int64, error) {
	if src == spotify.ID {
		return c.spotify.Admit(ctx, roomID, src, id)
	}
	s := c.byID[src]
	switch {
	case src == library.Source:
		return 0, room.ErrGone
	case s == nil:
		return 0, c.Playable(ctx, roomID, src)
	}
	if err := c.Playable(ctx, roomID, src); err != nil {
		return 0, err
	}
	t, err := s.Resolve(ctx, source.TrackRef{Source: src, ID: id})
	switch {
	case errors.Is(err, source.ErrNotFound):
		return 0, room.ErrGone
	case err != nil:
		c.log.Warn("resolve remote track", "source", src, "err", err)
		return 0, &room.UnavailableError{Reason: sourceLabel(src) + " isn't answering right now"}
	}
	return admitPending(ctx, c.st, t)
}

// searchReason is "" when src can be searched for the room, or why it can't.
func (c *catalog) searchReason(ctx context.Context, roomID int64, src string) string {
	err := c.Playable(ctx, roomID, src)
	var ue *room.UnavailableError
	switch {
	case err == nil:
		return ""
	case errors.As(err, &ue):
		return ue.Reason
	}
	c.log.Warn("source availability", "source", src, "err", err)
	return sourceLabel(src) + " can't be searched right now"
}

// searchError explains why src couldn't answer a search: a reason for the listener, or "" for an unexpected failure.
func (c *catalog) searchError(src string, err error) string {
	var ue *room.UnavailableError
	switch {
	case src == spotify.ID && c.spot != nil:
		if errors.As(c.spot.unavailable(err), &ue) {
			return ue.Reason
		}
	case errors.As(err, &ue):
		return ue.Reason
	case errors.Is(err, source.ErrUnavailable):
		return sourceLabel(src) + " isn't answering right now"
	}
	c.log.Warn("search failed", "source", src, "err", err)
	return ""
}

// admitPending stores a source's track as pending; an existing row keeps its admission and autoplay.
func admitPending(ctx context.Context, st *store.Store, t source.Track) (int64, error) {
	var trackID int64
	err := st.InTx(ctx, func(q *db.Queries) error {
		artist := sql.NullInt64{}
		if t.Artist != "" {
			id, err := store.PutArtist(ctx, q, t.Artist)
			if err != nil {
				return err
			}
			artist = sql.NullInt64{Int64: id, Valid: true}
		}
		albumArtist := artist
		if t.AlbumArtist != "" && t.AlbumArtist != t.Artist {
			id, err := store.PutArtist(ctx, q, t.AlbumArtist)
			if err != nil {
				return err
			}
			albumArtist = sql.NullInt64{Int64: id, Valid: true}
		}
		album := sql.NullInt64{}
		if t.Album != "" {
			id, err := store.PutAlbum(ctx, q, albumArtist, t.Album, sql.NullInt64{})
			if err != nil {
				return err
			}
			album = sql.NullInt64{Int64: id, Valid: true}
		}
		isrc := library.NormaliseISRC(t.ISRC)
		var err error
		trackID, err = q.UpsertPendingTrack(ctx, db.UpsertPendingTrackParams{
			Source: t.Ref.Source, SourceRef: t.Ref.ID, Title: t.Title, ArtistID: artist, AlbumID: album,
			DiscNo: nullInt(t.DiscNo), TrackNo: nullInt(t.TrackNo), DurationMs: t.Duration.Milliseconds(),
			Isrc: sql.NullString{String: isrc, Valid: isrc != ""}, ArtRef: artRef(t), Now: time.Now().UnixMilli(),
		})
		return err
	})
	return trackID, err
}

func artRef(t source.Track) sql.NullString {
	if t.Art == nil || t.Art.Source != t.Ref.Source || t.Art.ID == "" {
		return sql.NullString{}
	}
	return sql.NullString{String: t.Art.ID, Valid: true}
}

func sourceLabel(id string) string {
	switch {
	case id == library.Source:
		return "Local files"
	case id == spotify.ID:
		return "Spotify"
	case strings.HasPrefix(id, subsonic.Prefix):
		return strings.TrimPrefix(id, subsonic.Prefix)
	}
	return id
}
