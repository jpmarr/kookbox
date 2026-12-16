package room

import (
	"context"
	"slices"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/rules"
)

// pendingOps are queue ops recorded before commit, rendered once entries have IDs.
type pendingOps []pendingOp

type pendingOp struct {
	insert bool
	index  int
	entry  *Entry
}

func (ops *pendingOps) insert(i int, e *Entry) {
	*ops = append(*ops, pendingOp{insert: true, index: i, entry: e})
}
func (ops *pendingOps) remove(e *Entry) { *ops = append(*ops, pendingOp{entry: e}) }

func (ops pendingOps) render() []*kookboxv1.QueueOp {
	out := make([]*kookboxv1.QueueOp, len(ops))
	for i, op := range ops {
		if op.insert {
			out[i] = insertOp(op.index, op.entry)
		} else {
			out[i] = removeOp(op.entry)
		}
	}
	return out
}

type requestPlan struct {
	up           []*Entry
	added        []*Entry
	replaced     []*Entry
	trimmed      []*Entry
	rejected     rules.Rejection
	replacedOps  pendingOps
	requestedOps pendingOps
	exclude      []int64
}

func itemOf(e *Entry) rules.Item {
	return rules.Item{TrackID: e.Track.ID, ArtistID: e.Track.ArtistID, Request: e.Kind == Request}
}

func itemsOf(es []*Entry) []rules.Item {
	out := make([]rules.Item, len(es))
	for i, e := range es {
		out[i] = itemOf(e)
	}
	return out
}

func (r *Room) playingItem() *rules.Item {
	if r.head == nil {
		return nil
	}
	it := itemOf(r.head)
	return &it
}

// planRequest removes filler copies of the requested tracks, then places each accepted request.
func (r *Room) planRequest(ctx context.Context, entries []*Entry, consecutiveOK bool) (*requestPlan, error) {
	p := &requestPlan{up: slices.Clone(r.upcoming)}
	for _, e := range entries {
		p.exclude = append(p.exclude, e.Track.ID)
	}
	playing := r.playingItem()
	var accepted []*Entry
	for _, e := range entries {
		why := rules.Check(playing, itemsOf(p.up), e.Track.ID)
		if why == rules.Accepted && slices.ContainsFunc(accepted, func(a *Entry) bool { return a.Track.ID == e.Track.ID }) {
			why = rules.AlreadyRequested
		}
		if why != rules.Accepted {
			if p.rejected == rules.Accepted {
				p.rejected = why
			}
			continue
		}
		accepted = append(accepted, e)
		if err := r.replaceCopy(ctx, p, playing, e.Track.ID); err != nil {
			return nil, err
		}
	}
	for _, e := range accepted {
		if err := r.place(ctx, p, playing, e, consecutiveOK); err != nil {
			return nil, err
		}
	}
	p.up, p.trimmed = trimFillers(p.up, r.cfg.Upcoming)
	return p, nil
}

func (r *Room) replaceCopy(ctx context.Context, p *requestPlan, playing *rules.Item, trackID int64) error {
	i := rules.FillerCopy(itemsOf(p.up), trackID)
	if i < 0 {
		return nil
	}
	artist, separates := rules.Separates(playing, itemsOf(p.up), i)
	c := p.up[i]
	p.up = without(p.up, c)
	p.replaced = append(p.replaced, c)
	p.replacedOps.remove(c)
	if !separates {
		return nil
	}
	sep, err := r.separator(ctx, p, artist)
	if err != nil || sep == nil {
		return err
	}
	p.up = inserted(p.up, i, sep)
	p.replacedOps.insert(i, sep)
	return nil
}

func (r *Room) place(ctx context.Context, p *requestPlan, playing *rules.Item, e *Entry, consecutiveOK bool) error {
	e.CreatedAt = time.Now()
	idx := rules.RequestIndex(itemsOf(p.up))
	if !consecutiveOK {
		pl := rules.Place(playing, itemsOf(p.up), e.Track.ArtistID)
		idx = pl.Index
		if pl.NeedSeparator {
			sep, err := r.separator(ctx, p, e.Track.ArtistID)
			if err != nil {
				return err
			}
			if sep != nil {
				p.up = inserted(p.up, idx, sep)
				p.requestedOps.insert(idx, sep)
				idx++
			}
		}
	}
	p.up = inserted(p.up, idx, e)
	p.requestedOps.insert(idx, e)
	p.added = append(p.added, e)
	return nil
}

// separator draws a filler by any artist but the given one; nil when the library has none to spare.
func (r *Room) separator(ctx context.Context, p *requestPlan, artistID int64) (*Entry, error) {
	t, ok, err := r.cfg.Store.Draw(ctx, r.cfg.ID, DrawOpts{
		Eligible: r.cfg.Eligible, ExcludeArtist: artistID, ExcludeTracks: p.exclude,
	}, time.Now())
	if err != nil || !ok {
		return nil, err
	}
	p.exclude = append(p.exclude, t.ID)
	return &Entry{Track: t, Kind: Filler, CreatedAt: time.Now()}, nil
}
