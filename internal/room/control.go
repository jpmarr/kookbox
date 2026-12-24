package room

import (
	"cmp"
	"context"
	"errors"
	"slices"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/rules"
)

type (
	msgTransport struct {
		ctx    context.Context
		by     string
		paused bool
		reply  chan *kookboxv1.Error
	}
	msgVolume struct {
		ctx    context.Context
		by     string
		volume int
		reply  chan *kookboxv1.Error
	}
	msgBan struct {
		ctx      context.Context
		ban      Ban
		midnight bool
		reply    chan *kookboxv1.Error
	}
	msgUnban struct {
		ctx    context.Context
		by     string
		target BanTarget
		source string
		reply  chan *kookboxv1.Error
	}
	msgBanExpiry struct{ gen int }
)

func (m msgTransport) errReply() chan *kookboxv1.Error { return m.reply }
func (m msgVolume) errReply() chan *kookboxv1.Error    { return m.reply }
func (m msgBan) errReply() chan *kookboxv1.Error       { return m.reply }
func (m msgUnban) errReply() chan *kookboxv1.Error     { return m.reply }

type errReplier interface{ errReply() chan *kookboxv1.Error }

// SetTransport pauses or resumes the room.
func (r *Room) SetTransport(ctx context.Context, p auth.Principal, req *kookboxv1.SetTransport) (*kookboxv1.SetTransportResult, *kookboxv1.Error) {
	if e := r.allowed(p, rules.Transport, "you can't pause or play"); e != nil {
		return nil, e
	}
	if e := r.ask(ctx, msgTransport{ctx: ctx, by: p.UserID, paused: req.GetPaused(), reply: make(chan *kookboxv1.Error, 1)}); e != nil {
		return nil, e
	}
	return &kookboxv1.SetTransportResult{}, nil
}

// SetVolume sets the room's volume.
func (r *Room) SetVolume(ctx context.Context, p auth.Principal, req *kookboxv1.SetVolume) (*kookboxv1.SetVolumeResult, *kookboxv1.Error) {
	if e := r.allowed(p, rules.Volume, "you can't change the volume"); e != nil {
		return nil, e
	}
	if req.GetVolume() > 100 {
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "volume runs from 0 to 100")
	}
	if e := r.ask(ctx, msgVolume{ctx: ctx, by: p.UserID, volume: int(req.GetVolume()), reply: make(chan *kookboxv1.Error, 1)}); e != nil {
		return nil, e
	}
	return &kookboxv1.SetVolumeResult{}, nil
}

// Ban bans a user or track, permanently or until a time.
func (r *Room) Ban(ctx context.Context, p auth.Principal, req *kookboxv1.Ban) (*kookboxv1.BanResult, *kookboxv1.Error) {
	b, e := r.banTarget(ctx, p, req.GetTarget(), true)
	if e != nil {
		return nil, e
	}
	b.By = p.UserID
	if req.UntilUnixMs != nil && !req.GetUntilRoomMidnight() {
		b.Until = time.UnixMilli(req.GetUntilUnixMs())
		if !b.Until.After(time.Now()) {
			return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "that time has passed")
		}
	}
	if e := r.ask(ctx, msgBan{ctx: ctx, ban: b, midnight: req.GetUntilRoomMidnight(), reply: make(chan *kookboxv1.Error, 1)}); e != nil {
		return nil, e
	}
	return &kookboxv1.BanResult{}, nil
}

// Unban lifts a ban.
func (r *Room) Unban(ctx context.Context, p auth.Principal, req *kookboxv1.Unban) (*kookboxv1.UnbanResult, *kookboxv1.Error) {
	b, e := r.banTarget(ctx, p, req.GetTarget(), false)
	if e != nil {
		return nil, e
	}
	if e := r.ask(ctx, msgUnban{ctx: ctx, by: p.UserID, target: b.Target, source: b.TrackSource, reply: make(chan *kookboxv1.Error, 1)}); e != nil {
		return nil, e
	}
	return &kookboxv1.UnbanResult{}, nil
}

