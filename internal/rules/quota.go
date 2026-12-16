package rules

import (
	"slices"
	"time"
)

// Window is what a policy allows one user at one instant. Zero times are absent.
type Window struct {
	// Allowed is whether a use now succeeds; Limited whether it is charged against a quota.
	Allowed, Limited bool
	Remaining, Limit int
	QuotaWindow      time.Duration
	// ResetsAt is when Remaining next rises.
	ResetsAt time.Time
	// NextChangeAt is when the governing rule next changes.
	NextChangeAt time.Time
	// RetryAt is the first instant a use would be allowed, when it isn't now.
	RetryAt time.Time
}

const horizonDays = 15

// ResolvePolicy picks the most specific policy present: membership, then role, then room. None denies.
func ResolvePolicy(member, role, room *Policy) Policy {
	for _, p := range []*Policy{member, role, room} {
		if p != nil {
			return *p
		}
	}
	return Policy{}
}

// PruneUses drops uses too old to count against any quota.
func PruneUses(uses []time.Time, now time.Time) []time.Time {
	cut := now.Add(-MaxQuotaWindow)
	return slices.DeleteFunc(uses, func(u time.Time) bool { return !u.After(cut) })
}

// Evaluate applies p at now in loc, given the user's charged uses.
func Evaluate(p Policy, loc *time.Location, uses []time.Time, now time.Time) Window {
	s := newSchedule(p.Normalize(), loc, now)
	uses = slices.Clone(uses)
	slices.SortFunc(uses, time.Time.Compare)
	w := s.window(now, uses)
	bs := s.boundaries(now)
	cur := s.winner(now)
	for _, b := range bs {
		if s.winner(b) != cur {
			w.NextChangeAt = b
			break
		}
	}
	if !w.Allowed {
		w.RetryAt = s.retryAt(now, uses, bs)
	}
	return w
}

type span struct {
	start, end time.Time
	rule       int
}

type schedule struct {
	p       Policy
	spans   []span
	horizon time.Time
}

func newSchedule(p Policy, loc *time.Location, now time.Time) schedule {
	today := dateIn(now, loc)
	s := schedule{p: p, horizon: today.add(horizonDays).at(0, loc)}
	for i := -1; i <= horizonDays; i++ {
		day := today.add(i)
		for ri, r := range p.Rules {
			if !r.Days.Has(day.weekday()) {
				continue
			}
			end := day
			if r.overnight() {
				end = day.add(1)
			}
			sp := span{start: day.at(r.From, loc), end: end.at(r.To, loc), rule: ri}
			if sp.end.After(sp.start) {
				s.spans = append(s.spans, sp)
			}
		}
	}
	return s
}

func (s schedule) beats(a, b int) bool {
	ra, rb := s.p.Rules[a], s.p.Rules[b]
	if moreSpecific(ra, rb) {
		return true
	}
	return !moreSpecific(rb, ra) && a < b
}

func (s schedule) winner(t time.Time) int {
	best := -1
	for _, sp := range s.spans {
		if !t.Before(sp.start) && t.Before(sp.end) && (best < 0 || s.beats(sp.rule, best)) {
			best = sp.rule
		}
	}
	return best
}

func (s schedule) boundaries(after time.Time) []time.Time {
	var out []time.Time
	for _, sp := range s.spans {
		for _, b := range []time.Time{sp.start, sp.end} {
			if b.After(after) && b.Before(s.horizon) {
				out = append(out, b)
			}
		}
	}
	slices.SortFunc(out, time.Time.Compare)
	return slices.CompactFunc(out, time.Time.Equal)
}

func (s schedule) window(t time.Time, uses []time.Time) Window {
	ri := s.winner(t)
	if ri < 0 || s.p.Rules[ri].Effect == Deny {
		return Window{}
	}
	q := s.p.Rules[ri].Quota
	if q == nil {
		return Window{Allowed: true}
	}
	counted := countedUses(uses, t, q.Window)
	w := Window{Limited: true, Remaining: max(0, q.Count-len(counted)), Limit: q.Count, QuotaWindow: q.Window}
	w.Allowed = w.Remaining > 0
	if len(counted) > 0 {
		w.ResetsAt = counted[0].Add(q.Window)
	}
	return w
}

// countedUses returns the sorted uses in (t-window, t].
func countedUses(uses []time.Time, t time.Time, window time.Duration) []time.Time {
	from := t.Add(-window)
	i, _ := slices.BinarySearchFunc(uses, from, func(u, f time.Time) int {
		if u.After(f) {
			return 1
		}
		return -1
	})
	j, _ := slices.BinarySearchFunc(uses, t, func(u, f time.Time) int {
		if u.After(f) {
			return 1
		}
		return -1
	})
	return uses[i:j]
}

func (s schedule) retryAt(now time.Time, uses []time.Time, bs []time.Time) time.Time {
	cands := slices.Clone(bs)
	seen := map[time.Duration]bool{}
	for _, r := range s.p.Rules {
		if r.Quota == nil || seen[r.Quota.Window] {
			continue
		}
		seen[r.Quota.Window] = true
		for _, u := range uses {
			if c := u.Add(r.Quota.Window); c.After(now) && c.Before(s.horizon) {
				cands = append(cands, c)
			}
		}
	}
	slices.SortFunc(cands, time.Time.Compare)
	for _, c := range slices.CompactFunc(cands, time.Time.Equal) {
		if s.window(c, uses).Allowed {
			return c
		}
	}
	return time.Time{}
}
