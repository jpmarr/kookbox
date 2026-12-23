package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/theme"
)

const (
	maxTagTargets = 500
	maxTagChanges = 32
)

type tagStore interface {
	Tags(ctx context.Context) ([]store.Tag, error)
	CreateTag(ctx context.Context, name string, seasonal bool, now int64) error
	SetTagSeasonal(ctx context.Context, name string, seasonal bool) error
	DeleteTag(ctx context.Context, name string) error
	RenameTag(ctx context.Context, from, to string) (bool, error)
	ApplyTags(ctx context.Context, targets []store.RateTarget, add, remove []string, now int64) (int, error)
	TagSummary(ctx context.Context, targets []store.RateTarget) (int, []store.TagCount, error)
}

type tagger struct {
	st      tagStore
	access  *auth.Access
	changed func()
	log     *slog.Logger
	now     func() time.Time
}

var _ gateway.Tagger = (*tagger)(nil)

func (t *tagger) service() gateway.Tagger {
	if t == nil {
		return nil
	}
	return t
}

func (t *tagger) canRead(p auth.Principal) *kookboxv1.Error {
	if p.Display != 0 || (t.access != nil && !t.access.CanSearch(p.UserID)) {
		return searchErr(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "join a room to see tags")
	}
	return nil
}

func canWrite(p auth.Principal) *kookboxv1.Error {
	if !p.ServerOwner || p.Display != 0 {
		return searchErr(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "only a server owner can change tags")
	}
	return nil
}

func tagName(name string) *kookboxv1.Error {
	if !theme.ValidSlug(name) {
		return searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "a tag is 1-40 lowercase letters, digits or dashes")
	}
	return nil
}

func (t *tagger) done(err error, what string) *kookboxv1.Error {
	if err == nil && t.changed != nil {
		t.changed()
	}
	return t.storeErr(err, what)
}

func (t *tagger) storeErr(err error, what string) *kookboxv1.Error {
	var inFilter store.ErrTagInRoomFilter
	switch {
	case errors.As(err, &inFilter) && inFilter.Event != "":
		return searchErr(kookboxv1.ErrorCode_ERROR_CODE_CONFLICT,
			fmt.Sprintf("the event %q in room %q filters on %q; change that event's music tags first", inFilter.Event, inFilter.Room, inFilter.Tag))
	case errors.As(err, &inFilter):
		return searchErr(kookboxv1.ErrorCode_ERROR_CODE_CONFLICT,
			fmt.Sprintf("room %q filters on %q; change that room's filler tags first", inFilter.Room, inFilter.Tag))
	case err == nil:
		return nil
	case errors.Is(err, store.ErrNoTag):
		return searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown tag")
	case errors.Is(err, store.ErrTagExists):
		return searchErr(kookboxv1.ErrorCode_ERROR_CODE_CONFLICT, "that tag already exists")
	case errors.Is(err, store.ErrNoTracks):
		return searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "no library tracks to tag")
	case errors.Is(err, store.ErrTooManyTracks):
		return searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "too many tracks at once; tag at most 5000")
	case errors.Is(err, store.ErrTooManyTags):
		return searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "a track carries at most 32 tags")
	}
	t.log.Error(what+" failed", "err", err)
	return searchErr(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "")
}

// ListTags lists every library tag.
func (t *tagger) ListTags(ctx context.Context, p auth.Principal, _ string, _ *kookboxv1.ListTags) (*kookboxv1.ListTagsResult, *kookboxv1.Error) {
	if e := t.canRead(p); e != nil {
		return nil, e
	}
	tags, err := t.st.Tags(ctx)
	if err != nil {
		t.log.Error("listing tags failed", "err", err)
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "")
	}
	out := &kookboxv1.ListTagsResult{}
	for _, g := range tags {
		out.Tags = append(out.Tags, &kookboxv1.LibraryTag{Name: g.Name, Seasonal: g.Seasonal, Tracks: uint32(g.Tracks)})
	}
	return out, nil
}

// CreateTag adds a tag with no tracks.
func (t *tagger) CreateTag(ctx context.Context, p auth.Principal, _ string, q *kookboxv1.CreateTag) (*kookboxv1.CreateTagResult, *kookboxv1.Error) {
	if e := cmpErrs(canWrite(p), tagName(q.GetName())); e != nil {
		return nil, e
	}
	if e := t.done(t.st.CreateTag(ctx, q.GetName(), q.GetSeasonal(), t.now().UnixMilli()), "creating a tag"); e != nil {
		return nil, e
	}
	return &kookboxv1.CreateTagResult{}, nil
}

