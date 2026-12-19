package room

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"maps"
	"slices"
	"time"

	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/rules"
)

const pruneEvery = time.Hour

type quotaKey struct {
	user string
	perm rules.Permission
}

type quotas struct {
	loc    *time.Location
	set    PolicySet
	uses   map[quotaKey][]time.Time
	sent   map[gateway.Subscription]*kookboxv1.PolicyWindow
	due    map[gateway.Subscription]time.Time
	timer  *time.Timer
	gen    int
	pruned time.Time
}

type (
	msgPolicyTick    struct{ gen int }
	msgMemberChanged struct{ user string }
	msgSetPolicy     struct {
		ctx    context.Context
		by     string
		scope  PolicyScope
		perm   rules.Permission
		policy *rules.Policy
		reply  chan *kookboxv1.Error
	}
	msgGetPolicies struct {
		by      string
		preview string
		out     *kookboxv1.GetPoliciesResult
		reply   chan *kookboxv1.Error
	}
	msgSetTimeZone struct {
		ctx   context.Context
		by    string
		zone  string
		loc   *time.Location
		reply chan *kookboxv1.Error
	}
)

func (m msgSetPolicy) errReply() chan *kookboxv1.Error   { return m.reply }
func (m msgSetTimeZone) errReply() chan *kookboxv1.Error { return m.reply }
func (m msgGetPolicies) errReply() chan *kookboxv1.Error { return m.reply }

// MemberChanged tells the room that a member's role, overrides or policies changed.
func (r *Room) MemberChanged(userID string) { r.mb.post(msgMemberChanged{userID}) }

// SetPolicy sets or clears one quota policy.
func (r *Room) SetPolicy(ctx context.Context, p auth.Principal, req *kookboxv1.SetPolicy) (*kookboxv1.SetPolicyResult, *kookboxv1.Error) {
	if e := r.allowed(p, rules.ManageRoom, policiesDenied); e != nil {
		return nil, e
	}
	perm, ok := rules.ParsePermission(req.GetPermission())
	if !ok || !rules.IsQuotaPermission(perm) {
		return nil, invalidErr("policies apply to request_track, request_album, vote or skip")
	}
	scope, e := policyScope(req)
	if e != nil {
		return nil, e
	}
	var pol *rules.Policy
	switch c := req.GetChange().(type) {
	case *kookboxv1.SetPolicy_Spec:
		v, err := policyFromProto(c.Spec)
		if err != nil {
			return nil, invalidErr(err.Error())
		}
		pol = &v
	case *kookboxv1.SetPolicy_Legacy:
		v, err := rules.ParseLegacy(c.Legacy)
		if err != nil {
			return nil, invalidErr(err.Error())
		}
		pol = &v
	case *kookboxv1.SetPolicy_Clear:
		if !c.Clear {
			return nil, invalidErr("nothing to change")
		}
	default:
		return nil, invalidErr("nothing to change")
	}
	m := msgSetPolicy{ctx: ctx, by: p.UserID, scope: scope, perm: perm, policy: pol, reply: make(chan *kookboxv1.Error, 1)}
	if e := r.ask(ctx, m); e != nil {
		return nil, e
	}
	return &kookboxv1.SetPolicyResult{}, nil
}

// GetPolicies returns every stored policy and, when asked, what one person's saved policies allow now.
func (r *Room) GetPolicies(ctx context.Context, p auth.Principal, req *kookboxv1.GetPolicies) (*kookboxv1.GetPoliciesResult, *kookboxv1.Error) {
	if e := r.allowed(p, rules.ManageRoom, policiesDenied); e != nil {
		return nil, e
	}
	out := &kookboxv1.GetPoliciesResult{}
	if e := r.ask(ctx, msgGetPolicies{by: p.UserID, preview: req.GetPreviewUserId(), out: out, reply: make(chan *kookboxv1.Error, 1)}); e != nil {
		return nil, e
	}
	return out, nil
}

const policiesDenied = "you can't change this room's policies"

// SetRoomTimeZone sets the IANA zone the room's policies run in; empty means the server's.
func (r *Room) SetRoomTimeZone(ctx context.Context, p auth.Principal, req *kookboxv1.SetRoomTimeZone) (*kookboxv1.SetRoomTimeZoneResult, *kookboxv1.Error) {
	if e := r.allowed(p, rules.ManageRoom, "you can't change this room's time zone"); e != nil {
		return nil, e
	}
	zone := req.GetTimeZone()
	loc := time.Local
	if zone != "" {
		var err error
		if loc, err = time.LoadLocation(zone); err != nil || zone == "Local" {
			return nil, invalidErr("unknown time zone")
		}
	}
	m := msgSetTimeZone{ctx: ctx, by: p.UserID, zone: zone, loc: loc, reply: make(chan *kookboxv1.Error, 1)}
	if e := r.ask(ctx, m); e != nil {
		return nil, e
	}
	return &kookboxv1.SetRoomTimeZoneResult{}, nil
}

