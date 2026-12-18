package kookbot

import (
	"fmt"
	"slices"
	"strings"
	"sync"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

type phase int

const (
	phaseIdle phase = iota
	phaseJoining
	phaseSnapshot
	phaseLive
	phaseBroken
)

// Violation is an invariant the server broke.
type Violation struct {
	Kind   string `json:"kind"`
	Bot    string `json:"bot"`
	Detail string `json:"detail"`
}

// Model follows one bot's view of a room across reconnects, applying events the way the web client does.
type Model struct {
	bot    string
	room   string
	report func(Violation)
	count  func(name string)

	mu      sync.Mutex
	phase   phase
	joinSeq uint64
	epoch   string
	seq     uint64
	now     *kookboxv1.QueueEntry
	queue   []*kookboxv1.QueueEntry

	history *history
}

func newModel(bot, room string, report func(Violation), count func(string), historySize int) *Model {
	m := &Model{bot: bot, room: room, report: report, count: count}
	if historySize > 0 {
		m.history = newHistory(historySize)
	}
	return m
}

func (m *Model) violate(kind, format string, args ...any) {
	m.report(Violation{Kind: kind, Bot: m.bot, Detail: fmt.Sprintf(format, args...)})
}

// Cursor returns the resume position: empty when the bot should join fresh.
func (m *Model) Cursor() (epoch string, seq uint64) {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.epoch, m.seq
}

// Forget drops the cursor so the next join is fresh.
func (m *Model) Forget() {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.epoch, m.seq = "", 0
}

func (m *Model) joining() {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.phase = phaseJoining
}

// Live reports whether the model is in step with the server.
func (m *Model) Live() bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.phase == phaseLive
}

// Ready reports a live model that has caught up with the seq its join advertised.
func (m *Model) Ready() bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.phase == phaseLive && m.seq >= m.joinSeq
}

// Broken reports a model that lost step and needs a fresh join.
func (m *Model) Broken() bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.phase == phaseBroken
}

func (m *Model) breakLocked() {
	m.phase = phaseBroken
	m.epoch, m.seq = "", 0
}

// Joined implements Handler.
func (m *Model) Joined(req *kookboxv1.JoinRoom, res *kookboxv1.Result) {
	m.mu.Lock()
	defer m.mu.Unlock()
	jr := res.GetJoinRoom()
	if jr == nil {
		m.phase = phaseIdle
		return
	}
	resuming := req.GetEpoch() != "" && req.GetLastSeq() > 0
	if !jr.GetResumed() {
		if resuming {
			m.count("resume_fallbacks")
		}
		m.phase, m.joinSeq = phaseSnapshot, jr.GetSeq()
		return
	}
	m.count("resumes")
	m.joinSeq = jr.GetSeq()
	switch {
	case !resuming || jr.GetEpoch() != req.GetEpoch():
		m.violate("resume", "resumed epoch %q from cursor %q/%d", jr.GetEpoch(), req.GetEpoch(), req.GetLastSeq())
		m.breakLocked()
	case jr.GetSeq() < req.GetLastSeq():
		m.violate("resume", "resumed at seq %d behind cursor %d", jr.GetSeq(), req.GetLastSeq())
		m.breakLocked()
	case m.epoch != req.GetEpoch() || m.seq != req.GetLastSeq():
		m.violate("resume", "cursor %q/%d does not match model %q/%d", req.GetEpoch(), req.GetLastSeq(), m.epoch, m.seq)
		m.breakLocked()
	default:
		m.phase = phaseLive
	}
}

// Event implements Handler.
func (m *Model) Event(ev *kookboxv1.Event) {
	m.mu.Lock()
	defer m.mu.Unlock()
	s := ev.GetSnapshot()
	if ev.GetSeq() == 0 && s == nil {
		return
	}
	if ev.GetRoomId() != m.room {
		m.violate("room", "seq %d %T for room %q", ev.GetSeq(), ev.GetBody(), ev.GetRoomId())
		m.breakLocked()
		return
	}
	if s != nil {
		m.snapshot(ev, s)
		return
	}
	switch m.phase {
	case phaseSnapshot:
		m.violate("order", "seq %d %T before the join snapshot", ev.GetSeq(), ev.GetBody())
		m.breakLocked()
		return
	case phaseLive:
	default:
		return
	}
	switch {
	case ev.GetSeq() <= m.seq:
		m.count("stale_events")
		return
	case ev.GetSeq() != m.seq+1:
		m.violate("gap", "have seq %d, got %d (%T)", m.seq, ev.GetSeq(), ev.GetBody())
		m.breakLocked()
		return
	}
	if err := m.apply(ev); err != nil {
		m.violate("model", "seq %d: %v", ev.GetSeq(), err)
		m.breakLocked()
		return
	}
	m.seq = ev.GetSeq()
	m.remember()
}

