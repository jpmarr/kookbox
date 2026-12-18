package room

import (
	"bytes"
	"cmp"
	"context"
	"fmt"
	"math/rand/v2"
	"slices"
	"strings"
	"time"
	"unicode/utf8"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/theme"
)

const (
	eventsDenied  = "you can't change this room's events"
	seasonsDenied = "you can't change this room's seasonal tracks"

	// Fillers at the front kept through a season change unless they fall out of season.
	seasonKeep = 2

	maxTrackSeasons = 8

	eventRecheck = 24 * time.Hour
)

type resync int

const (
	resyncChanged resync = iota
	resyncAlways
	// resyncLoad leaves refilling and cueing to the load that follows.
	resyncLoad
)

type (
	msgEventTick struct{ gen int }
	msgPutEvent  struct {
		ctx    context.Context
		by     string
		event  StoredEvent
		local  *[2]string
		create bool
		reply  chan *kookboxv1.Error
	}
	msgDeleteEvent struct {
		ctx   context.Context
		by    string
		id    string
		reply chan *kookboxv1.Error
	}
	msgListEvents struct {
		by    string
		out   *kookboxv1.ListRoomEventsResult
		reply chan *kookboxv1.Error
	}
	msgSetSeasons struct {
		ctx     context.Context
		by      string
		trackID int64
		seasons []TrackSeason
		reply   chan *kookboxv1.Error
	}
)

func (m msgPutEvent) errReply() chan *kookboxv1.Error    { return m.reply }
func (m msgDeleteEvent) errReply() chan *kookboxv1.Error { return m.reply }
func (m msgListEvents) errReply() chan *kookboxv1.Error  { return m.reply }
func (m msgSetSeasons) errReply() chan *kookboxv1.Error  { return m.reply }

type overlays struct {
	stored  []StoredEvent
	all     []theme.Event
	tags    []string
	share   int
	today   theme.MonthDay
	windows bool
	timer   *time.Timer
	gen     int
	// changed: the events were edited since RoomEventsChanged was last sent.
	changed bool
}

// PutRoomEvent creates or replaces an event overlay.
func (r *Room) PutRoomEvent(ctx context.Context, p auth.Principal, req *kookboxv1.PutRoomEvent) (*kookboxv1.PutRoomEventResult, *kookboxv1.Error) {
	if e := r.allowed(p, rules.ManageRoom, eventsDenied); e != nil {
		return nil, e
	}
	ev, local, e := storedEvent(req.GetEvent())
	if e != nil {
		return nil, e
	}
	if e := r.ask(ctx, msgPutEvent{ctx: ctx, by: p.UserID, event: ev, local: local, create: req.GetCreateOnly(), reply: make(chan *kookboxv1.Error, 1)}); e != nil {
		return nil, e
	}
	return &kookboxv1.PutRoomEventResult{}, nil
}

// DeleteRoomEvent removes an event overlay, reverting it at once if it is active.
func (r *Room) DeleteRoomEvent(ctx context.Context, p auth.Principal, req *kookboxv1.DeleteRoomEvent) (*kookboxv1.DeleteRoomEventResult, *kookboxv1.Error) {
	if e := r.allowed(p, rules.ManageRoom, eventsDenied); e != nil {
		return nil, e
	}
	if e := r.ask(ctx, msgDeleteEvent{ctx: ctx, by: p.UserID, id: req.GetId(), reply: make(chan *kookboxv1.Error, 1)}); e != nil {
		return nil, e
	}
	return &kookboxv1.DeleteRoomEventResult{}, nil
}

// ListRoomEvents returns the room's events and which are active now.
func (r *Room) ListRoomEvents(ctx context.Context, p auth.Principal, _ *kookboxv1.ListRoomEvents) (*kookboxv1.ListRoomEventsResult, *kookboxv1.Error) {
	if e := r.allowed(p, rules.ManageRoom, eventsDenied); e != nil {
		return nil, e
	}
	out := &kookboxv1.ListRoomEventsResult{}
	if e := r.ask(ctx, msgListEvents{by: p.UserID, out: out, reply: make(chan *kookboxv1.Error, 1)}); e != nil {
		return nil, e
	}
	return out, nil
}