func invalidErr(detail string) *kookboxv1.Error {
	return rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, detail)
}

func policyScope(req *kookboxv1.SetPolicy) (PolicyScope, *kookboxv1.Error) {
	switch s := req.GetScope().(type) {
	case *kookboxv1.SetPolicy_RoomDefault:
		if s.RoomDefault {
			return PolicyScope{}, nil
		}
	case *kookboxv1.SetPolicy_Role:
		if role, ok := rules.ParseRole(s.Role); ok {
			return PolicyScope{Role: role}, nil
		}
		return PolicyScope{}, invalidErr("unknown role")
	case *kookboxv1.SetPolicy_UserId:
		if s.UserId != "" {
			return PolicyScope{UserID: s.UserId}, nil
		}
	}
	return PolicyScope{}, invalidErr("say whom the policy is for")
}

func policyFromProto(spec *kookboxv1.PolicySpec) (rules.Policy, error) {
	var p rules.Policy
	for i, pr := range spec.GetRules() {
		r, err := ruleFromProto(pr)
		if err != nil {
			return rules.Policy{}, fmt.Errorf("rule %d: %w", i+1, err)
		}
		p.Rules = append(p.Rules, r)
	}
	p = p.Normalize()
	return p, p.Validate()
}

func ruleFromProto(pr *kookboxv1.PolicyRule) (rules.Rule, error) {
	var r rules.Rule
	for _, d := range pr.GetDays() {
		if d < kookboxv1.Weekday_WEEKDAY_MONDAY || d > kookboxv1.Weekday_WEEKDAY_SUNDAY {
			return r, errors.New("unknown day")
		}
		r.Days |= rules.DaysOf(time.Weekday(int(d) % 7))
	}
	if pr.FromMinute != nil != (pr.ToMinute != nil) {
		return r, errors.New("give both a start and an end, or neither")
	}
	if pr.FromMinute != nil {
		if pr.GetFromMinute() >= 24*60 || pr.GetToMinute() > 24*60 {
			return r, errors.New("minutes run from 0 to 1440")
		}
		r.From, r.To = int(pr.GetFromMinute()), int(pr.GetToMinute())
	}
	if pr.GetDeny() {
		r.Effect = rules.Deny
	}
	if pr.QuotaCount != nil != (pr.QuotaWindowMinutes != nil) {
		return r, errors.New("give both a quota count and a window, or neither")
	}
	if pr.QuotaCount != nil {
		if pr.GetQuotaCount() > rules.MaxQuotaCount || pr.GetQuotaWindowMinutes() > uint32(rules.MaxQuotaWindow/time.Minute) {
			return r, errors.New("quota out of range")
		}
		r.Quota = &rules.Quota{Count: int(pr.GetQuotaCount()), Window: time.Duration(pr.GetQuotaWindowMinutes()) * time.Minute}
	}
	return r, nil
}

func policyToProto(p rules.Policy) *kookboxv1.PolicySpec {
	spec := &kookboxv1.PolicySpec{}
	for _, r := range p.Normalize().Rules {
		pr := &kookboxv1.PolicyRule{Deny: r.Effect == rules.Deny}
		if r.Days != rules.AllDays {
			for d := time.Monday; ; d = (d + 1) % 7 {
				if r.Days.Has(d) {
					pr.Days = append(pr.Days, kookboxv1.Weekday((int(d)+6)%7+1))
				}
				if d == time.Sunday {
					break
				}
			}
		}
		if r.From != 0 || r.To != 24*60 {
			from, to := uint32(r.From), uint32(r.To)
			pr.FromMinute, pr.ToMinute = &from, &to
		}
		if r.Quota != nil {
			n, m := uint32(r.Quota.Count), uint32(r.Quota.Window/time.Minute)
			pr.QuotaCount, pr.QuotaWindowMinutes = &n, &m
		}
		spec.Rules = append(spec.Rules, pr)
	}
	return spec
}

