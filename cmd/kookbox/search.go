package main

import (
	"cmp"
	"context"
	"errors"
	"log/slog"
	"strings"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/spotify"
)

const (
	defaultSearchPage = 20
	maxSearchPage     = 50
	maxRemotePage     = 20
)

type remoteSearch interface {
	source.MusicSource
	roomID(ctx context.Context, slug string) (int64, error)
	Playable(ctx context.Context, roomID int64, source string) error
}

type sourceSearcher struct {
	src    source.MusicSource
	access *auth.Access
	remote remoteSearch
	log    *slog.Logger
}

var _ gateway.Searcher = sourceSearcher{}

// Total is a lower bound: sources only report whether more results exist.
func (s sourceSearcher) Search(ctx context.Context, p auth.Principal, roomSlug string, q *kookboxv1.Search) (*kookboxv1.SearchResult, *kookboxv1.Error) {
	if s.access != nil && !s.access.CanSearch(p.UserID) {
		return nil, &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_DENIED, Detail: "join a room to search"}
	}
	text := strings.TrimSpace(q.GetQuery())
	if text == "" {
		return nil, &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_INVALID, Detail: "empty query"}
	}
	size := int(q.GetPageSize())
	if size <= 0 {
		size = defaultSearchPage
	}
	size = min(size, maxSearchPage)
	src := s.src
	if q.GetSource() != "" {
		var e *kookboxv1.Error
		if src, e = s.remoteFor(ctx, roomSlug, q.GetSource()); e != nil {
			return nil, e
		}
		size = min(size, maxRemotePage)
	}
	offset := int(q.GetPage()) * size
	res, err := src.Search(ctx, source.Query{Text: text}, source.Page{Offset: offset, Limit: size})
	if err != nil {
		if s.log != nil {
			s.log.Warn("search failed", "source", cmp.Or(q.GetSource(), "library"), "err", err)
		}
		if q.GetSource() != "" {
			return nil, &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, Detail: q.GetSource() + " search failed"}
		}
		return nil, &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, Detail: "search failed"}
	}
	out := &kookboxv1.SearchResult{Page: q.GetPage()}
	for _, t := range res.Tracks {
		out.Tracks = append(out.Tracks, &kookboxv1.Track{
			Ref:        &kookboxv1.TrackRef{Source: t.Ref.Source, Id: t.Ref.ID},
			Title:      validUTF8(t.Title),
			Artist:     validUTF8(t.Artist),
			Album:      validUTF8(t.Album),
			DurationMs: uint32(t.Duration.Milliseconds()),
			ArtUrl:     artPath(t.Art),
			Link:       remoteLink(t.Ref),
		})
	}
	if n := len(out.Tracks); n > 0 || res.More {
		out.Total = uint32(offset + n)
		if res.More {
			out.Total++
		}
	}
	return out, nil
}

func (s sourceSearcher) remoteFor(ctx context.Context, roomSlug, name string) (source.MusicSource, *kookboxv1.Error) {
	if s.remote == nil || s.remote.ID() != name {
		return nil, &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_INVALID, Detail: "unknown source"}
	}
	if roomSlug == "" {
		return nil, &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_DENIED, Detail: "join a room to search " + name}
	}
	id, err := s.remote.roomID(ctx, roomSlug)
	if err == nil {
		err = s.remote.Playable(ctx, id, name)
	}
	var ue *room.UnavailableError
	switch {
	case errors.As(err, &ue):
		return nil, &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, Detail: ue.Reason}
	case err != nil:
		return nil, &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, Detail: "search failed"}
	}
	return s.remote, nil
}

func remoteLink(ref source.TrackRef) string {
	if ref.Source == spotify.ID {
		return "https://open.spotify.com/track/" + ref.ID
	}
	return ""
}

func validUTF8(s string) string { return strings.ToValidUTF8(s, "\uFFFD") }