// SetTrackSeasons replaces a track's seasons in this room.
func (r *Room) SetTrackSeasons(ctx context.Context, p auth.Principal, req *kookboxv1.SetTrackSeasons) (*kookboxv1.SetTrackSeasonsResult, *kookboxv1.Error) {
	if e := r.allowed(p, rules.ManageRoom, seasonsDenied); e != nil {
		return nil, e
	}
	seasons, e := trackSeasons(req.GetSeasons())
	if e != nil {
		return nil, e
	}
	t, e := r.resolve(ctx, req.GetTrack(), false)
	if e != nil {
		return nil, e
	}
	m := msgSetSeasons{ctx: ctx, by: p.UserID, trackID: t.ID, seasons: seasons, reply: make(chan *kookboxv1.Error, 1)}
	if e := r.ask(ctx, m); e != nil {
		return nil, e
	}
	return &kookboxv1.SetTrackSeasonsResult{}, nil
}

func monthDay(md *kookboxv1.MonthDay) theme.MonthDay {
	return theme.MonthDay{Month: time.Month(md.GetMonth()), Day: int(md.GetDay())}
}

func yearlyWindow(w *kookboxv1.YearlyWindow) (*theme.Window, *kookboxv1.Error) {
	out := &theme.Window{Start: monthDay(w.GetStart()), End: monthDay(w.GetEnd())}
	if err := out.Validate(); err != nil {
		return nil, invalidErr(err.Error())
	}
	return out, nil
}

func protoMonthDay(md theme.MonthDay) *kookboxv1.MonthDay {
	return &kookboxv1.MonthDay{Month: uint32(md.Month), Day: uint32(md.Day)}
}

func protoWindow(w *theme.Window) *kookboxv1.YearlyWindow {
	return &kookboxv1.YearlyWindow{Start: protoMonthDay(w.Start), End: protoMonthDay(w.End)}
}

func tagsValid(tags []string) bool {
	for _, t := range tags {
		if !theme.ValidSlug(t) {
			return false
		}
	}
	return true
}

// storedEvent returns the span's wall-clock times when they are set; the room converts them in its zone.
func storedEvent(pe *kookboxv1.RoomEvent) (StoredEvent, *[2]string, *kookboxv1.Error) {
	switch {
	case !theme.ValidSlug(pe.GetId()):
		return StoredEvent{}, nil, invalidErr("an event id is 1-40 lowercase letters, digits or dashes")
	case utf8.RuneCountInString(pe.GetName()) > theme.MaxEventName:
		return StoredEvent{}, nil, invalidErr("the event name is too long")
	case pe.GetPriority() < -theme.MaxEventPriority || pe.GetPriority() > theme.MaxEventPriority:
		return StoredEvent{}, nil, invalidErr("priority must be between -1000 and 1000")
	case pe.GetSeasonShare() > theme.MaxSeasonShare:
		return StoredEvent{}, nil, invalidErr("season share must be between 0 and 100")
	case len(pe.GetSeasonTags()) > theme.MaxEventTags || !tagsValid(pe.GetSeasonTags()):
		return StoredEvent{}, nil, invalidErr("season tags are up to 16 lowercase slugs")
	}
	ev := StoredEvent{
		ID: pe.GetId(), Name: pe.GetName(), Priority: int(pe.GetPriority()), Enabled: pe.GetEnabled(),
		Patch: []byte(cmp.Or(strings.TrimSpace(pe.GetPatchJson()), "{}")), Fx: slices.Compact(slices.Sorted(slices.Values(pe.GetFx()))),
		SeasonTags: slices.Compact(slices.Sorted(slices.Values(pe.GetSeasonTags()))), SeasonShare: int(pe.GetSeasonShare()),
	}
	var local *[2]string
	switch s := pe.GetSchedule().(type) {
	case *kookboxv1.RoomEvent_Once:
		if s.Once.GetStartsLocal() != "" || s.Once.GetEndsLocal() != "" {
			return ev, &[2]string{s.Once.GetStartsLocal(), s.Once.GetEndsLocal()}, nil
		}
		ev.Schedule.From = time.UnixMilli(s.Once.GetStartsAtUnixMs())
		ev.Schedule.Until = time.UnixMilli(s.Once.GetEndsAtUnixMs())
	case *kookboxv1.RoomEvent_Yearly:
		w, e := yearlyWindow(s.Yearly)
		if e != nil {
			return StoredEvent{}, nil, e
		}
		ev.Schedule.Yearly = w
	default:
		return StoredEvent{}, nil, invalidErr("an event needs a schedule")
	}
	if err := ev.Schedule.Validate(); err != nil {
		return StoredEvent{}, nil, invalidErr(err.Error())
	}
	return ev, local, nil
}

