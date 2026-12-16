package room

import (
	"slices"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

// requestIndex is where a new request goes: after the last request, ahead of every filler after it.
func requestIndex(up []*Entry) int {
	idx := 0
	for i, e := range up {
		if e.Kind == Request {
			idx = i + 1
		}
	}
	return idx
}

// normalize moves requests ahead of fillers, keeping each group's order.
func normalize(up []*Entry) ([]*Entry, bool) {
	out := make([]*Entry, 0, len(up))
	for _, e := range up {
		if e.Kind == Request {
			out = append(out, e)
		}
	}
	for _, e := range up {
		if e.Kind != Request {
			out = append(out, e)
		}
	}
	return out, !slices.Equal(out, up)
}

// trimFillers drops trailing fillers while the queue is longer than target.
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

func insertOp(i int, e *Entry) *kookboxv1.QueueOp {
	return &kookboxv1.QueueOp{Op: &kookboxv1.QueueOp_Insert{Insert: &kookboxv1.QueueInsert{Index: uint32(i), Entry: e.proto()}}}
}

func removeOp(e *Entry) *kookboxv1.QueueOp {
	return &kookboxv1.QueueOp{Op: &kookboxv1.QueueOp_Remove{Remove: &kookboxv1.QueueRemove{EntryId: e.key()}}}
}

func removeOps(es []*Entry) []*kookboxv1.QueueOp {
	ops := make([]*kookboxv1.QueueOp, 0, len(es))
	for _, e := range es {
		ops = append(ops, removeOp(e))
	}
	return ops
}
