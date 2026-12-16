package rules

import (
	"encoding/json"
	"errors"
	"fmt"
	"math/bits"
	"strconv"
	"strings"
	"time"
)

// Policy limits when, and how often, a user may use one permission.
type Policy struct {
	Rules []Rule
}

// Rule applies on Days between From and To; the most specific matching rule wins.
type Rule struct {
	Days Weekdays
	// From and To are minutes since local midnight; To <= From runs past midnight.
	From, To int
	Effect   Effect
	Quota    *Quota
}

// Quota allows Count uses in any sliding Window.
type Quota struct {
	Count  int
	Window time.Duration
}

// Effect is whether a rule allows or denies.
type Effect int

// Effects.
const (
	Allow Effect = iota
	Deny
)

// Weekdays is a set of days, one bit per time.Weekday.
type Weekdays uint8

// Day sets.
const (
	AllDays  Weekdays = 1<<7 - 1
	Weekend  Weekdays = 1<<time.Saturday | 1<<time.Sunday
	Workdays          = AllDays &^ Weekend
)

// Policy limits.
const (
	MaxRules       = 32
	MaxQuotaCount  = 1000
	MaxQuotaWindow = 24 * time.Hour
	dayMinutes     = 24 * 60
)

// QuotaPermissions are the permissions a policy can limit.
var QuotaPermissions = []Permission{RequestTrack, RequestAlbum, Vote, Skip}

// IsQuotaPermission reports whether policies can limit p.
func IsQuotaPermission(p Permission) bool {
	for _, q := range QuotaPermissions {
		if q == p {
			return true
		}
	}
	return false
}

// AllowAlways is the policy that never limits.
func AllowAlways() Policy { return Policy{Rules: []Rule{{Days: AllDays, To: dayMinutes}}} }

// DaysOf returns the set holding ds.
func DaysOf(ds ...time.Weekday) Weekdays {
	var w Weekdays
	for _, d := range ds {
		w |= 1 << d
	}
	return w
}

// Has reports whether d is in w.
func (w Weekdays) Has(d time.Weekday) bool { return w&(1<<d) != 0 }

func (w Weekdays) count() int { return bits.OnesCount8(uint8(w)) }

// category ranks a day set as the ADR does: a single day, then any other set, then weekdays or weekend, then every day.
func (w Weekdays) category() int {
	switch {
	case w.count() == 1:
		return 0
	case w == AllDays:
		return 3
	case w == Workdays || w == Weekend:
		return 2
	}
	return 1
}

func (r Rule) width() int {
	if w := (r.To - r.From + dayMinutes) % dayMinutes; w > 0 {
		return w
	}
	return dayMinutes
}

func (r Rule) overnight() bool { return r.To <= r.From }

// moreSpecific reports whether rule a beats rule b; earlier rules win ties.
func moreSpecific(a, b Rule) bool {
	if ca, cb := a.Days.category(), b.Days.category(); ca != cb {
		return ca < cb
	}
	if na, nb := a.Days.count(), b.Days.count(); na != nb {
		return na < nb
	}
	return a.width() < b.width()
}

// Normalize fills defaults: no days means every day, and an end of 00:00 means midnight.
func (p Policy) Normalize() Policy {
	out := Policy{Rules: make([]Rule, len(p.Rules))}
	for i, r := range p.Rules {
		if r.Days == 0 {
			r.Days = AllDays
		}
		if r.To == 0 && r.From > 0 {
			r.To = dayMinutes
		}
		if r.From == 0 && r.To == 0 {
			r.To = dayMinutes
		}
		out.Rules[i] = r
	}
	return out
}

// Validate reports the first problem with p.
func (p Policy) Validate() error {
	switch {
	case len(p.Rules) == 0:
		return errors.New("a policy needs at least one rule")
	case len(p.Rules) > MaxRules:
		return fmt.Errorf("a policy can have at most %d rules", MaxRules)
	}
	for i, r := range p.Rules {
		if err := r.validate(); err != nil {
			return fmt.Errorf("rule %d: %w", i+1, err)
		}
	}
	return nil
}

func (r Rule) validate() error {
	switch {
	case r.Days&^AllDays != 0:
		return errors.New("unknown day")
	case r.From < 0 || r.From >= dayMinutes:
		return errors.New("the start must be from 00:00 to 23:59")
	case r.To < 0 || r.To > dayMinutes:
		return errors.New("the end must be from 00:00 to 24:00")
	case r.Effect != Allow && r.Effect != Deny:
		return errors.New("unknown effect")
	case r.Quota == nil:
		return nil
	case r.Effect == Deny:
		return errors.New("only an allow rule can have a quota")
	case r.Quota.Count < 1 || r.Quota.Count > MaxQuotaCount:
		return fmt.Errorf("the quota must allow from 1 to %d uses", MaxQuotaCount)
	case r.Quota.Window < time.Minute || r.Quota.Window > MaxQuotaWindow || r.Quota.Window%time.Minute != 0:
		return errors.New("the quota window must be whole minutes, from 1 minute to 24 hours")
	}
	return nil
}

