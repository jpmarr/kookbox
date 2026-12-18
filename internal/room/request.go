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

func (ops pendingOps) render(entry func(*Entry) *kookboxv1.QueueEntry) []*kookboxv1.QueueOp {
	out := make([]*kookboxv1.QueueOp, len(ops))
	for i, op := range ops {
		if op.insert {
			out[i] = insertOp(op.index, entry(op.entry))
		} else {
			out[i] = removeOp(op.entry)
		}
	}
	return out
}

type requestPlan struct {
	up           []*Entry
	added        []*Entry
	requested    []*Entry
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

func (r *Room) planRequest(ctx context.Context, entries []*Entry, consecutiveOK bool) (*requestPlan, error) {
	p := &requestPlan{up: slices.Clone(r.upcoming)}
	for _, e := range entries {
		p.exclude = append(p.exclude, e.Track.ID)
	}
	playing := r.playingItem()
	items := itemsOf(p.up)
	seen := map[int64]bool{}
	var accepted []*Entry
	for _, e := range entries {
		why := rules.Check(playing, items, e.Track.ID)
		if why == rules.Accepted && seen[e.Track.ID] {
			why = rules.AlreadyRequested
		}
		if why != rules.Accepted {
			if p.rejected == rules.Accepted {
				p.rejected = why
			}
			continue
		}
		seen[e.Track.ID] = true
		e.CreatedAt = time.Now()
		req, err := r.takeCopy(ctx, p, playing, items, e)
		if err != nil {
			return nil, err
		}
		if req != e {
			items = itemsOf(p.up)
		}
		accepted = append(accepted, req)
	}
	if consecutiveOK {
		idx := rules.RequestIndex(items)
		p.up = slices.Concat(p.up[:idx], accepted, p.up[idx:])
		for k, e := range accepted {
			p.requestedOps.insert(idx+k, e)
		}
		p.added = accepted
	} else {
		for _, e := range accepted {
			if err := r.place(ctx, p, playing, e); err != nil {
				return nil, err
			}
		}
	}
	p.up, p.trimmed = trimFillers(p.up, r.cfg.Upcoming)
	return p, nil
}

// takeCopy turns the track's upcoming filler copy, if any, into the request, keeping its entry id for the player.
func (r *Room) takeCopy(ctx context.Context, p *requestPlan, playing *rules.Item, items []rules.Item, e *Entry) (*Entry, error) {
	i := rules.FillerCopy(items, e.Track.ID)
	if i < 0 {
		return e, nil
	}
	artist, separates := rules.Separates(playing, items, i)
	c := p.up[i]
	req := *e
	req.ID = c.ID
	p.up = without(p.up, c)
	p.requested = append(p.requested, &req)
	p.replacedOps.remove(c)
	if separates {
		return &req, r.reseparate(ctx, p, i, artist)
	}
	return &req, nil
}

func (r *Room) reseparate(ctx context.Context, p *requestPlan, i int, artistID int64) error {
	sep, err := r.separator(ctx, p, artistID)
	if err != nil {
		return err
	}
	if sep == nil {
		tail := rules.RequestIndex(itemsOf(p.up))
		j := slices.IndexFunc(p.up[tail:], func(e *Entry) bool { return e.Track.ArtistID != artistID })
		if j < 0 {
			return nil
		}
		sep = p.up[tail+j]
		p.up = without(p.up, sep)
		p.replacedOps.remove(sep)
	}
	p.up = inserted(p.up, i, sep)
	p.replacedOps.insert(i, sep)
	return nil
}

func (r *Room) place(ctx context.Context, p *requestPlan, playing *rules.Item, e *Entry) error {
	pl := rules.Place(playing, itemsOf(p.up), e.Track.ArtistID)
	idx := pl.Index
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
	p.up = inserted(p.up, idx, e)
	p.requestedOps.insert(idx, e)
	p.added = append(p.added, e)
	return nil
}

// separator draws a filler by any artist but the given one; nil when the library has none to spare.
func (r *Room) separator(ctx context.Context, p *requestPlan, artistID int64) (*Entry, error) {
	t, ok, err := r.cfg.Store.Draw(ctx, r.cfg.ID, DrawOpts{
		Eligible: r.cfg.Eligible, ExcludeArtist: artistID, ExcludeTracks: p.exclude, SkipSources: r.unplayable(ctx), Season: r.season(),
	}, time.Now())
	if err != nil || !ok {
		return nil, err
	}
	p.exclude = append(p.exclude, t.ID)
	return &Entry{Track: t, Kind: Filler, CreatedAt: time.Now()}, nil
}
