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

func (ops pendingOps) swap(old, e *Entry, kind opKind) {
	for i := range ops {
		if ops[i].entry == old {
			ops[i].entry, ops[i].kind = e, kind
		}
	}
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
	gaps         []gap
	fills        []fill
}

type fill struct {
	entry     *Entry
	gapArtist int64
	spare     bool
}

// gap is the slot just before entry before, which needs a filler not by artist; joined is the dropped request that held it, if any.
type gap struct {
	before *Entry
	artist int64
	joined *Entry
}

// cut removes the entry at i, moving any gap anchored on it to the entry that now holds its slot.
func (p *requestPlan) cut(i int) {
	e := p.up[i]
	p.up = slices.Delete(p.up, i, i+1)
	for k := range p.gaps {
		if p.gaps[k].before == e && i < len(p.up) {
			p.gaps[k].before = p.up[i]
		}
	}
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

func artistsOf(es []*Entry) []int64 {
	out := make([]int64, len(es))
	for i, e := range es {
		out[i] = e.Track.ArtistID
	}
	return out
}

func gapArtists(gaps []gap) []int64 {
	out := make([]int64, len(gaps))
	for i, g := range gaps {
		out[i] = g.artist
	}
	return out
}

// boundary is what the queue plays after for the artist rule: head, else the last track that started.
func (r *Room) boundary(head *Entry) *Entry {
	if head == nil {
		return r.lastStarted
	}
	return head
}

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
	playing, after := itemPtr(r.head), itemPtr(r.boundary(r.head))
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
		req := takeCopy(p, after, items, e)
		if req != e {
			items = itemsOf(p.up)
		}
		accepted = append(accepted, req)
	}
	if err := r.fillGaps(ctx, p, after); err != nil {
		return nil, err
	}
	items = itemsOf(p.up)
	if consecutiveOK {
		idx := rules.RequestIndex(items)
		p.up = slices.Concat(p.up[:idx], accepted, p.up[idx:])
		for k, e := range accepted {
			p.requestedOps.insert(idx+k, e)
		}
		p.added = accepted
	} else {
		for _, e := range accepted {
			if err := r.place(ctx, p, after, e); err != nil {
				return nil, err
			}
		}
	}
	p.up, p.trimmed = trimFillers(p.up, r.cfg.Upcoming)
	return p, nil
}

// takeCopy turns the track's upcoming filler copy, if any, into the request, keeping its entry id for the player.
func takeCopy(p *requestPlan, after *rules.Item, items []rules.Item, e *Entry) *Entry {
	i := rules.FillerCopy(items, e.Track.ID)
	if i < 0 {
		return e
	}
	artist, separates := rules.Separates(after, items, i)
	c := p.up[i]
	req := *e
	req.ID = c.ID
	p.cut(i)
	p.requested = append(p.requested, &req)
	p.replacedOps.remove(c)
	if separates {
		p.gaps = append(p.gaps, gap{before: p.up[i], artist: artist})
	}
	return &req
}

func (r *Room) fillGaps(ctx context.Context, p *requestPlan, after *rules.Item) error {
	gaps := openGaps(p.up, p.gaps, after)
	p.gaps = nil
	if len(gaps) == 0 {
		return nil
	}
	cands, drawn, pick, err := r.separatorPicks(ctx, p, gaps)
	if err != nil {
		return err
	}
	for k, c := range pick {
		if c < 0 {
			continue
		}
		sep := cands[c]
		spare := c >= drawn
		if spare {
			p.up = without(p.up, sep)
		}
		i := slices.Index(p.up, gaps[k].before)
		p.up = inserted(p.up, i, sep)
		if spare {
			p.replacedOps.move(i, sep)
		} else {
			p.replacedOps.insert(i, sep)
		}
		p.fills = append(p.fills, fill{entry: sep, gapArtist: gaps[k].artist, spare: spare})
	}
	return nil
}