const localLayout = "2006-01-02T15:04"

func civilInstant(s string, loc *time.Location) (time.Time, bool) {
	t, err := time.Parse(localLayout, s)
	if err != nil {
		return time.Time{}, false
	}
	return rules.At(t.Year(), t.Month(), t.Day(), t.Hour(), t.Minute(), loc), true
}

func (r *Room) localSpan(ev *StoredEvent, local [2]string) *kookboxv1.Error {
	from, ok1 := civilInstant(local[0], r.q.loc)
	until, ok2 := civilInstant(local[1], r.q.loc)
	if !ok1 || !ok2 {
		return invalidErr("local times are YYYY-MM-DDTHH:MM")
	}
	ev.Schedule.From, ev.Schedule.Until = from, until
	if err := ev.Schedule.Validate(); err != nil {
		return invalidErr(err.Error())
	}
	return nil
}

func protoEvent(e StoredEvent, loc *time.Location) *kookboxv1.RoomEvent {
	out := &kookboxv1.RoomEvent{
		Id: e.ID, Name: e.Name, Priority: int32(e.Priority), Enabled: e.Enabled, PatchJson: string(e.Patch),
		Fx: e.Fx, SeasonTags: e.SeasonTags, SeasonShare: uint32(e.SeasonShare),
	}
	if w := e.Schedule.Yearly; w != nil {
		out.Schedule = &kookboxv1.RoomEvent_Yearly{Yearly: protoWindow(w)}
	} else {
		out.Schedule = &kookboxv1.RoomEvent_Once{Once: &kookboxv1.EventSpan{
			StartsAtUnixMs: e.Schedule.From.UnixMilli(), EndsAtUnixMs: e.Schedule.Until.UnixMilli(),
			StartsLocal: e.Schedule.From.In(loc).Format(localLayout), EndsLocal: e.Schedule.Until.In(loc).Format(localLayout),
		}}
	}
	return out
}

func trackSeasons(in []*kookboxv1.TrackSeason) ([]TrackSeason, *kookboxv1.Error) {
	if len(in) > maxTrackSeasons {
		return nil, invalidErr("a track has at most 8 seasons")
	}
	out := make([]TrackSeason, 0, len(in))
	for _, ts := range in {
		s := TrackSeason{Tag: ts.GetTag()}
		if s.Tag != "" && !theme.ValidSlug(s.Tag) {
			return nil, invalidErr("a season tag is 1-40 lowercase letters, digits or dashes")
		}
		if ts.GetWindow() != nil {
			w, e := yearlyWindow(ts.GetWindow())
			if e != nil {
				return nil, e
			}
			s.Window = w
		}
		if s.Tag == "" && s.Window == nil {
			return nil, invalidErr("a season needs a tag or a window")
		}
		out = append(out, s)
	}
	return out, nil
}

func (r *Room) compileEvents() { r.ov.all = r.compile(r.theme.skin, r.ov.stored, true) }

func (r *Room) compile(skin *theme.Schema, stored []StoredEvent, warn bool) []theme.Event {
	out := make([]theme.Event, 0, len(stored))
	for _, se := range stored {
		patch, errs := skin.Validate(se.Patch)
		if len(errs) > 0 && warn {
			r.log.Warn("dropped event tokens the skin doesn't accept", "event", se.ID, "skin", skin.ID, "errors", theme.Errors(errs))
		}
		out = append(out, theme.Event{
			ID: se.ID, Name: se.Name, Priority: se.Priority, Enabled: se.Enabled, Patch: patch, Fx: se.Fx,
			SeasonTags: se.SeasonTags, SeasonShare: se.SeasonShare, Schedule: se.Schedule,
		})
	}
	return out
}

