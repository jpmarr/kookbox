package kookbot

import (
	"strings"
	"testing"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

type recorder struct {
	violations []Violation
	counts     map[string]int
}

func newRecorder() *recorder { return &recorder{counts: map[string]int{}} }

func (r *recorder) model(history int) *Model {
	return newModel("t", "", func(v Violation) { r.violations = append(r.violations, v) }, func(n string) { r.counts[n]++ }, history)
}

func (r *recorder) kinds() string {
	var out []string
	for _, v := range r.violations {
		out = append(out, v.Kind)
	}
	return strings.Join(out, ",")
}

func entry(id string) *kookboxv1.QueueEntry { return &kookboxv1.QueueEntry{Id: id} }

func snapshotEv(epoch string, seq uint64, now string, queue ...string) *kookboxv1.Event {
	s := &kookboxv1.Snapshot{Epoch: epoch}
	if now != "" {
		s.NowPlaying = entry(now)
	}
	for _, id := range queue {
		s.Queue = append(s.Queue, entry(id))
	}
	return &kookboxv1.Event{Seq: seq, Body: &kookboxv1.Event_Snapshot{Snapshot: s}}
}

func joinRes(epoch string, seq uint64, resumed bool) *kookboxv1.Result {
	return &kookboxv1.Result{Outcome: &kookboxv1.Result_JoinRoom{JoinRoom: &kookboxv1.JoinRoomResult{Epoch: epoch, Seq: seq, Resumed: resumed}}}
}

func queueEv(seq uint64, ops ...*kookboxv1.QueueOp) *kookboxv1.Event {
	return &kookboxv1.Event{Seq: seq, Body: &kookboxv1.Event_QueueChanged{QueueChanged: &kookboxv1.QueueChanged{Ops: ops}}}
}

func insert(i uint32, id string) *kookboxv1.QueueOp {
	return &kookboxv1.QueueOp{Op: &kookboxv1.QueueOp_Insert{Insert: &kookboxv1.QueueInsert{Index: i, Entry: entry(id)}}}
}

func remove(id string) *kookboxv1.QueueOp {
	return &kookboxv1.QueueOp{Op: &kookboxv1.QueueOp_Remove{Remove: &kookboxv1.QueueRemove{EntryId: id}}}
}

func move(id string, to uint32) *kookboxv1.QueueOp {
	return &kookboxv1.QueueOp{Op: &kookboxv1.QueueOp_Move{Move: &kookboxv1.QueueMove{EntryId: id, ToIndex: to}}}
}

func trackEv(seq uint64, id string) *kookboxv1.Event {
	return &kookboxv1.Event{Seq: seq, Body: &kookboxv1.Event_TrackChanged{TrackChanged: &kookboxv1.TrackChanged{Entry: entry(id)}}}
}

func freshJoin(m *Model, epoch string, seq uint64) {
	m.joining()
	m.Joined(&kookboxv1.JoinRoom{}, joinRes(epoch, seq, false))
}

func TestModelFollowsQueue(t *testing.T) {
	r := newRecorder()
	m := r.model(16)
	freshJoin(m, "e1", 5)
	m.Event(snapshotEv("e1", 5, "a", "b", "c"))
	m.Event(queueEv(6, insert(2, "d"), move("b", 2)))
	m.Event(&kookboxv1.Event{Body: &kookboxv1.Event_MemberChanged{MemberChanged: &kookboxv1.MemberChanged{}}})
	m.Event(trackEv(7, "c"))
	m.Event(queueEv(8, remove("c")))
	m.Event(queueEv(7, remove("d")))
	if r.kinds() != "" {
		t.Fatalf("violations %v", r.violations)
	}
	if got := m.fingerprintLocked(); got != "c|d,b" {
		t.Fatalf("fingerprint %q", got)
	}
	if fp, ok := m.history.get("e1", 6); !ok || fp != "a|c,d,b" {
		t.Fatalf("history at 6: %q %v", fp, ok)
	}
	if r.counts["stale_events"] != 1 {
		t.Fatalf("counts %v", r.counts)
	}
}

func TestModelViolations(t *testing.T) {
	for _, tc := range []struct {
		name   string
		events []*kookboxv1.Event
		want   string
	}{
		{"gap", []*kookboxv1.Event{queueEv(8, insert(0, "x"))}, "gap"},
		{"unknown entry", []*kookboxv1.Event{queueEv(6, remove("zz"))}, "model"},
		{"duplicate insert", []*kookboxv1.Event{queueEv(6, insert(0, "b"))}, "model"},
		{"insert past end", []*kookboxv1.Event{queueEv(6, insert(9, "x"))}, "model"},
		{"vote without poll", []*kookboxv1.Event{{Seq: 6, Body: &kookboxv1.Event_PollVote{PollVote: &kookboxv1.PollVote{EntryId: "b"}}}}, "model"},
		{"live snapshot", []*kookboxv1.Event{snapshotEv("e2", 1, "a")}, "recovery"},
		{"other room", []*kookboxv1.Event{{RoomId: "lounge", Seq: 6, Body: &kookboxv1.Event_PollCancelled{PollCancelled: &kookboxv1.PollCancelled{}}}}, "room"},
		{"no body", []*kookboxv1.Event{{Seq: 6}}, "model"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			r := newRecorder()
			m := r.model(0)
			freshJoin(m, "e1", 5)
			m.Event(snapshotEv("e1", 5, "a", "b"))
			for _, ev := range tc.events {
				m.Event(ev)
			}
			if r.kinds() != tc.want {
				t.Fatalf("violations %v, want %s", r.violations, tc.want)
			}
		})
	}
}

