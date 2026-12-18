package room

import (
	"context"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/rules"
)

type msgClearDedication struct {
	ctx   context.Context
	by    string
	entry string
	reply chan *kookboxv1.Error
}

func (m msgClearDedication) errReply() chan *kookboxv1.Error { return m.reply }

// ClearDedication removes an entry's dedication; its requester and moderators may.
func (r *Room) ClearDedication(ctx context.Context, p auth.Principal, req *kookboxv1.ClearDedication) (*kookboxv1.ClearDedicationResult, *kookboxv1.Error) {
	switch {
	case p.UserID == "":
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "sign in first")
	case req.GetEntryId() == "":
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "no entry")
	}
	m := msgClearDedication{ctx: ctx, by: p.UserID, entry: req.GetEntryId(), reply: make(chan *kookboxv1.Error, 1)}
	if e := r.ask(ctx, m); e != nil {
		return nil, e
	}
	return &kookboxv1.ClearDedicationResult{}, nil
}

func (r *Room) clearDedication(m msgClearDedication) error {
	if m.ctx.Err() != nil {
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
		return nil
	}
	e := r.entry(m.entry)
	if e == nil {
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_CONFLICT, "that track has left the queue")
		return nil
	}
	if denied := r.mayClearDedication(m.by, e); denied != nil {
		m.reply <- denied
		return nil
	}
	if e.Dedication == "" && e.DedicatedTo == "" {
		m.reply <- nil
		return nil
	}
	found, err := r.cfg.Store.ClearDedication(m.ctx, r.cfg.ID, e.ID)
	if err != nil {
		if m.ctx.Err() != nil {
			m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
			return nil
		}
		return err
	}
	if !found {
		m.reply <- rpcError(kookboxv1.ErrorCode_ERROR_CODE_CONFLICT, "that track has left the queue")
		return nil
	}
	e.Dedication, e.DedicatedTo = "", ""
	m.reply <- nil
	r.publishQueue(kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_DEDICATION_CLEARED, m.by, []*kookboxv1.QueueOp{updateOp(r.render(e))})
	return nil
}

func (r *Room) mayClearDedication(by string, e *Entry) *kookboxv1.Error {
	if by == e.RequestedBy {
		return r.still(by, rules.Join, "you are no longer in this room")
	}
	return r.still(by, rules.ModerateDedications, "you can't remove dedications")
}