// unreadable reports contrast failures the candidate theme and events add or worsen; existing ones may stay.
func (r *Room) unreadable(skin *theme.Schema, tokens theme.Tokens, events []theme.Event) *kookboxv1.Error {
	now := time.Now()
	var before []theme.Violation
	if skin.ID == r.theme.skin.ID {
		before = theme.Violations(r.theme.skin, r.theme.tokens, r.ov.all, now, r.q.loc)
	}
	after := theme.Violations(skin, tokens, events, now, r.q.loc)
	if regs := theme.Regressions(before, after); len(regs) > 0 {
		return invalidErr(theme.ViolationErrors(regs))
	}
	return nil
}

func (r *Room) installPacks(ctx context.Context) error {
	for _, p := range r.cfg.Packs {
		v, ok := p.Variants[r.theme.skin.ID]
		if !ok {
			continue
		}
		w := p.Window
		e := StoredEvent{ID: p.ID, Name: p.Name, Priority: p.Priority, Enabled: true, Patch: v.Patch, Fx: v.Fx,
			SeasonTags: p.SeasonTags, SeasonShare: p.SeasonShare, Schedule: theme.Schedule{Yearly: &w}}
		if err := r.cfg.Store.InstallPack(ctx, r.cfg.ID, e, time.Now()); err != nil {
			return err
		}
	}
	return nil
}

func packVariantIs(e StoredEvent, v theme.PackVariant) bool {
	return bytes.Equal(e.Patch, v.Patch) && slices.Equal(e.Fx, v.Fx)
}

// packFollow returns the managed pack events whose look differs from skin's variant, moved onto it.
func (r *Room) packFollow(skin *theme.Schema) []StoredEvent {
	var out []StoredEvent
	for _, e := range r.ov.stored {
		j := slices.IndexFunc(r.cfg.Packs, func(p theme.Pack) bool { return p.ID == e.ID })
		if !e.Managed || j < 0 {
			continue
		}
		v, ok := r.cfg.Packs[j].Variants[skin.ID]
		if !ok || packVariantIs(e, v) {
			continue
		}
		e.Patch, e.Fx = v.Patch, v.Fx
		out = append(out, e)
	}
	return out
}

func replaced(stored, events []StoredEvent) []StoredEvent {
	out := slices.Clone(stored)
	for _, e := range events {
		if i := slices.IndexFunc(out, func(x StoredEvent) bool { return x.ID == e.ID }); i >= 0 {
			out[i] = e
		}
	}
	return out
}

// loadEvents sets the active season; the caller reseasons the queue, widening when it reports true.
func (r *Room) loadEvents(ctx context.Context) (widen bool, err error) {
	if err := r.installPacks(ctx); err != nil {
		return false, err
	}
	stored, err := r.cfg.Store.Events(ctx, r.cfg.ID)
	if err != nil {
		return false, err
	}
	windows, err := r.cfg.Store.HasSeasonWindows(ctx, r.cfg.ID)
	if err != nil {
		return false, err
	}
	r.ov.stored, r.ov.windows = stored, windows
	if follow := r.packFollow(r.theme.skin); len(follow) > 0 {
		if err := r.cfg.Store.FollowPacks(ctx, r.cfg.ID, follow, time.Now()); err != nil {
			return false, err
		}
		r.ov.stored = replaced(r.ov.stored, follow)
	}
	r.compileEvents()
	_, widen = r.observeEvents(resyncLoad)
	return widen, nil
}

func seasonOf(active []theme.Event) (tags []string, share int) {
	for _, e := range active {
		tags = append(tags, e.SeasonTags...)
		share = max(share, e.SeasonShare)
	}
	slices.Sort(tags)
	return slices.Compact(tags), share
}

func (r *Room) applyEvents(ctx context.Context, how resync) error {
	changed, gained := r.observeEvents(how)
	if !changed {
		return nil
	}
	return r.reseason(ctx, gained, how != resyncLoad)
}