func TestModelJoinOrdering(t *testing.T) {
	r := newRecorder()
	m := r.model(0)
	freshJoin(m, "e1", 5)
	m.Event(queueEv(6, insert(0, "x")))
	if r.kinds() != "order" || !m.Broken() {
		t.Fatalf("event before snapshot: %v", r.violations)
	}

	r = newRecorder()
	m = r.model(0)
	freshJoin(m, "e1", 5)
	m.Event(snapshotEv("e1", 4, ""))
	if r.kinds() != "snapshot" {
		t.Fatalf("snapshot seq mismatch: %v", r.violations)
	}
}

func TestModelResume(t *testing.T) {
	r := newRecorder()
	m := r.model(0)
	freshJoin(m, "e1", 5)
	m.Event(snapshotEv("e1", 5, "a", "b"))
	epoch, seq := m.Cursor()

	m.joining()
	m.Joined(&kookboxv1.JoinRoom{Epoch: epoch, LastSeq: seq}, joinRes("e1", 7, true))
	if m.Ready() {
		t.Fatal("ready before the replay reached the joined seq")
	}
	m.Event(queueEv(6, insert(0, "x")))
	m.Event(queueEv(7, remove("x")))
	if r.kinds() != "" || !m.Ready() || r.counts["resumes"] != 1 {
		t.Fatalf("resume: %v %v", r.violations, r.counts)
	}

	m.joining()
	m.Joined(&kookboxv1.JoinRoom{Epoch: "e1", LastSeq: 7}, joinRes("e2", 0, false))
	m.Event(snapshotEv("e2", 0, ""))
	if r.kinds() != "" || r.counts["resume_fallbacks"] != 1 || !m.Live() {
		t.Fatalf("fallback: %v %v", r.violations, r.counts)
	}

	m.joining()
	m.Joined(&kookboxv1.JoinRoom{Epoch: "e2", LastSeq: 3}, joinRes("e2", 9, true))
	if r.kinds() != "resume" || !m.Broken() {
		t.Fatalf("cursor mismatch: %v", r.violations)
	}
	if e, s := m.Cursor(); e != "" || s != 0 {
		t.Fatalf("broken model kept cursor %s/%d", e, s)
	}
}

func TestModelPolls(t *testing.T) {
	r := newRecorder()
	m := r.model(0)
	freshJoin(m, "e1", 1)
	m.Event(snapshotEv("e1", 1, "a", "b"))
	m.Event(&kookboxv1.Event{Seq: 2, Body: &kookboxv1.Event_PollStarted{PollStarted: &kookboxv1.PollStarted{EntryId: "b",
		Poll: &kookboxv1.Poll{SkipUserIds: []string{"dev:x"}}}}})
	m.Event(&kookboxv1.Event{Seq: 3, Body: &kookboxv1.Event_PollVote{PollVote: &kookboxv1.PollVote{EntryId: "b", UserId: "dev:y",
		Choice: kookboxv1.VoteChoice_VOTE_CHOICE_KEEP}}})
	v := m.view()
	if p := v.Queue[0].GetPoll(); len(p.GetKeepUserIds()) != 1 || len(p.GetSkipUserIds()) != 1 {
		t.Fatalf("poll %v", p)
	}
	m.Event(&kookboxv1.Event{Seq: 4, Body: &kookboxv1.Event_PollCancelled{PollCancelled: &kookboxv1.PollCancelled{EntryId: "b"}}})
	if m.view().Queue[0].GetPoll() != nil || r.kinds() != "" {
		t.Fatalf("cancelled poll kept: %v", r.violations)
	}
}
