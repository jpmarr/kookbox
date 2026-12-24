package room

import (
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/rules"
)

func (r *Room) publish(body func(*kookboxv1.Event)) {
	r.seq++
	ev := &kookboxv1.Event{RoomId: r.cfg.Slug, Seq: r.seq, AtUnixMs: time.Now().UnixMilli()}
	body(ev)
	if len(r.ring) == r.cfg.ReplayRing {
		copy(r.ring, r.ring[1:])
		r.ring = r.ring[:len(r.ring)-1]
	}
	r.ring = append(r.ring, ev)
	for sub := range r.subs {
		if !sub.Deliver(ev) {
			r.dropSub(sub)
		}
	}
}

// broadcastUnsequenced sends a zero-seq event, kept out of the replay ring, to the subscriptions wants accepts (all when nil).
func (r *Room) broadcastUnsequenced(body func(*kookboxv1.Event), wants func(gateway.Subscription) bool) {
	ev := &kookboxv1.Event{RoomId: r.cfg.Slug, AtUnixMs: time.Now().UnixMilli()}
	body(ev)
	for sub := range r.subs {
		if (wants == nil || wants(sub)) && !sub.Deliver(ev) {
			r.dropSub(sub)
		}
	}
}

func (r *Room) publishQueue(reason kookboxv1.QueueChangeReason, by string, ops []*kookboxv1.QueueOp) {
	if len(ops) == 0 {
		return
	}
	r.publish(func(ev *kookboxv1.Event) {
		ev.Body = &kookboxv1.Event_QueueChanged{QueueChanged: &kookboxv1.QueueChanged{Reason: reason, ByUserId: by, ByName: r.nameOf(by), Ops: ops}}
	})
}

func (r *Room) publishTrack() { r.publishTrackEnding(r.ending()) }

// ending describes how the announced entry is leaving; call it before clearSkip.
func (r *Room) ending() *kookboxv1.TrackEnding {
	prev := r.announced
	if prev == "" || (r.head != nil && r.head.key() == prev) {
		return nil
	}
	end := &kookboxv1.TrackEnding{EntryId: prev, Reason: kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_PLAYING_CHANGED}
	if r.endedEntry == prev {
		end.ElapsedMs = r.endedElapsed
		if r.endedErr {
			end.Reason = kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_ERRORED
		}
	}
	if r.skipping && r.skipEntry == prev {
		end.Reason, end.ByUserId, end.ByName = headReason(r.skipReason), r.skipBy, r.cfg.Names(r.skipBy)
	}
	return end
}

// A restored head is removed with UPCOMING_* reasons until the player starts it.
func headReason(reason kookboxv1.QueueChangeReason) kookboxv1.QueueChangeReason {
	switch reason {
	case kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UPCOMING_TRACK_SKIPPED:
		return kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_SKIPPED
	case kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UPCOMING_TRACK_VOTED:
		return kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_VOTED
	}
	return reason
}

func (r *Room) publishTrackRemoved(reason kookboxv1.QueueChangeReason, by string) {
	end := r.ending()
	if end != nil {
		end.Reason, end.ByUserId, end.ByName = headReason(reason), by, r.cfg.Names(by)
	}
	r.publishTrackEnding(end)
}

func (r *Room) publishTrackEnding(ending *kookboxv1.TrackEnding) {
	gone := r.lastHead
	r.lastHead, r.lastPos = nil, nil
	r.announced = ""
	tc := &kookboxv1.TrackChanged{Previous: ending}
	if r.head != nil {
		r.announced = r.head.key()
		tc.Entry = r.render(r.head)
		tc.StartsAtStreamPosMs = r.headPos
		r.idle = nil
	} else {
		tc.StartsAtStreamPosMs, r.endedPos = r.endedPos, nil
		r.idle = r.idleBoundary(tc.StartsAtStreamPosMs, ending, gone)
		r.progress, r.progressOf = nil, ""
	}
	r.publish(func(ev *kookboxv1.Event) { ev.Body = &kookboxv1.Event_TrackChanged{TrackChanged: tc} })
}

func (r *Room) idleBoundary(pos *uint64, ending *kookboxv1.TrackEnding, gone *Entry) *kookboxv1.IdleBoundary {
	if pos == nil {
		return nil
	}
	b := &kookboxv1.IdleBoundary{AtStreamPosMs: *pos, Ending: ending}
	if gone != nil && gone.key() == ending.GetEntryId() {
		b.Entry = r.render(gone)
	}
	if r.progressOf != "" && r.progressOf == ending.GetEntryId() {
		b.Progress = r.progress
	}
	return b
}