func (m *Model) snapshot(ev *kookboxv1.Event, s *kookboxv1.Snapshot) {
	switch m.phase {
	case phaseSnapshot:
		if ev.GetSeq() != m.joinSeq {
			m.violate("snapshot", "join said seq %d, snapshot has %d", m.joinSeq, ev.GetSeq())
		}
	case phaseLive:
		m.count("recoveries")
		m.violate("recovery", "live snapshot: epoch %q → %q at seq %d", m.epoch, s.GetEpoch(), ev.GetSeq())
	default:
		return
	}
	m.phase = phaseLive
	m.epoch, m.seq = s.GetEpoch(), ev.GetSeq()
	m.now = s.GetNowPlaying()
	m.queue = slices.Clone(s.GetQueue())
	m.remember()
}

func (m *Model) apply(ev *kookboxv1.Event) error {
	switch b := ev.GetBody().(type) {
	case *kookboxv1.Event_TrackChanged:
		m.now = b.TrackChanged.GetEntry()
	case *kookboxv1.Event_QueueChanged:
		return m.applyOps(b.QueueChanged.GetOps())
	case *kookboxv1.Event_PollStarted:
		m.patchPoll(b.PollStarted.GetEntryId(), func(*kookboxv1.Poll) *kookboxv1.Poll { return b.PollStarted.GetPoll() })
	case *kookboxv1.Event_PollEnded:
		m.patchPoll(b.PollEnded.GetEntryId(), func(*kookboxv1.Poll) *kookboxv1.Poll { return b.PollEnded.GetPoll() })
	case *kookboxv1.Event_PollCancelled:
		m.patchPoll(b.PollCancelled.GetEntryId(), func(*kookboxv1.Poll) *kookboxv1.Poll { return nil })
	case nil:
		return fmt.Errorf("event with no body")
	case *kookboxv1.Event_PollVote:
		v := b.PollVote
		var err error
		m.patchPoll(v.GetEntryId(), func(p *kookboxv1.Poll) *kookboxv1.Poll {
			if p == nil {
				err = fmt.Errorf("vote on %s without a poll", v.GetEntryId())
				return nil
			}
			if v.GetChoice() == kookboxv1.VoteChoice_VOTE_CHOICE_KEEP {
				p.KeepUserIds = append(p.KeepUserIds, v.GetUserId())
			} else {
				p.SkipUserIds = append(p.SkipUserIds, v.GetUserId())
			}
			return p
		})
		return err
	}
	return nil
}

func (m *Model) applyOps(ops []*kookboxv1.QueueOp) error {
	nowID := m.now.GetId()
	out := slices.Clone(m.queue)
	indexOf := func(id string) (int, error) {
		i := slices.IndexFunc(out, func(e *kookboxv1.QueueEntry) bool { return e.GetId() == id })
		if i < 0 {
			return 0, fmt.Errorf("unknown entry %s", id)
		}
		return i, nil
	}
	for _, op := range ops {
		switch o := op.GetOp().(type) {
		case *kookboxv1.QueueOp_Insert:
			idx := int(o.Insert.GetIndex())
			id := o.Insert.GetEntry().GetId()
			if idx > len(out) {
				return fmt.Errorf("insert %s at %d of %d", id, idx, len(out))
			}
			if _, err := indexOf(id); err == nil {
				return fmt.Errorf("duplicate entry %s", id)
			}
			out = slices.Insert(out, idx, o.Insert.GetEntry())
		case *kookboxv1.QueueOp_Remove:
			i, err := indexOf(o.Remove.GetEntryId())
			if err != nil {
				return err
			}
			out = slices.Delete(out, i, i+1)
		case *kookboxv1.QueueOp_Move:
			i, err := indexOf(o.Move.GetEntryId())
			if err != nil {
				return err
			}
			e := out[i]
			out = slices.Delete(out, i, i+1)
			to := int(o.Move.GetToIndex())
			if to > len(out) {
				return fmt.Errorf("move %s to %d of %d", e.GetId(), to, len(out))
			}
			out = slices.Insert(out, to, e)
		case *kookboxv1.QueueOp_Update:
			e := o.Update.GetEntry()
			if nowID != "" && e.GetId() == nowID {
				m.now = e
				continue
			}
			i, err := indexOf(e.GetId())
			if err != nil {
				return err
			}
			out[i] = e
		default:
			return fmt.Errorf("unknown queue op %T", o)
		}
	}
	m.queue = out
	return nil
}