func (r *Room) allowed(p auth.Principal, perm rules.Permission, denied string) *kookboxv1.Error {
	switch {
	case p.UserID == "":
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "sign in first")
	case !r.cfg.Permissions.Allows(p.UserID, perm):
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, denied)
	}
	return nil
}

// still rechecks a permission inside the actor, where it can't change before the command applies.
func (r *Room) still(by string, perm rules.Permission, denied string) *kookboxv1.Error {
	if !r.cfg.Permissions.Allows(by, perm) {
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, denied)
	}
	return r.userBanned(by)
}

func (r *Room) mayBan(by string, t BanTarget) *kookboxv1.Error {
	if t.UserID == "" {
		return r.still(by, rules.BanTrack, "you can't ban tracks")
	}
	if e := r.still(by, rules.BanUser, "you can't ban users"); e != nil {
		return e
	}
	if !r.cfg.Permissions.Outranks(by, t.UserID) {
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "you can't ban someone of your rank or above")
	}
	return nil
}

func (r *Room) banTarget(ctx context.Context, p auth.Principal, t *kookboxv1.BanTarget, resolve bool) (Ban, *kookboxv1.Error) {
	switch {
	case t.GetUserId() != "":
		if e := r.allowed(p, rules.BanUser, "you can't ban users"); e != nil {
			return Ban{}, e
		}
		if t.GetUserId() == p.UserID {
			return Ban{}, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "you can't ban yourself")
		}
		if !r.cfg.Permissions.Outranks(p.UserID, t.GetUserId()) {
			return Ban{}, rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "you can't ban someone of your rank or above")
		}
		return Ban{Target: BanTarget{UserID: t.GetUserId()}}, nil
	case t.GetTrack() != nil:
		if e := r.allowed(p, rules.BanTrack, "you can't ban tracks"); e != nil {
			return Ban{}, e
		}
		if resolve {
			tr, e := r.resolve(ctx, t.GetTrack(), false)
			if e != nil {
				return Ban{}, e
			}
			return Ban{Target: BanTarget{TrackID: tr.ID}, TrackSource: tr.Source, TrackRef: tr.SourceRef}, nil
		}
		id, err := r.trackID(ctx, t.GetTrack())
		switch {
		case errors.Is(err, ErrGone):
			return Ban{}, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown track")
		case err != nil:
			r.log.Error("unban track", "ref", t.GetTrack().GetId(), "err", err)
			return Ban{}, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "")
		}
		return Ban{Target: BanTarget{TrackID: id}, TrackSource: t.GetTrack().GetSource()}, nil
	}
	return Ban{}, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "nothing to ban")
}

func (r *Room) ask(ctx context.Context, m errReplier) *kookboxv1.Error {
	if !r.mb.post(m) {
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room closed")
	}
	select {
	case e := <-m.errReply():
		return e
	case <-ctx.Done():
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
	}
}

func (r *Room) activeBan(t BanTarget) (Ban, bool) {
	b, ok := r.bans[t]
	return b, ok && b.Active(time.Now())
}

func bannedErr(b Ban, detail string) *kookboxv1.Error {
	e := rpcError(kookboxv1.ErrorCode_ERROR_CODE_BANNED, detail)
	if !b.Until.IsZero() {
		ms := b.Until.UnixMilli()
		e.RetryAtUnixMs = &ms
	}
	return e
}

func (r *Room) userBanned(userID string) *kookboxv1.Error {
	if b, ok := r.activeBan(BanTarget{UserID: userID}); ok {
		return bannedErr(b, "you are banned")
	}
	return nil
}

func (r *Room) unbannedTracks(entries []*Entry) ([]*Entry, *kookboxv1.Error) {
	var (
		kept    []*Entry
		soonest Ban
	)
	for _, e := range entries {
		b, ok := r.activeBan(BanTarget{TrackID: e.Track.ID})
		switch {
		case !ok:
			kept = append(kept, e)
		case !b.Until.IsZero() && (soonest.Until.IsZero() || b.Until.Before(soonest.Until)):
			soonest = b
		}
	}
	if len(kept) > 0 {
		return kept, nil
	}
	detail := "that track is banned"
	if len(entries) > 1 {
		detail = "every track on that album is banned"
	}
	return nil, bannedErr(soonest, detail)
}