func (r *Room) getPolicies(m msgGetPolicies) {
	if e := r.still(m.by, rules.ManageRoom, policiesDenied); e != nil {
		m.reply <- e
		return
	}
	set := r.q.set
	for _, perm := range rules.QuotaPermissions {
		if p, ok := set.Room[perm]; ok {
			m.out.Policies = append(m.out.Policies, &kookboxv1.ScopedPolicy{Permission: perm.String(), Spec: policyToProto(p), Scope: &kookboxv1.ScopedPolicy_RoomDefault{RoomDefault: true}})
		}
	}
	for _, role := range slices.Sorted(maps.Keys(set.Roles)) {
		for _, perm := range rules.QuotaPermissions {
			if p, ok := set.Roles[role][perm]; ok {
				m.out.Policies = append(m.out.Policies, &kookboxv1.ScopedPolicy{Permission: perm.String(), Spec: policyToProto(p), Scope: &kookboxv1.ScopedPolicy_Role{Role: role.String()}})
			}
		}
	}
	for _, user := range slices.Sorted(maps.Keys(set.Members)) {
		for _, perm := range rules.QuotaPermissions {
			if p, ok := set.Members[user][perm]; ok {
				m.out.Policies = append(m.out.Policies, &kookboxv1.ScopedPolicy{Permission: perm.String(), Spec: policyToProto(p), Scope: &kookboxv1.ScopedPolicy_UserId{UserId: user}})
			}
		}
	}
	now := time.Now()
	m.out.TimeZone, m.out.NowLocal = r.zoneName(now), now.In(r.q.loc).Format(localLayout)
	if m.preview != "" {
		m.out.Preview = r.policyPreview(m.preview, now)
	}
	m.reply <- nil
}

func (r *Room) policyPreview(user string, now time.Time) *kookboxv1.PolicyPreview {
	out := &kookboxv1.PolicyPreview{}
	out.Window, _ = r.policyWindow(user, now)
	role, hasRole := r.cfg.Permissions.Role(user)
	if hasRole {
		out.Role = role.String()
	}
	for _, perm := range rules.QuotaPermissions {
		_, own := r.q.set.Members[user][perm]
		_, byRole := r.q.set.Roles[role][perm]
		switch {
		case !r.cfg.Permissions.Allows(user, perm):
			out.Sources = append(out.Sources, "")
		case own:
			out.Sources = append(out.Sources, "user")
		case hasRole && byRole:
			out.Sources = append(out.Sources, "role")
		default:
			out.Sources = append(out.Sources, "room")
		}
	}
	return out
}

// Zone loads a room's IANA time zone; empty or unloadable names fall back to the server's.
func Zone(name string, log *slog.Logger) *time.Location {
	if name == "" {
		return time.Local
	}
	loc, err := time.LoadLocation(name)
	if err != nil {
		log.Error("room time zone unavailable; using the server's", "zone", name, "err", err)
		return time.Local
	}
	return loc
}

func (r *Room) loadQuotas(ctx context.Context) error {
	set, err := r.cfg.Store.Policies(ctx, r.cfg.ID)
	if set.Room == nil {
		return err
	}
	if err != nil {
		r.log.Error("stored policy unreadable; it denies until replaced", "err", err)
	}
	now := time.Now()
	charges, err := r.cfg.Store.QuotaUses(ctx, r.cfg.ID, now.Add(-rules.MaxQuotaWindow))
	if err != nil {
		return err
	}
	if set.Roles == nil {
		set.Roles = map[rules.Role]map[rules.Permission]rules.Policy{}
	}
	if set.Members == nil {
		set.Members = map[string]map[rules.Permission]rules.Policy{}
	}
	r.q.set, r.q.loc = set, Zone(set.TimeZone, r.log)
	r.q.uses = map[quotaKey][]time.Time{}
	for _, c := range charges {
		k := quotaKey{c.UserID, c.Permission}
		r.q.uses[k] = append(r.q.uses[k], c.At)
	}
	r.prune(ctx, now)
	r.armPolicyTimer()
	return nil
}

func (r *Room) prune(ctx context.Context, now time.Time) {
	for k, uses := range r.q.uses {
		if uses = rules.PruneUses(uses, now); len(uses) == 0 {
			delete(r.q.uses, k)
		} else {
			r.q.uses[k] = uses
		}
	}
	if err := r.cfg.Store.PruneQuotaUses(ctx, r.cfg.ID, now.Add(-rules.MaxQuotaWindow)); err != nil {
		r.log.Warn("pruning quota uses", "err", err)
	}
	r.q.pruned = now
}

