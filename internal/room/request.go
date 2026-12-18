package room

import (
	"context"
	"errors"
	"slices"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/rules"
)

// pendingOps are queue ops recorded before commit, rendered once entries have IDs.
type pendingOps []pendingOp

type pendingOp struct {
	kind  opKind
	index int
	entry *Entry
}

type opKind int

const (
	opRemove opKind = iota
	opInsert
	opMove
)

func (ops *pendingOps) insert(i int, e *Entry) {
	*ops = append(*ops, pendingOp{kind: opInsert, index: i, entry: e})
}
func (ops *pendingOps) remove(e *Entry) { *ops = append(*ops, pendingOp{entry: e}) }
func (ops *pendingOps) move(i int, e *Entry) {
	*ops = append(*ops, pendingOp{kind: opMove, index: i, entry: e})
}

func (ops pendingOps) render(entry func(*Entry) *kookboxv1.QueueEntry) []*kookboxv1.QueueOp {
	out := make([]*kookboxv1.QueueOp, len(ops))
	for i, op := range ops {
		switch op.kind {
		case opInsert:
			out[i] = insertOp(op.index, entry(op.entry))
		case opMove:
			out[i] = moveOp(op.index, op.entry)
		default:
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
	doomed       []*Entry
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

func (r *Room) playingItem() *rules.Item { return itemPtr(r.head) }

func itemPtr(e *Entry) *rules.Item {
	if e == nil {
		return nil
	}
	it := itemOf(e)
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

// reseparate fills gap i between two requests by artistID with another artist's filler: a fresh draw, else a trailing filler moved up.
func (r *Room) reseparate(ctx context.Context, p *requestPlan, i int, artistID int64) error {
	sep, err := r.separator(ctx, p, artistID)
	if err != nil {
		return err
	}
	if sep != nil {
		p.up = inserted(p.up, i, sep)
		p.replacedOps.insert(i, sep)
		return nil
	}
	tail := rules.RequestIndex(itemsOf(p.up))
	j := slices.IndexFunc(p.up[tail:], func(e *Entry) bool {
		return e.Track.ArtistID != artistID && !slices.Contains(p.doomed, e)
	})
	if j < 0 {
		return nil
	}
	sep = p.up[tail+j]
	p.up = inserted(without(p.up, sep), i, sep)
	p.replacedOps.move(i, sep)
	return nil
}

// dropPlan removes drop from the upcoming queue, refilling the slot of any filler that alone kept same-artist requests apart.
func (r *Room) dropPlan(ctx context.Context, playing *rules.Item, drop []*Entry, separate bool) (*requestPlan, error) {
	p := &requestPlan{up: slices.Clone(r.upcoming), doomed: drop}
	isRequest := func(e *Entry) bool { return e.Kind == Request }
	requestsFirst := slices.Concat(
		slices.DeleteFunc(slices.Clone(drop), func(e *Entry) bool { return !isRequest(e) }),
		slices.DeleteFunc(slices.Clone(drop), isRequest),
	)
	for _, e := range requestsFirst {
		i := slices.Index(p.up, e)
		if i < 0 {
			continue
		}
		artist, separates := rules.Separates(playing, itemsOf(p.up), i)
		p.up = slices.Delete(p.up, i, i+1)
		p.replacedOps.remove(e)
		if separates && separate && !r.cfg.AllowConsecutiveArtists {
			if err := r.reseparate(ctx, p, i, artist); err != nil {
				return nil, err
			}
		}
	}
	return p, nil
}

const separatorAttempts = 3

// commitDrop commits dropping entries; when a drawn separator vanishes before the commit it redraws, then drops without one.
func (r *Room) commitDrop(ctx context.Context, playing *rules.Item, drop []*Entry, change func(up []*Entry) Change) ([]*Entry, pendingOps, error) {
	for attempt := 0; ; attempt++ {
		separate := attempt < separatorAttempts
		p, err := r.dropPlan(ctx, playing, drop, separate)
		if err != nil {
			return nil, nil, err
		}
		err = r.commit(ctx, change(p.up))
		if err == nil {
			return p.up, p.replacedOps, nil
		}
		if !errors.Is(err, ErrGone) || !separate {
			return nil, nil, err
		}
	}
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