func (r *Room) transport(m msgTransport) *kookboxv1.Error {
	if m.ctx.Err() != nil {
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
	}
	if e := r.still(m.by, rules.Transport, "you can't pause or play"); e != nil {
		return e
	}
	if m.paused == r.paused {
		return nil
	}
	r.paused, r.transportAt = m.paused, time.Now()
	r.assertTransport()
	r.publishTransport(m.by, "")
	r.progressed(PlayerEvent{})
	r.releasePlaying()
	return nil
}

func (r *Room) assertTransport() {
	if r.paused {
		r.player.Pause()
	} else {
		r.player.Resume()
	}
}

func (r *Room) publishTransport(by, via string) {
	r.publish(func(ev *kookboxv1.Event) {
		ev.Body = &kookboxv1.Event_TransportChanged{TransportChanged: &kookboxv1.TransportChanged{Paused: r.paused, ByUserId: by, Via: via, ByName: r.nameOf(by)}}
	})
}

// followTransport takes on a pause or play made on the device. Just after a command of the room's own, the report
// may predate it, so the room's state is sent again instead.
func (r *Room) followTransport(ev PlayerEvent) {
	if ev.EntryID != r.playing {
		return
	}
	if ue := offline(ev.Err); ue != nil {
		r.clearStall(ev.EntryID)
		r.yieldTransport(ev.Via)
		r.heldEntry = ev.EntryID
		r.setHeld(ue.Reason)
		r.progressed(ev)
		return
	}
	if time.Since(r.transportAt) < r.cfg.ExternalSettle {
		r.assertTransport()
		return
	}
	r.clearStall(ev.EntryID)
	if paused := ev.Kind == HeldExternally; paused != r.paused {
		r.paused = paused
		if f, ok := r.player.(Follower); ok {
			f.Follow(paused)
		}
		r.publishTransport("", ev.Via)
	}
	r.progressed(ev)
	r.releasePlaying()
}

func (r *Room) releasePlaying() {
	if r.paused || r.held == "" || r.heldEntry != r.playing {
		return
	}
	r.release()
	r.recue()
}

// yieldTransport pauses the room for a device that has been given something else to play and is already holding.
func (r *Room) yieldTransport(via string) {
	if r.paused {
		return
	}
	r.paused = true
	if f, ok := r.player.(Follower); ok {
		f.Follow(true)
	} else {
		r.player.Pause()
	}
	r.publishTransport("", via)
}

func (r *Room) followVolume(ctx context.Context, ev PlayerEvent) error {
	output := ev.EntryID == ""
	if !output && ev.EntryID != r.playing {
		return nil
	}
	if !output && time.Since(r.volumeAt) < r.cfg.ExternalSettle {
		r.player.SetVolume(r.volume)
		return nil
	}
	v := min(max(ev.Volume, 0), 100)
	if v == r.volume {
		return nil
	}
	if err := r.cfg.Store.SetVolume(ctx, r.cfg.ID, v); err != nil {
		return err
	}
	r.volume = v
	if f, ok := r.player.(Follower); ok && !output {
		f.FollowVolume(v)
	} else {
		r.player.SetVolume(v)
	}
	r.publish(func(e *kookboxv1.Event) {
		e.Body = &kookboxv1.Event_VolumeChanged{VolumeChanged: &kookboxv1.VolumeChanged{Volume: uint32(v), Via: ev.Via}}
	})
	return nil
}

