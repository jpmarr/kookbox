package room

import (
	"context"
	"maps"
	"slices"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/rules"
)

type poll struct {
	id        uint64
	tally     rules.Tally
	startedBy string
	endsAt    time.Time
	duration  time.Duration
	outcome   rules.Outcome
	timer     *time.Timer
}

func (p *poll) proto() *kookboxv1.Poll {
	return &kookboxv1.Poll{
		StartedByUserId: p.startedBy,
		EndsAtUnixMs:    p.endsAt.UnixMilli(),
		DurationMs:      uint32(p.duration.Milliseconds()),
		KeepUserIds:     slices.Clone(p.tally.Keep),
		SkipUserIds:     slices.Clone(p.tally.Skip),
		Outcome:         outcomeProto(p.outcome),
	}
}

func outcomeProto(o rules.Outcome) kookboxv1.PollOutcome {
	switch o {
	case rules.Kept:
		return kookboxv1.PollOutcome_POLL_OUTCOME_KEPT
	case rules.Tied:
		return kookboxv1.PollOutcome_POLL_OUTCOME_TIED
	case rules.VotedOff:
		return kookboxv1.PollOutcome_POLL_OUTCOME_VOTED_OFF
	}
	return kookboxv1.PollOutcome_POLL_OUTCOME_UNSPECIFIED
}

func choiceProto(c rules.Choice) kookboxv1.VoteChoice {
	if c == rules.Keep {
		return kookboxv1.VoteChoice_VOTE_CHOICE_KEEP
	}
	return kookboxv1.VoteChoice_VOTE_CHOICE_SKIP
}

type (
	msgSkip struct {
		ctx   context.Context
		entry string
		by    string
		reply chan *kookboxv1.Error
	}
	msgVote struct {
		ctx    context.Context
		entry  string
		by     string
		choice rules.Choice
		reply  chan voteReply
	}
	msgPollEnd struct {
		entry string
		id    uint64
	}
)

type voteReply struct {
	started bool
	err     *kookboxv1.Error
}

// Skip skips the current or an upcoming entry.
func (r *Room) Skip(ctx context.Context, p auth.Principal, req *kookboxv1.Skip) (*kookboxv1.SkipResult, *kookboxv1.Error) {
	switch {
	case p.UserID == "":
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "sign in to skip")
	case !r.cfg.Permissions.Allows(p.UserID, rules.Skip):
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "you can't skip tracks")
	case req.GetEntryId() == "":
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "no entry to skip")
	}
	m := msgSkip{ctx: ctx, entry: req.GetEntryId(), by: p.UserID, reply: make(chan *kookboxv1.Error, 1)}
	if !r.mb.post(m) {
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room closed")
	}
	select {
	case e := <-m.reply:
		if e != nil {
			return nil, e
		}
		return &kookboxv1.SkipResult{}, nil
	case <-ctx.Done():
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
	}
}

// Vote votes on an entry, opening its poll if it has none.
func (r *Room) Vote(ctx context.Context, p auth.Principal, req *kookboxv1.Vote) (*kookboxv1.VoteResult, *kookboxv1.Error) {
	var choice rules.Choice
	switch req.GetChoice() {
	case kookboxv1.VoteChoice_VOTE_CHOICE_KEEP:
		choice = rules.Keep
	case kookboxv1.VoteChoice_VOTE_CHOICE_SKIP:
		choice = rules.SkipIt
	}
	switch {
	case p.UserID == "":
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "sign in to vote")
	case choice == 0:
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "vote keep or skip")
	case req.GetEntryId() == "":
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "no entry to vote on")
	}
	m := msgVote{ctx: ctx, entry: req.GetEntryId(), by: p.UserID, choice: choice, reply: make(chan voteReply, 1)}
	if !r.mb.post(m) {
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room closed")
	}
	select {
	case res := <-m.reply:
		if res.err != nil {
			return nil, res.err
		}
		return &kookboxv1.VoteResult{Started: res.started}, nil
	case <-ctx.Done():
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
	}
}

func (r *Room) pollProto(p *poll) *kookboxv1.Poll {
	pp := p.proto()
	pp.StartedByName = r.nameOf(p.startedBy)
	return pp
}

func (r *Room) nameOf(userID string) string {
	if userID == "" {
		return ""
	}
	return r.cfg.Names(userID)
}

func (r *Room) render(e *Entry) *kookboxv1.QueueEntry {
	if e == nil {
		return nil
	}
	qe := e.proto()
	if name := r.cfg.Names(e.RequestedBy); e.RequestedBy != "" && name != "" {
		qe.RequestedByName = &name
	}
	if name := r.cfg.Names(e.DedicatedTo); e.DedicatedTo != "" && name != "" {
		qe.DedicatedToName = &name
	}
	if a := r.cfg.Avatars(e.RequestedBy); e.RequestedBy != "" && a != "" {
		qe.RequestedByAvatar = &a
	}
	if a := r.cfg.Avatars(e.DedicatedTo); e.DedicatedTo != "" && a != "" {
		qe.DedicatedToAvatar = &a
	}
	if p := r.polls[e.key()]; p != nil {
		qe.Poll = r.pollProto(p)
	}
	return qe
}

