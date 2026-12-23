package main

import (
	"context"
	"strconv"
	"strings"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/local"
	"github.com/jpmarr/kookbox/internal/theme"
)

const (
	defaultBrowsePage = 100
	maxBrowsePage     = 200
	maxSeek           = 64
)

var _ gateway.Browser = (*sourceSearcher)(nil)

// Browse lists the library tree over the sources playable in the joined room.
func (s *sourceSearcher) Browse(ctx context.Context, p auth.Principal, roomSlug string, q *kookboxv1.Browse) (*kookboxv1.BrowseResult, *kookboxv1.Error) {
	if s.access != nil && !s.access.CanSearch(p.UserID) {
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "join a room to browse")
	}
	req, e := libraryBrowse(q)
	if e != nil {
		return nil, e
	}
	if req.Tag = q.GetTag(); req.Tag != "" && !theme.ValidSlug(req.Tag) {
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown tag")
	}
	ctx, cancel := context.WithTimeout(ctx, searchBudget)
	defer cancel()
	filter := effectiveFilter(q.GetFilter(), q.GetRatedBy())
	if req.Ratings, e = s.ratings(ctx, p, filter, q.GetRatedBy()); e != nil {
		return nil, e
	}
	roomID, _ := s.room(ctx, roomSlug, libraryGroup)
	req.Sources = playableSources(s.playable(ctx, roomID))
	if filter == kookboxv1.SearchFilter_SEARCH_FILTER_RECENTLY_ADDED {
		req.AddedSince = s.clock().Add(-recentlyAdded)
	}
	req.Within = libraryWithin(s.limit(roomSlug))
	size := clampSize(int(q.GetLimit()), defaultBrowsePage, maxBrowsePage)
	res, err := s.lib.BrowseLibrary(ctx, req, source.Page{Offset: int(q.GetOffset()), Limit: size})
	if err != nil {
		s.cat.log.Error("library browse failed", "err", err)
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "browse failed")
	}
	out := &kookboxv1.BrowseResult{More: res.More, Offset: uint32(res.Offset), Matched: res.Matched}
	for _, n := range res.Nodes {
		out.Nodes = append(out.Nodes, renderNode(n))
	}
	for _, t := range res.Tracks {
		out.Tracks = append(out.Tracks, renderTrack(t, nil))
	}
	return out, nil
}

func libraryBrowse(q *kookboxv1.Browse) (local.LibraryBrowse, *kookboxv1.Error) {
	invalid := searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown library node")
	node := q.GetNode()
	if node == nil || node.GetKind() == kookboxv1.BrowseKind_BROWSE_KIND_UNSPECIFIED {
		seek := strings.TrimSpace(q.GetSeek())
		if len(seek) > maxSeek {
			return local.LibraryBrowse{}, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "seek too long")
		}
		return local.LibraryBrowse{Level: local.LibraryArtists, Seek: seek}, nil
	}
	if q.GetSeek() != "" {
		return local.LibraryBrowse{}, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "seek applies to artists only")
	}
	var id int64
	if node.GetId() != "" {
		n, err := strconv.ParseInt(node.GetId(), 10, 64)
		if err != nil || n <= 0 {
			return local.LibraryBrowse{}, invalid
		}
		id = n
	}
	switch node.GetKind() {
	case kookboxv1.BrowseKind_BROWSE_KIND_ARTIST:
		return local.LibraryBrowse{Level: local.LibraryArtist, ID: id}, nil
	case kookboxv1.BrowseKind_BROWSE_KIND_LOOSE:
		return local.LibraryBrowse{Level: local.LibraryLoose, ID: id}, nil
	case kookboxv1.BrowseKind_BROWSE_KIND_ALBUM:
		if id == 0 {
			return local.LibraryBrowse{}, invalid
		}
		return local.LibraryBrowse{Level: local.LibraryAlbum, ID: id}, nil
	}
	return local.LibraryBrowse{}, invalid
}

func renderNode(n local.LibraryNode) *kookboxv1.LibraryNode {
	ref := &kookboxv1.BrowseNode{}
	if n.ID != 0 {
		ref.Id = strconv.FormatInt(n.ID, 10)
	}
	switch n.Level {
	case local.LibraryArtist:
		ref.Kind = kookboxv1.BrowseKind_BROWSE_KIND_ARTIST
	case local.LibraryAlbum:
		ref.Kind = kookboxv1.BrowseKind_BROWSE_KIND_ALBUM
	case local.LibraryLoose:
		ref.Kind = kookboxv1.BrowseKind_BROWSE_KIND_LOOSE
	}
	out := &kookboxv1.LibraryNode{Ref: ref, Title: validUTF8(n.Title), Year: uint32(max(n.Year, 0)), NewestAddedUnixMs: n.NewestAdded.UnixMilli()}
	if n.AlbumSource != "" {
		out.Album = &kookboxv1.AlbumRef{Source: n.AlbumSource, Id: ref.Id}
	}
	return out
}
