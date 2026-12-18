package room

import (
	"slices"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

func trimFillers(up []*Entry, target int) (kept, removed []*Entry) {
	kept = up
	for len(kept) > target && kept[len(kept)-1].Kind == Filler {
		removed = append(removed, kept[len(kept)-1])
		kept = kept[:len(kept)-1]
	}
	return kept, removed
}

func indexOf(up []*Entry, key string) int {
	return slices.IndexFunc(up, func(e *Entry) bool { return e.key() == key })
}

func without(up []*Entry, drop ...*Entry) []*Entry {
	return slices.DeleteFunc(slices.Clone(up), func(e *Entry) bool { return slices.Contains(drop, e) })
}

func inserted(up []*Entry, i int, e *Entry) []*Entry {
	return slices.Insert(slices.Clone(up), i, e)
}

func withHead(head *Entry, up []*Entry) []*Entry {
	if head == nil {
		return slices.Clone(up)
	}
	return append([]*Entry{head}, up...)
}

func insertOp(i int, qe *kookboxv1.QueueEntry) *kookboxv1.QueueOp {
	return &kookboxv1.QueueOp{Op: &kookboxv1.QueueOp_Insert{Insert: &kookboxv1.QueueInsert{Index: uint32(i), Entry: qe}}}
}

func removeOp(e *Entry) *kookboxv1.QueueOp {
	return &kookboxv1.QueueOp{Op: &kookboxv1.QueueOp_Remove{Remove: &kookboxv1.QueueRemove{EntryId: e.key()}}}
}

func moveOp(i int, e *Entry) *kookboxv1.QueueOp {
	return &kookboxv1.QueueOp{Op: &kookboxv1.QueueOp_Move{Move: &kookboxv1.QueueMove{EntryId: e.key(), ToIndex: uint32(i)}}}
}

func updateOp(qe *kookboxv1.QueueEntry) *kookboxv1.QueueOp {
	return &kookboxv1.QueueOp{Op: &kookboxv1.QueueOp_Update{Update: &kookboxv1.QueueUpdate{Entry: qe}}}
}

func removeOps(es []*Entry) []*kookboxv1.QueueOp {
	ops := make([]*kookboxv1.QueueOp, 0, len(es))
	for _, e := range es {
		ops = append(ops, removeOp(e))
	}
	return ops
}
