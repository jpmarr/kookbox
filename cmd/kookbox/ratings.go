package main

import (
	"context"
	"database/sql"
	"errors"
	"log/slog"
	"strconv"
	"time"

	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/library"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type userLookup interface {
	GetUser(ctx context.Context, id string) (db.User, error)
}

var starRange = map[kookboxv1.SearchFilter][2]int{
	kookboxv1.SearchFilter_SEARCH_FILTER_RATED:       {1, 3},
	kookboxv1.SearchFilter_SEARCH_FILTER_ONE_STAR:    {1, 1},
	kookboxv1.SearchFilter_SEARCH_FILTER_TWO_STARS:   {2, 2},
	kookboxv1.SearchFilter_SEARCH_FILTER_THREE_STARS: {3, 3},
}

func effectiveFilter(f kookboxv1.SearchFilter, ratedBy string) kookboxv1.SearchFilter {
	if _, rating := starRange[f]; ratedBy != "" && !rating {
		return kookboxv1.SearchFilter_SEARCH_FILTER_RATED
	}
	return f
}

// ratings picks whose stars a listing for p shows and filters on, refusing another user's private ratings.
func (s *sourceSearcher) ratings(ctx context.Context, p auth.Principal, filter kookboxv1.SearchFilter, ratedBy string) (store.Ratings, *kookboxv1.Error) {
	r := store.Ratings{Viewer: p.UserID}
	if span, ok := starRange[filter]; ok {
		r.Min, r.Max = span[0], span[1]
	}
	if ratedBy == "" || ratedBy == p.UserID {
		return r, nil
	}
	if s.users == nil {
		return r, searchErr(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "ratings are not available")
	}
	u, err := s.users.GetUser(ctx, ratedBy)
	switch {
	case errors.Is(err, sql.ErrNoRows):
		return r, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown user")
	case err != nil:
		s.cat.log.Error("rated_by lookup failed", "err", err)
		return r, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "")
	case u.PublicRatings == 0:
		return r, searchErr(kookboxv1.ErrorCode_ERROR_CODE_DENIED, u.Name+"'s ratings are private")
	}
	r.RatedBy = ratedBy
	return r, nil
}

type ratingStore interface {
	Rate(ctx context.Context, roomID int64, userID string, target store.RateTarget, stars int, now int64) (int, error)
	TrackRating(ctx context.Context, userID, source, ref string, trackID int64) (int, error)
}

type rater struct {
	st     ratingStore
	access *auth.Access
	roomID func(ctx context.Context, slug string) (int64, error)
	log    *slog.Logger
	now    func() time.Time
}

var _ gateway.Rater = (*rater)(nil)

// Rate sets p's stars on a library track, or on every live library track under a browse node.
func (r *rater) Rate(ctx context.Context, p auth.Principal, roomSlug string, q *kookboxv1.Rate) (*kookboxv1.RateResult, *kookboxv1.Error) {
	if p.Display != 0 || (r.access != nil && !r.access.CanSearch(p.UserID)) {
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "join a room to rate")
	}
	if q.GetStars() > 3 {
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "stars run from 0 to 3")
	}
	var (
		target store.RateTarget
		ok     bool
		what   = "unknown track"
	)
	switch t := q.GetTarget().(type) {
	case *kookboxv1.Rate_Track:
		target, ok = trackTarget(t.Track)
	case *kookboxv1.Rate_Node:
		target, ok = nodeTarget(t.Node)
		what = "unknown library node"
	}
	if !ok {
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, what)
	}
	var roomID int64
	if roomSlug != "" && r.roomID != nil {
		id, err := r.roomID(ctx, roomSlug)
		if err != nil {
			r.log.Error("rating room lookup failed", "room", roomSlug, "err", err)
			return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "")
		}
		roomID = id
	}
	n, err := r.st.Rate(ctx, roomID, p.UserID, target, int(q.GetStars()), r.now().UnixMilli())
	switch {
	case errors.Is(err, store.ErrNoTracks):
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, what)
	case err != nil:
		r.log.Error("rate failed", "err", err)
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "")
	}
	out := &kookboxv1.RateResult{Tracks: uint32(n)}
	if stars, ok := r.rating(ctx, p.UserID, q.GetNowPlaying()); ok {
		out.NowPlayingRating = &stars
	}
	return out, nil
}

func (r *rater) rating(ctx context.Context, userID string, ref *kookboxv1.TrackRef) (uint32, bool) {
	t, ok := trackTarget(ref)
	if !ok {
		return 0, false
	}
	stars, err := r.st.TrackRating(ctx, userID, t.TrackSource, t.TrackRef, t.TrackID)
	if err != nil {
		r.log.Warn("rating lookup failed", "err", err)
		return 0, false
	}
	return uint32(stars), true
}

func trackTarget(ref *kookboxv1.TrackRef) (store.RateTarget, bool) {
	src, id := ref.GetSource(), ref.GetId()
	if src == library.Source {
		n, err := strconv.ParseInt(id, 10, 64)
		return store.RateTarget{TrackSource: src, TrackID: n}, err == nil && n > 0
	}
	return store.RateTarget{TrackSource: src, TrackRef: id}, src != "" && id != ""
}

func nodeTarget(node *kookboxv1.BrowseNode) (store.RateTarget, bool) {
	id, err := strconv.ParseInt(node.GetId(), 10, 64)
	if err != nil || id <= 0 {
		return store.RateTarget{}, false
	}
	switch node.GetKind() {
	case kookboxv1.BrowseKind_BROWSE_KIND_ARTIST:
		return store.RateTarget{ArtistID: id}, true
	case kookboxv1.BrowseKind_BROWSE_KIND_LOOSE:
		return store.RateTarget{ArtistID: id, Loose: true}, true
	case kookboxv1.BrowseKind_BROWSE_KIND_ALBUM:
		return store.RateTarget{AlbumID: id}, true
	}
	return store.RateTarget{}, false
}

const projectTimeout = 2 * time.Second

// projector adds the listener's own stars to TrackChanged, Snapshot and MyRating.
func (r *rater) projector(p auth.Principal, ev *kookboxv1.Event) *kookboxv1.Event {
	if p.Display != 0 || p.UserID == "" {
		return ev
	}
	var entry *kookboxv1.QueueEntry
	switch b := ev.GetBody().(type) {
	case *kookboxv1.Event_TrackChanged:
		entry = b.TrackChanged.GetEntry()
	case *kookboxv1.Event_Snapshot:
		entry = b.Snapshot.GetNowPlaying()
	case *kookboxv1.Event_MyRating:
		entry = &kookboxv1.QueueEntry{Track: &kookboxv1.Track{Ref: b.MyRating.GetTrack()}}
	}
	if entry == nil {
		return ev
	}
	ctx, cancel := context.WithTimeout(context.Background(), projectTimeout)
	defer cancel()
	stars, ok := r.rating(ctx, p.UserID, entry.GetTrack().GetRef())
	if !ok || stars == 0 {
		return ev
	}
	out := proto.CloneOf(ev)
	switch b := out.GetBody().(type) {
	case *kookboxv1.Event_TrackChanged:
		b.TrackChanged.MyRating = &stars
	case *kookboxv1.Event_Snapshot:
		b.Snapshot.NowPlayingMyRating = &stars
	case *kookboxv1.Event_MyRating:
		b.MyRating.Stars = &stars
	}
	return out
}

func (r *rater) service() gateway.Rater {
	if r == nil {
		return nil
	}
	return r
}

func (r *rater) projectorFunc() gateway.Projector {
	if r == nil {
		return nil
	}
	return r.projector
}