func (r *Room) policyFor(user string, perm rules.Permission) rules.Policy {
	var member, role, room *rules.Policy
	if p, ok := r.q.set.Members[user][perm]; ok {
		member = &p
	}
	if rl, ok := r.cfg.Permissions.Role(user); ok {
		if p, ok := r.q.set.Roles[rl][perm]; ok {
			role = &p
		}
	}
	if p, ok := r.q.set.Room[perm]; ok {
		room = &p
	}
	return rules.ResolvePolicy(member, role, room)
}

func (r *Room) window(user string, perm rules.Permission, now time.Time) rules.Window {
	return rules.Evaluate(r.policyFor(user, perm), r.q.loc, r.q.uses[quotaKey{user, perm}], now)
}

// quota checks a command against the user's policy; a Limited window must be charged if the command succeeds.
func (r *Room) quota(user string, perm rules.Permission, now time.Time) (rules.Window, *kookboxv1.Error) {
	w := r.window(user, perm, now)
	if w.Allowed {
		return w, nil
	}
	detail := quotaNoun(perm) + " are closed right now"
	if w.Limited {
		detail = "you have no " + quotaNoun(perm) + " left for now"
	}
	e := rpcError(kookboxv1.ErrorCode_ERROR_CODE_QUOTA, detail)
	e.RetryAtUnixMs = optionalMs(w.RetryAt)
	return w, e
}

func quotaNoun(perm rules.Permission) string {
	switch perm {
	case rules.RequestAlbum:
		return "album requests"
	case rules.Vote:
		return "votes"
	case rules.Skip:
		return "skips"
	}
	return "requests"
}

func charges(user string, perm rules.Permission, w rules.Window, now time.Time) []Charge {
	if !w.Limited {
		return nil
	}
	return []Charge{{UserID: user, Permission: perm, At: now}}
}

// chargeNow records a charge before an action that has no queue commit to carry it.
func (r *Room) chargeNow(ctx context.Context, user string, perm rules.Permission, w rules.Window, now time.Time) *kookboxv1.Error {
	cs := charges(user, perm, w, now)
	for _, c := range cs {
		if err := r.cfg.Store.Charge(ctx, r.cfg.ID, c); err != nil {
			r.log.Error("recording a quota use", "err", err)
			return rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
		}
	}
	r.charged(cs)
	return nil
}

func (r *Room) charged(cs []Charge) {
	for _, c := range cs {
		k := quotaKey{c.UserID, c.Permission}
		r.q.uses[k] = append(r.q.uses[k], c.At)
		r.pushWindows(c.UserID)
	}
	if len(cs) > 0 {
		r.armPolicyTimer()
	}
}

func optionalMs(t time.Time) *int64 {
	if t.IsZero() {
		return nil
	}
	ms := t.Add(time.Millisecond - 1).UnixMilli()
	return &ms
}

func (r *Room) policyWindow(user string, now time.Time) (pw *kookboxv1.PolicyWindow, due time.Time) {
	pw = &kookboxv1.PolicyWindow{}
	for _, perm := range rules.QuotaPermissions {
		if !r.cfg.Permissions.Allows(user, perm) {
			pw.Windows = append(pw.Windows, &kookboxv1.PermissionWindow{Permission: perm.String()})
			continue
		}
		w := r.window(user, perm, now)
		pw.Windows = append(pw.Windows, &kookboxv1.PermissionWindow{
			Permission:         perm.String(),
			Allowed:            w.Allowed,
			Limited:            w.Limited,
			Remaining:          uint32(w.Remaining),
			Limit:              uint32(w.Limit),
			WindowMinutes:      uint32(w.QuotaWindow / time.Minute),
			ResetsAtUnixMs:     optionalMs(w.ResetsAt),
			NextChangeAtUnixMs: optionalMs(w.NextChangeAt),
			RetryAtUnixMs:      optionalMs(w.RetryAt),
		})
		for _, t := range []time.Time{w.ResetsAt, w.NextChangeAt} {
			if !t.IsZero() && (due.IsZero() || t.Before(due)) {
				due = t
			}
		}
	}
	return pw, due
}

// sendWindow delivers a subscriber's windows if they asked for them and, unless forced, if they changed.
func (r *Room) sendWindow(sub gateway.Subscription, force bool, now time.Time) {
	if !sub.PolicyWindows() {
		return
	}
	pw, due := r.policyWindow(sub.Principal().UserID, now)
	if !force && proto.Equal(r.q.sent[sub], pw) {
		r.q.due[sub] = due
		return
	}
	ev := &kookboxv1.Event{RoomId: r.cfg.Slug, AtUnixMs: now.UnixMilli(), Body: &kookboxv1.Event_PolicyWindow{PolicyWindow: pw}}
	if !sub.Deliver(ev) {
		r.dropSub(sub)
		return
	}
	r.q.sent[sub], r.q.due[sub] = pw, due
}