func (r *Room) setVolume(m msgVolume) error {
	if m.ctx.Err() != nil {
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
		return nil
	}
	if e := r.still(m.by, rules.Volume, "you can't change the volume"); e != nil {
		m.reply <- e
		return nil
	}
	if m.volume == r.volume {
		m.reply <- nil
		return nil
	}
	if err := r.cfg.Store.SetVolume(m.ctx, r.cfg.ID, m.volume); err != nil {
		if m.ctx.Err() != nil {
			m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
			return nil
		}
		return err
	}
	r.volume, r.volumeAt = m.volume, time.Now()
	r.player.SetVolume(r.volume)
	m.reply <- nil
	r.publish(func(ev *kookboxv1.Event) {
		ev.Body = &kookboxv1.Event_VolumeChanged{VolumeChanged: &kookboxv1.VolumeChanged{Volume: uint32(r.volume), ByUserId: m.by, ByName: r.nameOf(m.by)}}
	})
	return nil
}

func (r *Room) ban(ctx context.Context, m msgBan) error {
	if m.ctx.Err() != nil {
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
		return nil
	}
	if e := r.mayBan(m.ban.By, m.ban.Target); e != nil {
		m.reply <- e
		return nil
	}
	b := m.ban
	if m.midnight {
		b.Until = nextMidnight(time.Now(), r.q.loc)
	}
	if !b.Active(time.Now()) {
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "that time has passed")
		return nil
	}
	var head *Entry
	var queued []*Entry
	if b.Target.TrackID != 0 {
		head, queued = r.entriesOf(func(t int64) bool { return t == b.Target.TrackID })
	}
	keep := r.head
	if head != nil {
		keep = nil
	}
	up, ops, err := r.commitDrop(m.ctx, dropSpec{after: r.boundary(keep), lead: head, drop: queued}, func(up []*Entry) Change {
		c := r.dropChange(head, queued, up)
		c.Bans = []Ban{b}
		c.Events = append(c.Events, banEvent(b))
		return c
	})
	if err != nil {
		if m.ctx.Err() != nil {
			m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
			return nil
		}
		return err
	}
	r.bans[b.Target] = b
	r.armBanTimer()
	if fn := r.cfg.UserBanned; fn != nil && b.Target.UserID != "" {
		go fn(r.cfg.ID, b.Target.UserID)
	}
	m.reply <- nil
	r.publish(func(ev *kookboxv1.Event) {
		ev.Body = &kookboxv1.Event_Banned{Banned: &kookboxv1.Banned{Ban: r.banInfo(b)}}
	})
	if head == nil && len(queued) == 0 {
		return nil
	}
	r.dropped(head, queued)
	r.upcoming = up
	r.publishQueue(kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_BANNED, b.By, ops.render(r.render))
	if head != nil {
		r.publishTrackRemoved(kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_BANNED, b.By)
	}
	if err := r.refill(ctx); err != nil {
		return err
	}
	r.recue()
	return nil
}

func (r *Room) unban(ctx context.Context, m msgUnban) error {
	if m.ctx.Err() != nil {
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
		return nil
	}
	if e := r.mayBan(m.by, m.target); e != nil {
		m.reply <- e
		return nil
	}
	if b, ok := r.activeBan(m.target); !ok || m.target.TrackID != 0 && b.TrackSource != m.source {
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_CONFLICT, "that isn't banned")
		return nil
	}
	if err := r.commit(m.ctx, Change{Order: withHead(r.head, r.upcoming), Unbans: []BanTarget{m.target}}); err != nil {
		if m.ctx.Err() != nil {
			m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
			return nil
		}
		return err
	}
	m.reply <- nil
	r.lifted([]BanTarget{m.target}, m.by)
	return r.afterLift(ctx)
}

func (r *Room) banExpired(ctx context.Context, m msgBanExpiry) error {
	if m.gen != r.banGen {
		return nil
	}
	expired := r.expiredBans()
	if len(expired) == 0 {
		r.armBanTimer()
		return nil
	}
	if err := r.commit(ctx, Change{Order: withHead(r.head, r.upcoming), Unbans: expired}); err != nil {
		return err
	}
	r.lifted(expired, "")
	return r.afterLift(ctx)
}

func (r *Room) expiredBans() []BanTarget {
	now := time.Now()
	var out []BanTarget
	for t, b := range r.bans {
		if !b.Active(now) {
			out = append(out, t)
		}
	}
	slices.SortFunc(out, compareTargets)
	return out
}