func (r *Room) entry(key string) *Entry {
	if r.head != nil && r.head.key() == key {
		return r.head
	}
	if i := indexOf(r.upcoming, key); i >= 0 {
		return r.upcoming[i]
	}
	return nil
}

func (r *Room) isCurrent(e *Entry) bool {
	return e == r.head && r.headStarted && r.playing == e.key()
}

func (r *Room) skipCurrent(by string, reason kookboxv1.QueueChangeReason) {
	if r.skipping && r.skipEntry == r.playing {
		return
	}
	r.skipping, r.skipBy, r.skipReason, r.skipEntry = true, by, reason, r.playing
	r.player.Skip(r.playing)
}

func (r *Room) skip(ctx context.Context, m msgSkip) error {
	if m.ctx.Err() != nil {
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
		return nil
	}
	if e := r.still(m.by, rules.Skip, "you can't skip tracks"); e != nil {
		m.reply <- e
		return nil
	}
	e := r.entry(m.entry)
	if e == nil {
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_CONFLICT, "that track is no longer queued")
		return nil
	}
	if r.isCurrent(e) && r.skipping && r.skipEntry == r.playing {
		m.reply <- nil
		return nil
	}
	now := time.Now()
	w, qe := r.quota(m.by, rules.Skip, now)
	if qe != nil {
		m.reply <- qe
		return nil
	}
	if r.isCurrent(e) {
		if qe := r.chargeNow(m.ctx, m.by, rules.Skip, w, now); qe != nil {
			m.reply <- qe
			return nil
		}
		if p := r.polls[e.key()]; p != nil && p.outcome == 0 {
			r.cancelPoll(e.key())
		}
		r.skipCurrent(m.by, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_SKIPPED)
		m.reply <- nil
		return nil
	}
	charged := charges(m.by, rules.Skip, w, now)
	wasHead, ops, err := r.removeEntry(m.ctx, e, charged, skippedEvent(e, m.by, false))
	switch {
	case err != nil && m.ctx.Err() != nil:
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
		return nil
	case err != nil:
		return err
	}
	r.charged(charged)
	m.reply <- nil
	return r.entryRemoved(ctx, ops, wasHead, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UPCOMING_TRACK_SKIPPED, m.by)
}

// removeEntry drops an upcoming entry or the unstarted head, counting its track as played.
func (r *Room) removeEntry(ctx context.Context, e *Entry, charged []Charge, events ...PlayEvent) (wasHead bool, ops pendingOps, err error) {
	change := func(head *Entry, up []*Entry) Change {
		return Change{Removed: []*Entry{e}, Order: withHead(head, up), Drawn: []int64{e.Track.ID}, Charges: charged, Events: events}
	}
	r.avoid = append(r.avoid, e.Track.ID)
	if e == r.head {
		up, ops, err := r.commitDrop(ctx, dropSpec{after: r.boundary(nil), lead: e}, func(up []*Entry) Change { return change(nil, up) })
		if err != nil {
			return false, nil, err
		}
		r.head, r.headStarted, r.headPos, r.upcoming = nil, false, nil, up
		return true, ops, nil
	}
	up, ops, err := r.commitDrop(ctx, dropSpec{after: r.boundary(r.head), drop: []*Entry{e}}, func(up []*Entry) Change { return change(r.head, up) })
	if err != nil {
		return false, nil, err
	}
	r.upcoming = up
	return false, ops, nil
}

func (r *Room) entryRemoved(ctx context.Context, ops pendingOps, wasHead bool, reason kookboxv1.QueueChangeReason, by string) error {
	r.sweepPolls()
	if !wasHead || len(ops) > 0 {
		r.publishQueue(reason, by, ops.render(r.render))
	}
	if wasHead {
		r.publishTrackRemoved(reason, by)
	}
	if err := r.refill(ctx); err != nil {
		return err
	}
	r.recue()
	return nil
}

func voteErr(code kookboxv1.ErrorCode, detail string) voteReply {
	return voteReply{err: rpcError(code, detail)}
}