func (r *Room) snapshot() *kookboxv1.Event {
	now, pos := r.head, r.headPos
	if now == nil && r.lastHead != nil {
		now, pos = r.lastHead, r.lastPos
	}
	vol := uint32(r.volume)
	s := &kookboxv1.Snapshot{Epoch: r.epoch, NowPlaying: r.render(now), Queue: make([]*kookboxv1.QueueEntry, 0, len(r.upcoming)),
		Paused: r.paused, Volume: &vol, Stalled: r.stalled, Held: r.held, Bans: r.activeBans(), Theme: r.theme.out, Present: r.presentUsers(), NoAudioStream: r.cfg.NoAudioStream,
		OutputLatencyMs: uint32(r.cfg.OutputLatency.Milliseconds())}
	if now != nil {
		s.NowPlayingStartsAtStreamPosMs = pos
		if r.progress != nil && now.key() == r.progressOf {
			s.NowPlayingProgress = r.progress
		}
	} else {
		s.Idle = r.idle
	}
	for _, e := range r.upcoming {
		s.Queue = append(s.Queue, r.render(e))
	}
	return &kookboxv1.Event{RoomId: r.cfg.Slug, Seq: r.seq, AtUnixMs: time.Now().UnixMilli(),
		Body: &kookboxv1.Event_Snapshot{Snapshot: s}}
}

func (r *Room) replayFrom(lastSeq uint64) (evs []*kookboxv1.Event, ok bool) {
	if lastSeq == r.seq {
		return nil, true
	}
	if len(r.ring) == 0 || r.ring[0].Seq > lastSeq+1 {
		return nil, false
	}
	return r.ring[lastSeq+1-r.ring[0].Seq:], true
}

func (r *Room) join(sub gateway.Subscription, epoch string, lastSeq uint64) {
	r.dropSub(sub)
	if !r.cfg.Permissions.Allows(sub.Principal().UserID, rules.Join) {
		sub.Joined(nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "you aren't a member of this room"))
		return
	}
	var replay []*kookboxv1.Event
	var cps []checkpoint
	resumed := epoch == r.epoch && lastSeq > 0 && lastSeq <= r.seq
	if resumed {
		replay, resumed = r.replayFrom(lastSeq)
		if sub.Progress() {
			cps = r.checkpointsFrom(lastSeq)
			resumed = resumed && lastSeq >= r.checkpointsLost
		}
		resumed = resumed && len(replay)+len(cps) <= max(sub.ReplayBudget(), 0)
	}
	if !sub.Joined(&kookboxv1.JoinRoomResult{Epoch: r.epoch, Seq: r.seq, Resumed: resumed}, nil) {
		return
	}
	if !resumed {
		replay, cps = []*kookboxv1.Event{r.snapshot()}, nil
	}
	if !r.deliverReplay(sub, replay, cps) {
		return
	}
	r.subs[sub] = struct{}{}
	r.connected(sub)
	if resumed {
		if len(cps) == 0 || cps[len(cps)-1].progress != r.progress {
			r.sendProgress(sub, r.progressEvent())
		}
		r.sendMyRating(sub)
	}
	r.sendWindow(sub, true, time.Now())
	r.armPolicyTimer()
}

func (r *Room) resync() {
	r.epoch = newEpoch()
	r.ring = r.ring[:0]
	r.checkpoints, r.checkpointsLost = r.checkpoints[:0], 0
	ev := r.snapshot()
	for sub := range r.subs {
		if !sub.Deliver(ev) {
			r.dropSub(sub)
		}
	}
	r.refreshWindows()
}

func (r *Room) deliverReplay(sub gateway.Subscription, replay []*kookboxv1.Event, cps []checkpoint) bool {
	for _, ev := range replay {
		for len(cps) > 0 && cps[0].seq < ev.Seq {
			if !sub.Deliver(r.progressChanged(cps[0].entryID, cps[0].progress)) {
				return false
			}
			cps = cps[1:]
		}
		if !sub.Deliver(ev) {
			return false
		}
	}
	for _, c := range cps {
		if !sub.Deliver(r.progressChanged(c.entryID, c.progress)) {
			return false
		}
	}
	return true
}

func (r *Room) progressEvent() *kookboxv1.Event {
	if r.progress == nil {
		return nil
	}
	return r.progressChanged(r.progressOf, r.progress)
}

func (r *Room) progressChanged(entryID string, p *kookboxv1.Progress) *kookboxv1.Event {
	return &kookboxv1.Event{RoomId: r.cfg.Slug, AtUnixMs: time.Now().UnixMilli(), Body: &kookboxv1.Event_ProgressChanged{
		ProgressChanged: &kookboxv1.ProgressChanged{EntryId: entryID, Progress: p}}}
}

func (r *Room) broadcastProgress() {
	r.recordCheckpoint()
	pe := r.progressEvent()
	for sub := range r.subs {
		r.sendProgress(sub, pe)
	}
}

func (r *Room) sendMyRating(sub gateway.Subscription) {
	now := r.head
	if now == nil {
		now = r.lastHead
	}
	if p := sub.Principal(); now == nil || p.Display != 0 || p.UserID == "" {
		return
	}
	e := r.render(now)
	ev := &kookboxv1.Event{RoomId: r.cfg.Slug, AtUnixMs: time.Now().UnixMilli(), Body: &kookboxv1.Event_MyRating{
		MyRating: &kookboxv1.MyRating{EntryId: e.GetId(), Track: e.GetTrack().GetRef()}}}
	if !sub.Deliver(ev) {
		r.dropSub(sub)
	}
}

func (r *Room) sendProgress(sub gateway.Subscription, ev *kookboxv1.Event) {
	if ev != nil && sub.Progress() && !sub.Deliver(ev) {
		r.dropSub(sub)
	}
}
