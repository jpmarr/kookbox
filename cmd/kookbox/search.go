package main

import (
	"context"
	"strings"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/source"
)

const (
	defaultSearchPage = 20
	maxSearchPage     = 50
)

type sourceSearcher struct {
	src    source.MusicSource
	access *auth.Access
}

var _ gateway.Searcher = sourceSearcher{}

// Total is a lower bound: sources only report whether more results exist.
func (s sourceSearcher) Search(ctx context.Context, p auth.Principal, q *kookboxv1.Search) (*kookboxv1.SearchResult, *kookboxv1.Error) {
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
	offset := int(q.GetPage()) * size
	res, err := s.src.Search(ctx, source.Query{Text: text}, source.Page{Offset: offset, Limit: size})
	if err != nil {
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
		})
	}
	if n := len(out.Tracks); n > 0 {
		out.Total = uint32(offset + n)
		if res.More {
			out.Total++
		}
	}
	return out, nil
}

func validUTF8(s string) string { return strings.ToValidUTF8(s, "\uFFFD") }