var dayNames = [...]string{"sun", "mon", "tue", "wed", "thu", "fri", "sat"}

func parseDay(s string) (time.Weekday, bool) {
	s = strings.ToLower(strings.TrimSpace(s))
	for d, n := range dayNames {
		if s == n || strings.EqualFold(time.Weekday(d).String(), s) {
			return time.Weekday(d), true
		}
	}
	return 0, false
}

func formatMinute(m int) string { return fmt.Sprintf("%02d:%02d", m/60, m%60) }

func parseMinute(s string) (int, bool) {
	h, m, ok := strings.Cut(strings.TrimSpace(s), ":")
	if !ok || len(m) != 2 || len(h) < 1 || len(h) > 2 {
		return 0, false
	}
	hh, err1 := strconv.Atoi(h)
	mm, err2 := strconv.Atoi(m)
	if err1 != nil || err2 != nil || mm < 0 || mm > 59 || hh < 0 || hh > 24 || (hh == 24 && mm != 0) {
		return 0, false
	}
	return hh*60 + mm, true
}

type jsonQuota struct {
	Count         int `json:"count"`
	WindowMinutes int `json:"windowMinutes"`
}

type jsonRule struct {
	Days   []string   `json:"days,omitempty"`
	From   string     `json:"from,omitempty"`
	To     string     `json:"to,omitempty"`
	Effect string     `json:"effect"`
	Quota  *jsonQuota `json:"quota,omitempty"`
}

type jsonPolicy struct {
	Rules []jsonRule `json:"rules"`
}

// MarshalJSON implements json.Marshaler.
func (p Policy) MarshalJSON() ([]byte, error) {
	n := p.Normalize()
	out := jsonPolicy{Rules: make([]jsonRule, len(n.Rules))}
	for i, r := range n.Rules {
		jr := jsonRule{Effect: "allow"}
		if r.Effect == Deny {
			jr.Effect = "deny"
		}
		if r.Days != AllDays {
			for d := time.Sunday; d <= time.Saturday; d++ {
				if r.Days.Has(d) {
					jr.Days = append(jr.Days, dayNames[d])
				}
			}
		}
		if r.From != 0 || r.To != dayMinutes {
			jr.From, jr.To = formatMinute(r.From), formatMinute(r.To)
		}
		if r.Quota != nil {
			jr.Quota = &jsonQuota{Count: r.Quota.Count, WindowMinutes: int(r.Quota.Window / time.Minute)}
		}
		out.Rules[i] = jr
	}
	return json.Marshal(out)
}

// UnmarshalJSON implements json.Unmarshaler; the result is validated.
func (p *Policy) UnmarshalJSON(b []byte) error {
	var in jsonPolicy
	if err := json.Unmarshal(b, &in); err != nil {
		return err
	}
	out := Policy{Rules: make([]Rule, len(in.Rules))}
	for i, jr := range in.Rules {
		r, err := jr.rule()
		if err != nil {
			return fmt.Errorf("rule %d: %w", i+1, err)
		}
		out.Rules[i] = r
	}
	out = out.Normalize()
	if err := out.Validate(); err != nil {
		return err
	}
	*p = out
	return nil
}

func (jr jsonRule) rule() (Rule, error) {
	var r Rule
	for _, s := range jr.Days {
		d, ok := parseDay(s)
		if !ok {
			return r, fmt.Errorf("unknown day %q", s)
		}
		r.Days |= 1 << d
	}
	if (jr.From == "") != (jr.To == "") {
		return r, errors.New("give both a start and an end, or neither")
	}
	if jr.From != "" {
		var ok1, ok2 bool
		r.From, ok1 = parseMinute(jr.From)
		r.To, ok2 = parseMinute(jr.To)
		if !ok1 || !ok2 || r.From == dayMinutes {
			return r, errors.New("times are hh:mm")
		}
	}
	switch jr.Effect {
	case "allow":
	case "deny":
		r.Effect = Deny
	default:
		return r, fmt.Errorf("unknown effect %q", jr.Effect)
	}
	if jr.Quota != nil {
		var err error
		if r.Quota, err = quotaOf(jr.Quota.Count, jr.Quota.WindowMinutes); err != nil {
			return r, err
		}
	}
	return r, nil
}

func quotaOf(count, minutes int) (*Quota, error) {
	if minutes < 1 || minutes > int(MaxQuotaWindow/time.Minute) {
		return nil, fmt.Errorf("a quota window runs from 1 to %d minutes", MaxQuotaWindow/time.Minute)
	}
	return &Quota{Count: count, Window: time.Duration(minutes) * time.Minute}, nil
}
