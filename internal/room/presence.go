package room

import (
	"slices"
	"strings"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/rules"
)

// DefaultPresenceGrace is how long a user stays present after their last connection closes.
const DefaultPresenceGrace = 20 * time.Second

type presence struct {
	conns        int
	gen          int
	timer        *time.Timer
	name, avatar string
}

type (
	msgPresenceGrace struct {
		user string
		gen  int
	}
	msgProfileChanged struct{ user string }
)

// ProfileChanged tells the room that a user's name or avatar changed.
func (r *Room) ProfileChanged(userID string) { r.mb.post(msgProfileChanged{userID}) }

func presenceUser(sub gateway.Subscription) string {
	p := sub.Principal()
	if p.Display != 0 {
		return ""
	}
	return p.UserID
}

func (r *Room) connected(sub gateway.Subscription) {
	id := presenceUser(sub)
	if id == "" {
		return
	}
	if e := r.present[id]; e != nil {
		e.conns++
		e.stop()
		return
	}
	e := &presence{conns: 1}
	e.name, e.avatar = r.cfg.Names(id), r.cfg.Avatars(id)
	r.present[id] = e
	r.publishPresence(id, e, true)
}

func (r *Room) disconnected(sub gateway.Subscription) {
	id := presenceUser(sub)
	e := r.present[id]
	if e == nil {
		return
	}
	if e.conns--; e.conns > 0 {
		return
	}
	grace := r.cfg.PresenceGrace
	if !r.cfg.Permissions.Allows(id, rules.Join) {
		grace = 0
	}
	e.stop()
	gen := e.gen
	e.timer = time.AfterFunc(grace, func() { r.mb.post(msgPresenceGrace{id, gen}) })
}

func (r *Room) presenceGrace(m msgPresenceGrace) {
	if e := r.present[m.user]; e != nil && e.gen == m.gen && e.conns == 0 {
		r.gone(m.user, e)
	}
}

func (r *Room) gone(id string, e *presence) {
	e.stop()
	delete(r.present, id)
	r.publishPresence(id, e, false)
}

func (e *presence) stop() {
	e.gen++
	if e.timer != nil {
		e.timer.Stop()
		e.timer = nil
	}
}

func (r *Room) stopPresence() {
	for _, e := range r.present {
		e.stop()
	}
}

func (r *Room) profileChanged(m msgProfileChanged) {
	r.refreshProfile(m.user)
	e := r.present[m.user]
	if _, member := r.cfg.Permissions.Role(m.user); e == nil && !member {
		return
	}
	if e != nil {
		name, avatar := r.cfg.Names(m.user), r.cfg.Avatars(m.user)
		if name != e.name || avatar != e.avatar {
			e.name, e.avatar = name, avatar
			r.publishPresence(m.user, e, true)
		}
	}
	r.broadcastMemberChanged(m.user)
}

// refreshProfile re-renders the visible entries that show the user.
func (r *Room) refreshProfile(user string) {
	shown := withHead(r.head, r.upcoming)
	if r.lastHead != nil && r.lastHead != r.head {
		shown = append([]*Entry{r.lastHead}, shown...)
	}
	var ops []*kookboxv1.QueueOp
	for _, e := range shown {
		if e.RequestedBy == user || e.DedicatedTo == user {
			ops = append(ops, updateOp(r.render(e)))
		}
	}
	r.publishQueue(kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UNSPECIFIED, "", ops)
}

func (r *Room) broadcastMemberChanged(user string) {
	ev := &kookboxv1.Event{RoomId: r.cfg.Slug, AtUnixMs: time.Now().UnixMilli(),
		Body: &kookboxv1.Event_MemberChanged{MemberChanged: &kookboxv1.MemberChanged{UserId: user}}}
	for sub := range r.subs {
		if !sub.Deliver(ev) {
			r.dropSub(sub)
		}
	}
}

func (r *Room) publishPresence(id string, e *presence, online bool) {
	r.publish(func(ev *kookboxv1.Event) {
		ev.Body = &kookboxv1.Event_PresenceChanged{PresenceChanged: &kookboxv1.PresenceChanged{
			User: presentUser(id, e), Online: online}}
	})
}

func presentUser(id string, e *presence) *kookboxv1.PresentUser {
	return &kookboxv1.PresentUser{UserId: id, Name: e.name, Avatar: e.avatar}
}

func (r *Room) presentUsers() []*kookboxv1.PresentUser {
	out := make([]*kookboxv1.PresentUser, 0, len(r.present))
	for id, e := range r.present {
		out = append(out, presentUser(id, e))
	}
	slices.SortFunc(out, func(a, b *kookboxv1.PresentUser) int { return strings.Compare(a.UserId, b.UserId) })
	return out
}