func (m *Model) patchPoll(entryID string, update func(*kookboxv1.Poll) *kookboxv1.Poll) {
	e := m.now
	if e.GetId() != entryID {
		i := slices.IndexFunc(m.queue, func(q *kookboxv1.QueueEntry) bool { return q.GetId() == entryID })
		if i < 0 {
			return
		}
		e = m.queue[i]
	}
	e.Poll = update(e.GetPoll())
}

func (m *Model) fingerprintLocked() string {
	ids := make([]string, 0, len(m.queue))
	for _, e := range m.queue {
		ids = append(ids, e.GetId())
	}
	return m.now.GetId() + "|" + strings.Join(ids, ",")
}

func (m *Model) remember() {
	if m.history != nil {
		m.history.add(m.epoch, m.seq, m.fingerprintLocked())
	}
}

func fingerprint(s *kookboxv1.Snapshot) string {
	ids := make([]string, 0, len(s.GetQueue()))
	for _, e := range s.GetQueue() {
		ids = append(ids, e.GetId())
	}
	return s.GetNowPlaying().GetId() + "|" + strings.Join(ids, ",")
}

// lookup returns the fingerprint the model had at epoch/seq, and where the model is now.
func (m *Model) lookup(epoch string, seq uint64) (fp string, found bool, curEpoch string, curSeq uint64) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.history != nil {
		fp, found = m.history.get(epoch, seq)
	}
	return fp, found, m.epoch, m.seq
}

// View is a copy of what a personality needs to choose its next command.
type View struct {
	Now   *kookboxv1.QueueEntry
	Queue []*kookboxv1.QueueEntry
}

func (m *Model) view() View {
	m.mu.Lock()
	defer m.mu.Unlock()
	v := View{Queue: make([]*kookboxv1.QueueEntry, 0, len(m.queue))}
	if m.now != nil {
		v.Now = cloneEntry(m.now)
	}
	for _, e := range m.queue {
		v.Queue = append(v.Queue, cloneEntry(e))
	}
	return v
}

func cloneEntry(e *kookboxv1.QueueEntry) *kookboxv1.QueueEntry {
	c := &kookboxv1.QueueEntry{Id: e.GetId(), Locked: e.GetLocked(), RequestedByUserId: e.GetRequestedByUserId()}
	if p := e.GetPoll(); p != nil {
		c.Poll = &kookboxv1.Poll{Outcome: p.GetOutcome(), EndsAtUnixMs: p.GetEndsAtUnixMs(),
			KeepUserIds: slices.Clone(p.GetKeepUserIds()), SkipUserIds: slices.Clone(p.GetSkipUserIds())}
	}
	return c
}

type historyKey struct {
	epoch string
	seq   uint64
}

type history struct {
	size  int
	order []historyKey
	fps   map[historyKey]string
}

func newHistory(size int) *history {
	return &history{size: size, fps: make(map[historyKey]string, size)}
}

func (h *history) add(epoch string, seq uint64, fp string) {
	k := historyKey{epoch, seq}
	if _, ok := h.fps[k]; !ok {
		h.order = append(h.order, k)
	}
	h.fps[k] = fp
	if len(h.order) > h.size {
		delete(h.fps, h.order[0])
		h.order = h.order[1:]
	}
}

func (h *history) get(epoch string, seq uint64) (string, bool) {
	fp, ok := h.fps[historyKey{epoch, seq}]
	return fp, ok
}
