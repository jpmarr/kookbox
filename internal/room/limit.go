package room

import (
	"context"
	"slices"
	"strings"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/library"
	"github.com/jpmarr/kookbox/internal/theme"
)

// Limit is how the active events limit the room's music.
func (r *Room) Limit() theme.ActiveLimit {
	if l := r.limit.Load(); l != nil {
		return *l
	}
	return theme.ActiveLimit{}
}

// fetchAllowed refuses to bring a track into the library while events keep requests to it.
func (r *Room) fetchAllowed() *kookboxv1.Error {
	l := r.Limit()
	if !l.SearchOnly {
		return nil
	}
	return rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, l.SearchEvent+" is on: only songs already in the library can be requested")
}

// withinLimit drops the tracks events keep from being requested, failing when none is left. A remote source's tracks
// pass the library limit while that source can be searched.
func (r *Room) withinLimit(ctx context.Context, entries []*Entry) ([]*Entry, *kookboxv1.Error) {
	l := r.Limit()
	if l.SearchOnly {
		entries = slices.DeleteFunc(slices.Clone(entries), func(e *Entry) bool { return e.Track.Pending })
		if len(entries) == 0 {
			return nil, r.fetchAllowed()
		}
	}
	f := l.LibraryFilter()
	if f.Empty() {
		return entries, nil
	}
	var ids []int64
	for _, e := range entries {
		if l.SearchOnly || e.Track.Source == library.Source {
			ids = append(ids, e.Track.ID)
		}
	}
	out, err := r.cfg.Store.Outside(ctx, ids, f)
	if err != nil {
		r.log.Error("checking tracks against an event's tags", "err", err)
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
	}
	entries = slices.DeleteFunc(slices.Clone(entries), func(e *Entry) bool { return slices.Contains(out, e.Track.ID) })
	if len(entries) == 0 {
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, l.FilterEvent+" is on: only tracks "+describeFilter(f)+" can be requested")
	}
	return entries, nil
}

func describeFilter(f TagFilter) string {
	var parts []string
	if len(f.Only) > 0 {
		parts = append(parts, "tagged "+strings.Join(f.Only, " or "))
	}
	if len(f.Never) > 0 {
		parts = append(parts, "not tagged "+strings.Join(f.Never, " or "))
	}
	return strings.Join(parts, " and ")
}