func (r *Room) lifted(targets []BanTarget, by string) {
	for _, t := range targets {
		info := r.banInfo(r.bans[t])
		delete(r.bans, t)
		r.publish(func(ev *kookboxv1.Event) {
			ev.Body = &kookboxv1.Event_Unbanned{Unbanned: &kookboxv1.Unbanned{Target: info.GetTarget(), ByUserId: by, ByName: r.nameOf(by), TargetName: info.GetTargetName()}}
		})
	}
	r.armBanTimer()
}

func (r *Room) afterLift(ctx context.Context) error {
	if err := r.refill(ctx); err != nil {
		return err
	}
	r.recue()
	return nil
}

// entriesOf returns the unstarted head and the upcoming entries whose tracks match.
func (r *Room) entriesOf(match func(trackID int64) bool) (head *Entry, queued []*Entry) {
	if r.head != nil && !r.headStarted && match(r.head.Track.ID) {
		head = r.head
	}
	for _, e := range r.upcoming {
		if match(e.Track.ID) {
			queued = append(queued, e)
		}
	}
	return head, queued
}

func (r *Room) dropChange(head *Entry, queued, up []*Entry) Change {
	keep := r.head
	removed := queued
	if head != nil {
		keep = nil
		removed = append(slices.Clone(queued), head)
	}
	return Change{Removed: removed, Order: withHead(keep, up)}
}

func (r *Room) dropped(head *Entry, queued []*Entry) {
	for _, e := range queued {
		r.cancelPoll(e.key())
	}
	r.upcoming = without(r.upcoming, queued...)
	if head != nil {
		r.cancelPoll(head.key())
		r.head, r.headStarted, r.headPos = nil, false, nil
	}
}

func (r *Room) loadControls(ctx context.Context) error {
	bans, err := r.cfg.Store.Bans(ctx, r.cfg.ID)
	if err != nil {
		return err
	}
	clear(r.bans)
	for _, b := range bans {
		r.bans[b.Target] = b
	}
	if r.volume, err = r.cfg.Store.Volume(ctx, r.cfg.ID); err != nil {
		return err
	}
	if err := r.loadTheme(ctx); err != nil {
		return err
	}
	r.player.SetVolume(r.volume)
	if r.paused {
		r.player.Pause()
	}
	unbans := r.expiredBans()
	if len(unbans) > 0 {
		if err := r.commit(ctx, Change{Order: withHead(r.head, r.upcoming), Unbans: unbans}); err != nil {
			return err
		}
	}
	for _, t := range unbans {
		delete(r.bans, t)
	}
	r.armBanTimer()
	return nil
}

func (r *Room) armBanTimer() {
	r.stopBanTimer()
	var next time.Time
	for _, b := range r.bans {
		if !b.Until.IsZero() && (next.IsZero() || b.Until.Before(next)) {
			next = b.Until
		}
	}
	if next.IsZero() {
		return
	}
	gen := r.banGen
	r.banTimer = time.AfterFunc(max(time.Until(next), 0), func() { r.mb.post(msgBanExpiry{gen}) })
}

func (r *Room) stopBanTimer() {
	r.banGen++
	if r.banTimer != nil {
		r.banTimer.Stop()
		r.banTimer = nil
	}
}

func (r *Room) stall(ev PlayerEvent) bool {
	stalled := ev.Kind == Stalled
	if ev.EntryID != r.playing || stalled == r.stalled {
		return false
	}
	r.stalled = stalled
	r.publishStall(ev.EntryID, position(ev))
	return true
}

func (r *Room) beginProgress(ev PlayerEvent) {
	r.endedPos = nil
	p := &kookboxv1.Progress{ElapsedMs: millis(ev.Elapsed), Running: !r.transportPaused(), AtUnixMs: eventTime(ev).UnixMilli()}
	if r.playingPos != nil {
		p.AtStreamPosMs = *r.playingPos
	}
	r.progress, r.progressOf = p, ev.EntryID
}