// ApplyTags adds and removes tags on library tracks.
func (t *tagger) ApplyTags(ctx context.Context, p auth.Principal, _ string, q *kookboxv1.ApplyTags) (*kookboxv1.ApplyTagsResult, *kookboxv1.Error) {
	if e := canWrite(p); e != nil {
		return nil, e
	}
	add, remove := q.GetAdd(), q.GetRemove()
	switch {
	case len(add)+len(remove) == 0:
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "no tags to add or remove")
	case len(add)+len(remove) > maxTagChanges:
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "too many tags at once")
	}
	for _, name := range slices.Concat(add, remove) {
		if e := tagName(name); e != nil {
			return nil, e
		}
	}
	if slices.ContainsFunc(add, func(n string) bool { return slices.Contains(remove, n) }) {
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "a tag can't be both added and removed")
	}
	targets, e := tagTargets(q.GetTargets())
	if e != nil {
		return nil, e
	}
	n, err := t.st.ApplyTags(ctx, targets, compact(add), compact(remove), t.now().UnixMilli())
	if e := t.done(err, "applying tags"); e != nil {
		return nil, e
	}
	return &kookboxv1.ApplyTagsResult{Tracks: uint32(n)}, nil
}

func compact(v []string) []string {
	out := slices.Clone(v)
	slices.Sort(out)
	return slices.Compact(out)
}

// TagSummary counts the targets' tracks and their tags.
func (t *tagger) TagSummary(ctx context.Context, p auth.Principal, _ string, q *kookboxv1.TagSummary) (*kookboxv1.TagSummaryResult, *kookboxv1.Error) {
	if e := t.canRead(p); e != nil {
		return nil, e
	}
	targets, e := tagTargets(q.GetTargets())
	if e != nil {
		return nil, e
	}
	n, counts, err := t.st.TagSummary(ctx, targets)
	if e := t.storeErr(err, "summarising tags"); e != nil {
		return nil, e
	}
	out := &kookboxv1.TagSummaryResult{Tracks: uint32(n)}
	for _, c := range counts {
		out.Tags = append(out.Tags, &kookboxv1.TagCount{Name: c.Name, Tracks: uint32(c.Tracks)})
	}
	return out, nil
}

// RenameTag renames a tag, merging it into an existing one.
func (t *tagger) RenameTag(ctx context.Context, p auth.Principal, _ string, q *kookboxv1.RenameTag) (*kookboxv1.RenameTagResult, *kookboxv1.Error) {
	if e := cmpErrs(canWrite(p), tagName(q.GetFrom()), tagName(q.GetTo())); e != nil {
		return nil, e
	}
	if q.GetFrom() == q.GetTo() {
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "the new name is the same")
	}
	merged, err := t.st.RenameTag(ctx, q.GetFrom(), q.GetTo())
	if e := t.done(err, "renaming a tag"); e != nil {
		return nil, e
	}
	return &kookboxv1.RenameTagResult{Merged: merged}, nil
}

// DeleteTag removes a tag everywhere.
func (t *tagger) DeleteTag(ctx context.Context, p auth.Principal, _ string, q *kookboxv1.DeleteTag) (*kookboxv1.DeleteTagResult, *kookboxv1.Error) {
	if e := cmpErrs(canWrite(p), tagName(q.GetName())); e != nil {
		return nil, e
	}
	if e := t.done(t.st.DeleteTag(ctx, q.GetName()), "deleting a tag"); e != nil {
		return nil, e
	}
	return &kookboxv1.DeleteTagResult{}, nil
}

// SetTagSeasonal marks a tag seasonal or not.
func (t *tagger) SetTagSeasonal(ctx context.Context, p auth.Principal, _ string, q *kookboxv1.SetTagSeasonal) (*kookboxv1.SetTagSeasonalResult, *kookboxv1.Error) {
	if e := cmpErrs(canWrite(p), tagName(q.GetName())); e != nil {
		return nil, e
	}
	if e := t.done(t.st.SetTagSeasonal(ctx, q.GetName(), q.GetSeasonal()), "marking a tag seasonal"); e != nil {
		return nil, e
	}
	return &kookboxv1.SetTagSeasonalResult{}, nil
}

func cmpErrs(errs ...*kookboxv1.Error) *kookboxv1.Error {
	for _, e := range errs {
		if e != nil {
			return e
		}
	}
	return nil
}

func tagTargets(in []*kookboxv1.TagTarget) ([]store.RateTarget, *kookboxv1.Error) {
	switch {
	case len(in) == 0:
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "nothing selected")
	case len(in) > maxTagTargets:
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "too many selected at once; send at most 500")
	}
	out := make([]store.RateTarget, 0, len(in))
	for _, g := range in {
		var (
			target store.RateTarget
			ok     bool
		)
		switch v := g.GetTarget().(type) {
		case *kookboxv1.TagTarget_Track:
			target, ok = trackTarget(v.Track)
		case *kookboxv1.TagTarget_Node:
			target, ok = nodeTarget(v.Node)
		}
		if !ok {
			return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown track or library node")
		}
		if !slices.Contains(out, target) {
			out = append(out, target)
		}
	}
	return out, nil
}