// pushWindows sends changed windows to one user's subscribers, or everyone's for "".
func (r *Room) pushWindows(user string) {
	now := time.Now()
	for sub := range r.subs {
		if user == "" || sub.Principal().UserID == user {
			r.sendWindow(sub, false, now)
		}
	}
}

func (r *Room) refreshWindows() {
	now := time.Now()
	for sub := range r.subs {
		r.sendWindow(sub, true, now)
	}
	r.armPolicyTimer()
}

func (r *Room) dropSub(sub gateway.Subscription) {
	_, joined := r.subs[sub]
	delete(r.subs, sub)
	delete(r.q.sent, sub)
	delete(r.q.due, sub)
	if joined {
		r.disconnected(sub)
	}
}

func (r *Room) armPolicyTimer() {
	r.stopPolicyTimer()
	next := r.q.pruned.Add(pruneEvery)
	for _, t := range r.q.due {
		if !t.IsZero() && t.Before(next) {
			next = t
		}
	}
	gen := r.q.gen
	r.q.timer = time.AfterFunc(max(time.Until(next), 0), func() { r.mb.post(msgPolicyTick{gen}) })
}

func (r *Room) stopPolicyTimer() {
	r.q.gen++
	if r.q.timer != nil {
		r.q.timer.Stop()
		r.q.timer = nil
	}
}

func (r *Room) policyTick(ctx context.Context, m msgPolicyTick) {
	if m.gen != r.q.gen {
		return
	}
	if now := time.Now(); now.Sub(r.q.pruned) >= pruneEvery {
		r.prune(ctx, now)
	}
	r.pushWindows("")
	r.armPolicyTimer()
}

func (r *Room) memberChanged(ctx context.Context, m msgMemberChanged) {
	r.broadcastMemberChanged(m.user)
	pols, err := r.cfg.Store.MemberPolicies(ctx, r.cfg.ID, m.user)
	if err != nil && pols == nil {
		r.log.Error("reloading member policies", "user", m.user, "err", err)
		return
	}
	if err != nil {
		r.log.Error("stored member policy unreadable; it denies until replaced", "user", m.user, "err", err)
	}
	if len(pols) == 0 {
		delete(r.q.set.Members, m.user)
	} else {
		r.q.set.Members[m.user] = pols
	}
	r.pushWindows(m.user)
	r.armPolicyTimer()
}

func (r *Room) setPolicy(m msgSetPolicy) *kookboxv1.Error {
	if m.ctx.Err() != nil {
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
	}
	if e := r.still(m.by, rules.ManageRoom, policiesDenied); e != nil {
		return e
	}
	err := r.cfg.Store.SetPolicy(m.ctx, r.cfg.ID, m.scope, m.perm, m.policy)
	switch {
	case errors.Is(err, ErrNotMember):
		return invalidErr("that user isn't a member of this room")
	case err != nil:
		r.log.Error("saving a policy", "err", err)
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
	}
	set := &r.q.set
	switch {
	case m.scope.UserID != "":
		setPolicyIn(set.Members, m.scope.UserID, m.perm, m.policy)
	case m.scope.Role != 0:
		setPolicyIn(set.Roles, m.scope.Role, m.perm, m.policy)
	case m.policy == nil:
		delete(set.Room, m.perm)
	default:
		set.Room[m.perm] = *m.policy
	}
	r.pushWindows(m.scope.UserID)
	r.armPolicyTimer()
	return nil
}

func setPolicyIn[K comparable](m map[K]map[rules.Permission]rules.Policy, k K, perm rules.Permission, p *rules.Policy) {
	if p == nil {
		delete(m[k], perm)
		if len(m[k]) == 0 {
			delete(m, k)
		}
		return
	}
	putPolicy(m, k, perm, *p)
}

func (r *Room) setTimeZone(m msgSetTimeZone) *kookboxv1.Error {
	if m.ctx.Err() != nil {
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
	}
	if e := r.still(m.by, rules.ManageRoom, "you can't change this room's time zone"); e != nil {
		return e
	}
	if err := r.cfg.Store.SetTimeZone(m.ctx, r.cfg.ID, m.zone); err != nil {
		r.log.Error("saving the time zone", "err", err)
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
	}
	r.q.set.TimeZone, r.q.loc = m.zone, m.loc
	r.ov.changed = true
	r.pushWindows("")
	r.armPolicyTimer()
	return nil
}