// observeEvents publishes the active events and season, reporting whether the queue needs reseasoning and whether a tag was gained.
func (r *Room) observeEvents(how resync) (changed, gained bool) {
	now := time.Now()
	active, next := theme.ActiveSet(r.ov.all, now, r.q.loc)
	tags, share := seasonOf(active)
	today := theme.Today(now, r.q.loc)
	gained = slices.ContainsFunc(tags, func(t string) bool { return !slices.Contains(r.ov.tags, t) })
	changed = how != resyncChanged || gained || !slices.Equal(tags, r.ov.tags) || (r.ov.windows && today != r.ov.today)
	if r.ov.changed || !slices.EqualFunc(active, r.theme.events, func(a, b theme.Event) bool { return a.ID == b.ID }) {
		r.ov.changed = false
		r.broadcastEventsChanged()
	}
	r.theme.events = active
	r.publishTheme()
	r.ov.tags, r.ov.share, r.ov.today = tags, share, today
	r.armEventTimer(now, next)
	return changed, gained
}

func (r *Room) armEventTimer(now, next time.Time) {
	r.stopEventTimer()
	if r.ov.windows {
		if m := rules.NextMidnight(now, r.q.loc); next.IsZero() || m.Before(next) {
			next = m
		}
	}
	if next.IsZero() {
		return
	}
	gen := r.ov.gen
	r.ov.timer = time.AfterFunc(min(max(next.Sub(now), 0), eventRecheck), func() { r.mb.post(msgEventTick{gen}) })
}

func (r *Room) stopEventTimer() {
	r.ov.gen++
	if r.ov.timer != nil {
		r.ov.timer.Stop()
		r.ov.timer = nil
	}
}

func (r *Room) eventTick(ctx context.Context, m msgEventTick) error {
	if m.gen != r.ov.gen {
		return nil
	}
	return r.applyEvents(ctx, resyncChanged)
}

// Each call rolls the boost afresh.
func (r *Room) season() Season {
	return Season{
		Today: theme.Today(time.Now(), r.q.loc),
		Tags:  r.ov.tags,
		Boost: r.ov.share > 0 && rand.IntN(theme.MaxSeasonShare) < r.ov.share,
	}
}

// widen also replaces the filler after the first seasonKeep; settle refills and cues.
func (r *Room) reseason(ctx context.Context, widen, settle bool) error {
	head, replace, expired, err := r.unseasonable(ctx, widen)
	if err != nil {
		return err
	}
	if head != nil || len(replace) > 0 {
		if err := r.replaceFillers(ctx, head, replace, expired); err != nil {
			return err
		}
	}
	if !settle {
		return nil
	}
	if err := r.refill(ctx); err != nil {
		return err
	}
	r.recue()
	return nil
}

func (r *Room) replaceFillers(ctx context.Context, head *Entry, replace, expired []*Entry) error {
	after := r.boundary(r.head)
	if head != nil {
		after = r.boundary(nil)
	}
	up, removed, moved, fresh, err := r.redraw(ctx, after, replace, expired)
	if err != nil {
		return err
	}
	c := Change{Removed: removed, Order: withHead(r.head, up)}
	if head != nil {
		c = Change{Removed: append(slices.Clone(removed), head), Order: up}
	}
	if err := r.commit(ctx, c); err != nil {
		return err
	}
	r.dropped(head, removed)
	r.upcoming = up
	ops := slices.Concat(removeOps(removed), removeOps(moved))
	for i, e := range up {
		if fresh[e] {
			ops = append(ops, insertOp(i, r.render(e)))
		}
	}
	r.publishQueue(kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_FILLER, "", ops)
	if head != nil {
		r.publishTrackRemoved(kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_FILLER, "")
	}
	return nil
}

func (r *Room) unseasonable(ctx context.Context, widen bool) (head *Entry, replace, expired []*Entry, err error) {
	fillerHead := r.head != nil && !r.headStarted && r.head.Kind == Filler
	var ids []int64
	if fillerHead {
		ids = append(ids, r.head.Track.ID)
	}
	for _, e := range r.upcoming {
		if e.Kind == Filler {
			ids = append(ids, e.Track.ID)
		}
	}
	out, err := r.cfg.Store.OutOfSeason(ctx, r.cfg.ID, ids, r.season())
	if err != nil {
		return nil, nil, nil, err
	}
	if fillerHead && slices.Contains(out, r.head.Track.ID) {
		head = r.head
	}
	fillers := 0
	for _, e := range r.upcoming {
		if e.Kind != Filler {
			continue
		}
		gone := slices.Contains(out, e.Track.ID)
		if gone {
			expired = append(expired, e)
		}
		if gone || (widen && fillers >= seasonKeep) {
			replace = append(replace, e)
		}
		fillers++
	}
	return head, replace, expired, nil
}