// separatorPicks assigns each gap a candidate from fresh draws and the trailing fillers; the first drawn candidates are the draws.
func (r *Room) separatorPicks(ctx context.Context, p *requestPlan, gaps []gap) (cands []*Entry, drawn int, pick []int, err error) {
	var draws []*Entry
	for _, g := range gaps {
		sep, err := r.separator(ctx, p, g.artist)
		if err != nil {
			return nil, 0, nil, err
		}
		if sep != nil {
			draws = append(draws, sep)
		}
	}
	var spares []*Entry
	for _, e := range p.up[rules.RequestIndex(itemsOf(p.up)):] {
		if !slices.Contains(p.doomed, e) {
			spares = append(spares, e)
		}
	}
	cands = slices.Concat(draws, spares)
	pick = rules.AssignSpares(gapArtists(gaps), artistsOf(cands))
	more, err := r.donorDraws(ctx, p, gaps, cands, pick)
	if err != nil || len(more) == 0 {
		return cands, len(draws), pick, err
	}
	draws = append(draws, more...)
	cands = slices.Concat(draws, spares)
	return cands, len(draws), rules.AssignSpares(gapArtists(gaps), artistsOf(cands)), nil
}

// donorDraws draws, for each gap left open, a track that a filled gap could take instead, freeing that gap's pick; each filled gap donates once.
func (r *Room) donorDraws(ctx context.Context, p *requestPlan, gaps []gap, cands []*Entry, pick []int) ([]*Entry, error) {
	var more []*Entry
	donated := make([]bool, len(gaps))
	for g, c := range pick {
		if c >= 0 {
			continue
		}
		artist := gaps[g].artist
		for h, d := range pick {
			if d < 0 || donated[h] || gaps[h].artist == artist || cands[d].Track.ArtistID == artist {
				continue
			}
			donated[h] = true
			sep, err := r.separator(ctx, p, gaps[h].artist)
			if err != nil {
				return nil, err
			}
			if sep != nil {
				more = append(more, sep)
			}
			break
		}
	}
	return more, nil
}

// openGaps keeps one gap per run that still lacks a separator.
func openGaps(up []*Entry, gaps []gap, after *rules.Item) []gap {
	items := itemsOf(up)
	seen := map[int]bool{}
	var out []gap
	for _, g := range gaps {
		hi, ok := rules.Unseparated(after, items, slices.Index(up, g.before), g.artist)
		if ok && !seen[hi] {
			seen[hi] = true
			out = append(out, g)
		}
	}
	return out
}

// dropSpec is what to drop: lead is an unstarted head going with drop, checked as a separator but removed without a queue op;
// front also separates after from the queue's first request.
type dropSpec struct {
	after *Entry
	lead  *Entry
	drop  []*Entry
	front bool
}

// dropPlan removes the dropped entries from the upcoming queue, refilling the slot of any filler that alone kept same-artist requests apart.
func (r *Room) dropPlan(ctx context.Context, d dropSpec, separate bool) (*requestPlan, error) {
	drop := d.drop
	if d.lead != nil {
		drop = append([]*Entry{d.lead}, drop...)
	}
	p := &requestPlan{up: withHead(d.lead, r.upcoming), doomed: drop}
	p.gaps = slices.Clone(r.pendingGaps)
	isRequest := func(e *Entry) bool { return e.Kind == Request }
	requestsFirst := slices.Concat(
		slices.DeleteFunc(slices.Clone(drop), func(e *Entry) bool { return !isRequest(e) }),
		slices.DeleteFunc(slices.Clone(drop), isRequest),
	)
	after := itemPtr(d.after)
	for _, e := range requestsFirst {
		i := slices.Index(p.up, e)
		if i < 0 {
			continue
		}
		g, ok := apart(after, p.up, i)
		p.cut(i)
		if e != d.lead {
			p.replacedOps.remove(e)
		}
		if ok {
			g.before = p.up[i]
			p.gaps = append(p.gaps, g)
		}
	}
	if artist, ok := rules.FrontGap(after, itemsOf(p.up)); d.front && ok {
		p.gaps = append(p.gaps, gap{before: p.up[0], artist: artist})
	}
	if !separate || r.cfg.AllowConsecutiveArtists {
		p.gaps = nil
	}
	p.gaps = slices.DeleteFunc(p.gaps, func(g gap) bool { return r.joinAllowed(p.up, d.after, g) })
	return p, r.fillGaps(ctx, p, after)
}