func (r *Room) vote(m msgVote) voteReply {
	if m.ctx.Err() != nil {
		return voteErr(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
	}
	if e := r.still(m.by, rules.Join, "you aren't a member of this room"); e != nil {
		return voteReply{err: e}
	}
	if r.cfg.Permissions.Spectator(m.by) {
		return voteErr(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "displays can't vote")
	}
	canStart := r.cfg.Permissions.Allows(m.by, rules.Vote)
	e := r.entry(m.entry)
	switch {
	case e == nil:
		return voteErr(kookboxv1.ErrorCode_ERROR_CODE_CONFLICT, "that track is no longer queued")
	case e.Locked:
		return voteErr(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "locked tracks can't be voted on")
	case r.skipping && r.skipEntry == e.key():
		return voteErr(kookboxv1.ErrorCode_ERROR_CODE_CONFLICT, "that track is being skipped")
	}
	key := e.key()
	p := r.polls[key]
	switch {
	case p == nil && m.choice != rules.SkipIt:
		return voteErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "start a vote with skip")
	case p == nil && !canStart:
		return voteErr(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "you can't start a vote")
	case p == nil:
		now := time.Now()
		w, qe := r.quota(m.by, rules.Vote, now)
		if qe == nil {
			qe = r.chargeNow(m.ctx, m.by, rules.Vote, w, now)
		}
		if qe != nil {
			return voteReply{err: qe}
		}
		r.startPoll(e, m.by)
		return voteReply{started: true}
	case p.outcome != 0 || !time.Now().Before(p.endsAt):
		return voteErr(kookboxv1.ErrorCode_ERROR_CODE_CONFLICT, "the vote has finished")
	case !p.tally.Add(m.by, m.choice):
		return voteErr(kookboxv1.ErrorCode_ERROR_CODE_CONFLICT, "you have already voted")
	}
	r.publish(func(ev *kookboxv1.Event) {
		ev.Body = &kookboxv1.Event_PollVote{PollVote: &kookboxv1.PollVote{EntryId: key, UserId: m.by, Choice: choiceProto(m.choice)}}
	})
	return voteReply{}
}

func (r *Room) startPoll(e *Entry, by string) {
	key := e.key()
	r.pollSeq++
	p := &poll{
		id:        r.pollSeq,
		tally:     rules.Open(by, e.RequestedBy),
		startedBy: by,
		endsAt:    time.Now().Add(r.cfg.PollDuration),
		duration:  r.cfg.PollDuration,
	}
	id := p.id
	p.timer = time.AfterFunc(r.cfg.PollDuration, func() { r.mb.post(msgPollEnd{entry: key, id: id}) })
	r.polls[key] = p
	r.publish(func(ev *kookboxv1.Event) {
		ev.Body = &kookboxv1.Event_PollStarted{PollStarted: &kookboxv1.PollStarted{EntryId: key, Poll: r.pollProto(p)}}
	})
}

func (r *Room) publishPollEnded(key string, p *poll) {
	r.publish(func(ev *kookboxv1.Event) {
		ev.Body = &kookboxv1.Event_PollEnded{PollEnded: &kookboxv1.PollEnded{EntryId: key, Poll: r.pollProto(p)}}
	})
}

func (r *Room) pollEnded(ctx context.Context, m msgPollEnd) error {
	p := r.polls[m.entry]
	if p == nil || p.id != m.id || p.outcome != 0 {
		return nil
	}
	p.timer = nil
	outcome := rules.Resolve(p.tally)
	e := r.entry(m.entry)
	if outcome != rules.VotedOff || e == nil {
		p.outcome = outcome
		r.publishPollEnded(m.entry, p)
		return nil
	}
	if r.isCurrent(e) {
		p.outcome = outcome
		r.publishPollEnded(m.entry, p)
		r.skipCurrent(p.startedBy, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_VOTED)
		return nil
	}
	removed := false
	defer func() {
		if !removed {
			r.cancelPoll(m.entry)
		}
	}()
	wasHead, ops, err := r.removeEntry(ctx, e, nil, r.votedOffEvent(e, p.startedBy))
	if err != nil {
		return err
	}
	removed = true
	p.outcome = outcome
	r.publishPollEnded(m.entry, p)
	return r.entryRemoved(ctx, ops, wasHead, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UPCOMING_TRACK_VOTED, p.startedBy)
}

// cancelPoll forgets an entry's poll, announcing the cancellation if it was still running.
func (r *Room) cancelPoll(key string) {
	p := r.polls[key]
	if p == nil {
		return
	}
	delete(r.polls, key)
	if p.timer != nil {
		p.timer.Stop()
	}
	if p.outcome == 0 {
		r.publish(func(ev *kookboxv1.Event) {
			ev.Body = &kookboxv1.Event_PollCancelled{PollCancelled: &kookboxv1.PollCancelled{EntryId: key}}
		})
	}
}

func (r *Room) sweepPolls() {
	for _, key := range slices.Sorted(maps.Keys(r.polls)) {
		ending := r.lastHead != nil && r.lastHead.key() == key && r.polls[key].outcome != 0
		if r.entry(key) == nil && !ending {
			r.cancelPoll(key)
		}
	}
}

// dropLeftHead removes a restored head that was skipped or voted off before its removal was saved.
func (r *Room) dropLeftHead(ctx context.Context) error {
	h := r.head
	if h == nil || r.headStarted {
		return nil
	}
	events := r.removalEvents(h)
	if p := r.polls[h.key()]; len(events) == 0 && p != nil && p.outcome == rules.VotedOff {
		events = []PlayEvent{r.votedOffEvent(h, p.startedBy)}
	}
	if len(events) == 0 {
		return nil
	}
	if err := r.commit(ctx, Change{Removed: []*Entry{h}, Order: r.upcoming, Events: events}); err != nil {
		return err
	}
	r.head = nil
	return nil
}

func (r *Room) stopPolls() {
	for _, p := range r.polls {
		if p.timer != nil {
			p.timer.Stop()
		}
	}
}