// A filler that alone keeps same-artist requests apart gets another artist's track, a spare moved up, or stays.
func (r *Room) redraw(ctx context.Context, after *rules.Item, replace, expired []*Entry) (up, removed, moved []*Entry, fresh map[*Entry]bool, err error) {
	up, fresh = slices.Clone(r.upcoming), map[*Entry]bool{}
	var exclude []int64
	for _, e := range up {
		if !slices.Contains(replace, e) {
			exclude = append(exclude, e.Track.ID)
		}
	}
	skip := r.unplayable(ctx)
	draw := func(e *Entry, artist int64) (bool, error) {
		opts := DrawOpts{Eligible: r.cfg.Eligible, ExcludeTracks: exclude, SkipSources: skip, Season: r.season(), ExcludeArtist: artist}
		t, ok, err := r.cfg.Store.Draw(ctx, r.cfg.ID, opts, time.Now())
		if err != nil || !ok {
			return false, err
		}
		exclude = append(exclude, t.ID)
		n := &Entry{Track: t, Kind: Filler, CreatedAt: time.Now()}
		fresh[n] = true
		up[slices.Index(up, e)] = n
		removed = append(removed, e)
		return true, nil
	}
	var gaps []gap
	var reserved []*Entry
	for _, e := range replace {
		i := slices.Index(up, e)
		if len(gaps) > 0 && i >= rules.RequestIndex(itemsOf(up)) && !slices.Contains(expired, e) {
			reserved = append(reserved, e)
			continue
		}
		artist, separates := rules.Separates(after, itemsOf(up), i)
		if !separates || r.cfg.AllowConsecutiveArtists {
			artist = 0
		}
		ok, err := draw(e, artist)
		if err != nil {
			return nil, nil, nil, nil, err
		}
		if ok {
			continue
		}
		if artist != 0 {
			gaps = append(gaps, gap{before: e, artist: artist})
			continue
		}
		up = without(up, e)
		removed = append(removed, e)
	}
	up, removed, moved = respace(up, gaps, expired, removed, fresh)
	for _, e := range reserved {
		if slices.Contains(moved, e) {
			continue
		}
		ok, err := draw(e, 0)
		if err != nil {
			return nil, nil, nil, nil, err
		}
		if !ok {
			up = without(up, e)
			removed = append(removed, e)
		}
	}
	return up, removed, moved, fresh, nil
}

func respace(up []*Entry, gaps []gap, expired, removed []*Entry, fresh map[*Entry]bool) (_, _, moved []*Entry) {
	if len(gaps) == 0 {
		return up, removed, nil
	}
	tail := rules.RequestIndex(itemsOf(up))
	spares := slices.DeleteFunc(slices.Clone(up[tail:]), func(e *Entry) bool { return slices.Contains(expired, e) })
	for k, c := range rules.AssignSpares(gapArtists(gaps), artistsOf(spares)) {
		if c < 0 {
			continue
		}
		n, e := spares[c], gaps[k].before
		up = without(up, n)
		up[slices.Index(up, e)] = n
		removed = append(removed, e)
		if !fresh[n] {
			moved = append(moved, n)
			fresh[n] = true
		}
	}
	return up, removed, moved
}