// transportPaused is the stream's confirmed transport for an entry on the stream, and the room's for one off it.
func (r *Room) transportPaused() bool {
	if r.playingPos == nil {
		return r.paused
	}
	return r.streamPaused
}

func measured(k PlayerEventKind) bool {
	return k == Seeked || k == HeldExternally || k == ReleasedExternally
}

func millis(d time.Duration) uint32 { return uint32(max(d.Milliseconds(), 0)) }

func eventTime(ev PlayerEvent) time.Time {
	if ev.At.IsZero() {
		return time.Now()
	}
	return ev.At
}

func (r *Room) progressed(ev PlayerEvent) {
	prev := r.progress
	if prev == nil || r.playing == "" || r.progressOf != r.playing {
		return
	}
	at := eventTime(ev)
	p := &kookboxv1.Progress{Running: ev.Kind != Ended && !r.transportPaused() && !r.stalled, AtUnixMs: at.UnixMilli()}
	if r.playingPos == nil {
		if ev.EntryID != "" && ev.EntryID != r.playing {
			return
		}
		p.ElapsedMs = prev.ElapsedMs
		if ev.EntryID == r.playing && (ev.Elapsed > 0 || measured(ev.Kind)) {
			p.ElapsedMs = millis(ev.Elapsed)
		} else if prev.Running {
			p.ElapsedMs += millis(at.Sub(time.UnixMilli(prev.AtUnixMs)))
		}
	} else {
		pos := position(ev)
		if pos == nil || ev.EntryID != r.playing {
			return
		}
		p.AtStreamPosMs, p.ElapsedMs = *pos, millis(ev.Elapsed)
	}
	if !p.Running && !prev.Running && p.ElapsedMs == prev.ElapsedMs && p.AtStreamPosMs == prev.AtStreamPosMs {
		return
	}
	r.progress = p
	r.broadcastProgress()
}

func (r *Room) clearStall(entryID string) {
	if !r.stalled {
		return
	}
	r.stalled = false
	r.publishStall(entryID, nil)
}

func (r *Room) publishStall(entryID string, pos *uint64) {
	r.publish(func(ev *kookboxv1.Event) {
		ev.Body = &kookboxv1.Event_StallChanged{StallChanged: &kookboxv1.StallChanged{EntryId: entryID, Stalled: r.stalled, AtStreamPosMs: pos}}
	})
}

func (r *Room) banInfo(b Ban) *kookboxv1.BanInfo {
	info := &kookboxv1.BanInfo{ByUserId: b.By, ByName: r.nameOf(b.By)}
	if b.Target.UserID != "" {
		info.Target = &kookboxv1.BanTarget{Target: &kookboxv1.BanTarget_UserId{UserId: b.Target.UserID}}
		info.TargetName = r.nameOf(b.Target.UserID)
	} else {
		info.Target = &kookboxv1.BanTarget{Target: &kookboxv1.BanTarget_Track{Track: &kookboxv1.TrackRef{
			Source: b.TrackSource, Id: Track{ID: b.Target.TrackID, SourceRef: b.TrackRef}.Ref(),
		}}}
	}
	if !b.Until.IsZero() {
		ms := b.Until.UnixMilli()
		info.UntilUnixMs = &ms
	}
	return info
}

func compareTargets(a, b BanTarget) int {
	return cmp.Or(cmp.Compare(a.UserID, b.UserID), cmp.Compare(a.TrackID, b.TrackID))
}

func (r *Room) activeBans() []*kookboxv1.BanInfo {
	now := time.Now()
	var targets []BanTarget
	for t, b := range r.bans {
		if b.Active(now) {
			targets = append(targets, t)
		}
	}
	slices.SortFunc(targets, compareTargets)
	out := make([]*kookboxv1.BanInfo, len(targets))
	for i, t := range targets {
		out[i] = r.banInfo(r.bans[t])
	}
	return out
}

func nextMidnight(now time.Time, loc *time.Location) time.Time {
	if loc == nil {
		loc = time.Local
	}
	return rules.NextMidnight(now, loc)
}
