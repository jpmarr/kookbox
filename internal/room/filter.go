package room

import (
	"context"
	"errors"
	"slices"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/theme"
)

// MaxFilterTags is the most tags each list of a room's tag filter may hold.
const MaxFilterTags = 32

const filterDenied = "you can't change this room's filler tags"

type (
	msgGetTagFilter struct {
		ctx   context.Context
		by    string
		out   *kookboxv1.RoomTagFilterResult
		reply chan *kookboxv1.Error
	}
	msgSetTagFilter struct {
		ctx    context.Context
		by     string
		filter TagFilter
		out    *kookboxv1.RoomTagFilterResult
		reply  chan *kookboxv1.Error
	}
)

func (m msgGetTagFilter) errReply() chan *kookboxv1.Error { return m.reply }
func (m msgSetTagFilter) errReply() chan *kookboxv1.Error { return m.reply }

// GetRoomTagFilter returns the tags that restrict the room's filler.
func (r *Room) GetRoomTagFilter(ctx context.Context, p auth.Principal, _ *kookboxv1.GetRoomTagFilter) (*kookboxv1.RoomTagFilterResult, *kookboxv1.Error) {
	if e := r.allowed(p, rules.ManageRoom, filterDenied); e != nil {
		return nil, e
	}
	out := &kookboxv1.RoomTagFilterResult{}
	if e := r.ask(ctx, msgGetTagFilter{ctx: ctx, by: p.UserID, out: out, reply: make(chan *kookboxv1.Error, 1)}); e != nil {
		return nil, e
	}
	return out, nil
}

// SetRoomTagFilter replaces the tags that restrict the room's filler, replacing queued filler that no longer fits.
func (r *Room) SetRoomTagFilter(ctx context.Context, p auth.Principal, req *kookboxv1.SetRoomTagFilter) (*kookboxv1.RoomTagFilterResult, *kookboxv1.Error) {
	if e := r.allowed(p, rules.ManageRoom, filterDenied); e != nil {
		return nil, e
	}
	f := TagFilter{Only: slices.Clone(req.GetOnly()), Never: slices.Clone(req.GetNever())}
	if e := validFilter(f); e != nil {
		return nil, e
	}
	out := &kookboxv1.RoomTagFilterResult{}
	if e := r.ask(ctx, msgSetTagFilter{ctx: ctx, by: p.UserID, filter: f, out: out, reply: make(chan *kookboxv1.Error, 1)}); e != nil {
		return nil, e
	}
	return out, nil
}

func validFilter(f TagFilter) *kookboxv1.Error {
	if len(f.Only) > MaxFilterTags || len(f.Never) > MaxFilterTags {
		return invalidErr("a filler tag list holds at most 32 tags")
	}
	all := slices.Concat(f.Only, f.Never)
	for i, t := range all {
		if !theme.ValidSlug(t) {
			return invalidErr("a tag is 1-40 lowercase letters, digits or dashes")
		}
		if slices.Contains(all[:i], t) {
			return invalidErr("the tag " + t + " is listed twice")
		}
	}
	return nil
}

func (r *Room) getTagFilter(m msgGetTagFilter) {
	if e := r.still(m.by, rules.ManageRoom, filterDenied); e != nil {
		m.reply <- e
		return
	}
	f, err := r.cfg.Store.TagFilter(m.ctx, r.cfg.ID)
	if err != nil {
		r.log.Error("loading the tag filter", "err", err)
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
		return
	}
	m.reply <- r.fillFilter(m.ctx, m.out, f)
}

func (r *Room) setTagFilter(ctx context.Context, m msgSetTagFilter) error {
	if m.ctx.Err() != nil {
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
		return nil
	}
	if e := r.still(m.by, rules.ManageRoom, filterDenied); e != nil {
		m.reply <- e
		return nil
	}
	var unknown ErrUnknownTag
	switch err := r.cfg.Store.SetTagFilter(m.ctx, r.cfg.ID, m.filter); {
	case errors.As(err, &unknown):
		m.reply <- invalidErr("there is no library tag " + unknown.Tag)
		return nil
	case err != nil:
		r.log.Error("saving the tag filter", "err", err)
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
		return nil
	}
	m.reply <- r.fillFilter(m.ctx, m.out, m.filter)
	r.broadcastUnsequenced(func(ev *kookboxv1.Event) {
		ev.Body = &kookboxv1.Event_TagsChanged{TagsChanged: &kookboxv1.TagsChanged{}}
	}, gateway.Subscription.Tags)
	return r.reseason(ctx, true, true)
}

func (r *Room) fillFilter(ctx context.Context, out *kookboxv1.RoomTagFilterResult, f TagFilter) *kookboxv1.Error {
	n, err := r.cfg.Store.FilterMatches(ctx, r.cfg.ID, Season{Tags: r.ov.tags}, r.unplayable(ctx), time.Now())
	if err != nil {
		r.log.Error("counting tag filter matches", "err", err)
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
	}
	out.Only, out.Never, out.Matching = slices.Sorted(slices.Values(f.Only)), slices.Sorted(slices.Values(f.Never)), uint32(n)
	return nil
}