func (r *Room) putEvent(ctx context.Context, m msgPutEvent) error {
	if m.ctx.Err() != nil {
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
		return nil
	}
	if e := r.still(m.by, rules.ManageRoom, eventsDenied); e != nil {
		m.reply <- e
		return nil
	}
	if m.create && slices.ContainsFunc(r.ov.stored, func(e StoredEvent) bool { return e.ID == m.event.ID }) {
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_CONFLICT, "another event already uses the id "+m.event.ID)
		return nil
	}
	if _, errs := r.theme.skin.Validate(m.event.Patch); len(errs) > 0 {
		m.reply <- invalidErr(theme.Errors(errs))
		return nil
	}
	for _, f := range m.event.Fx {
		if !r.theme.skin.Fx[f] {
			m.reply <- invalidErr("the " + r.theme.skin.ID + " skin has no " + f + " effect")
			return nil
		}
	}
	if m.local != nil {
		if e := r.localSpan(&m.event, *m.local); e != nil {
			m.reply <- e
			return nil
		}
	}
	stored := append(slices.DeleteFunc(slices.Clone(r.ov.stored), func(e StoredEvent) bool { return e.ID == m.event.ID }), m.event)
	if m.event.Enabled {
		if e := r.unreadable(r.theme.skin, r.theme.tokens, r.compile(r.theme.skin, stored, false)); e != nil {
			m.reply <- e
			return nil
		}
	}
	if err := r.cfg.Store.PutEvent(m.ctx, r.cfg.ID, m.event, m.by, time.Now()); err != nil {
		r.log.Error("saving an event", "err", err)
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
		return nil
	}
	r.ov.stored, r.ov.changed = stored, true
	r.compileEvents()
	m.reply <- nil
	return r.applyEvents(ctx, resyncChanged)
}

func (r *Room) deleteEvent(ctx context.Context, m msgDeleteEvent) error {
	if m.ctx.Err() != nil {
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
		return nil
	}
	if e := r.still(m.by, rules.ManageRoom, eventsDenied); e != nil {
		m.reply <- e
		return nil
	}
	found, err := r.cfg.Store.DeleteEvent(m.ctx, r.cfg.ID, m.id)
	switch {
	case err != nil:
		r.log.Error("deleting an event", "err", err)
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
		return nil
	case !found:
		m.reply <- invalidErr("unknown event")
		return nil
	}
	r.ov.stored, r.ov.changed = slices.DeleteFunc(r.ov.stored, func(e StoredEvent) bool { return e.ID == m.id }), true
	r.compileEvents()
	m.reply <- nil
	return r.applyEvents(ctx, resyncChanged)
}

func (r *Room) listEvents(m msgListEvents) {
	if e := r.still(m.by, rules.ManageRoom, eventsDenied); e != nil {
		m.reply <- e
		return
	}
	for _, e := range r.ov.stored {
		m.out.Events = append(m.out.Events, protoEvent(e, r.q.loc))
	}
	now := time.Now()
	m.out.TimeZone, m.out.NowLocal = r.zoneName(now), now.In(r.q.loc).Format(localLayout)
	for _, e := range r.theme.events {
		m.out.ActiveIds = append(m.out.ActiveIds, e.ID)
	}
	m.reply <- nil
}

func (r *Room) setSeasons(ctx context.Context, m msgSetSeasons) error {
	if m.ctx.Err() != nil {
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
		return nil
	}
	if e := r.still(m.by, rules.ManageRoom, seasonsDenied); e != nil {
		m.reply <- e
		return nil
	}
	if err := r.cfg.Store.SetTrackSeasons(m.ctx, r.cfg.ID, m.trackID, m.seasons); err != nil {
		r.log.Error("saving track seasons", "err", err)
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
		return nil
	}
	m.reply <- nil
	windows, err := r.cfg.Store.HasSeasonWindows(ctx, r.cfg.ID)
	if err != nil {
		return err
	}
	r.ov.windows = windows
	return r.applyEvents(ctx, resyncAlways)
}

func (r *Room) zoneName(now time.Time) string {
	if r.q.set.TimeZone != "" && r.q.loc.String() == r.q.set.TimeZone {
		return r.q.set.TimeZone
	}
	name, off := now.In(r.q.loc).Zone()
	sign := '+'
	if off < 0 {
		sign, off = '-', -off
	}
	return fmt.Sprintf("server time (%s, UTC%c%02d:%02d)", name, sign, off/3600, off%3600/60)
}

func (r *Room) broadcastEventsChanged() {
	r.broadcastUnsequenced(func(ev *kookboxv1.Event) {
		ev.Body = &kookboxv1.Event_RoomEventsChanged{RoomEventsChanged: &kookboxv1.RoomEventsChanged{}}
	}, gateway.Subscription.RoomEvents)
}