// apart reports the gap removing the entry at i would open between two requests by one artist; the gap's before is left for the caller.
func apart(after *rules.Item, up []*Entry, i int) (gap, bool) {
	items := itemsOf(up)
	if artist, ok := rules.Separates(after, items, i); ok {
		return gap{artist: artist}, true
	}
	if artist, ok := rules.Joins(after, items, i); ok {
		return gap{artist: artist, joined: up[i]}, true
	}
	return gap{}, false
}

// joinAllowed reports whether the requests a joined gap would separate may sit together: by the later requester's permission, or as one album request.
func (r *Room) joinAllowed(up []*Entry, after *Entry, g gap) bool {
	if g.joined == nil {
		return false
	}
	hi, ok := rules.Unseparated(itemPtr(after), itemsOf(up), slices.Index(up, g.before), g.artist)
	if !ok {
		return true
	}
	right, left := up[hi], after
	for _, e := range slices.Backward(up[:hi]) {
		if e.Kind == Request {
			left = e
			break
		}
	}
	if r.cfg.Permissions.Allows(right.RequestedBy, rules.RequestConsecutiveArtistTracks) {
		return true
	}
	return sameAlbumRequest(left, g.joined) && sameAlbumRequest(g.joined, right)
}

func sameAlbumRequest(a, b *Entry) bool {
	return a != nil && a.Track.Album != "" && a.Track.Album == b.Track.Album && a.RequestedBy == b.RequestedBy
}

const separatorAttempts = 3

// commitDrop commits a drop; when a drawn separator vanishes before the commit it redraws, then drops without one.
func (r *Room) commitDrop(ctx context.Context, d dropSpec, change func(up []*Entry) Change) ([]*Entry, pendingOps, error) {
	for attempt := 0; ; attempt++ {
		separate := attempt < separatorAttempts
		p, err := r.dropPlan(ctx, d, separate)
		if err != nil {
			return nil, nil, err
		}
		err = r.commit(ctx, change(p.up))
		if err == nil {
			r.pendingGaps = nil
			return p.up, p.replacedOps, nil
		}
		if !errors.Is(err, ErrGone) || !separate {
			return nil, nil, err
		}
	}
}

func (r *Room) place(ctx context.Context, p *requestPlan, after *rules.Item, e *Entry) error {
	pl := rules.Place(after, itemsOf(p.up), e.Track.ArtistID)
	idx := pl.Index
	if pl.NeedSeparator {
		sep, err := r.separator(ctx, p, e.Track.ArtistID)
		moved := false
		if err == nil && sep == nil {
			sep, moved, err = r.donorSeparator(ctx, p, e.Track.ArtistID)
		}
		if err != nil {
			return err
		}
		if sep != nil {
			p.up = inserted(p.up, idx, sep)
			if moved {
				p.requestedOps.move(idx, sep)
			} else {
				p.requestedOps.insert(idx, sep)
			}
			idx++
		}
	}
	p.up = inserted(p.up, idx, e)
	p.requestedOps.insert(idx, e)
	p.added = append(p.added, e)
	return nil
}

// donorSeparator frees a gap's separator, not by artist, by refilling its gap with a fresh draw or a trailing filler;
// moved reports the separator is a queued spare, so it must be moved rather than inserted.
func (r *Room) donorSeparator(ctx context.Context, p *requestPlan, artist int64) (sep *Entry, moved bool, err error) {
	for len(p.fills) > 0 {
		f := p.fills[0]
		p.fills = p.fills[1:]
		if f.entry.Track.ArtistID == artist {
			continue
		}
		sub, err := r.separator(ctx, p, f.gapArtist)
		if err != nil {
			return nil, false, err
		}
		kind := opInsert
		if sub == nil {
			sub, kind = trailingFiller(p.up, f.gapArtist), opMove
		}
		if sub == nil {
			continue
		}
		p.up = without(p.up, sub)
		p.up[slices.Index(p.up, f.entry)] = sub
		p.replacedOps.swap(f.entry, sub, kind)
		return f.entry, f.spare, nil
	}
	return nil, false, nil
}

func trailingFiller(up []*Entry, notArtist int64) *Entry {
	for _, e := range up[rules.RequestIndex(itemsOf(up)):] {
		if e.Track.ArtistID != notArtist {
			return e
		}
	}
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
