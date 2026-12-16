package rules

import (
	"errors"
	"fmt"
	"strconv"
	"strings"
	"time"
)

// ParseLegacy parses the legacy policy syntax: rules of "days;hh:mm-hh:mm;allow|disallow[,count,windowMinutes]"
// joined by "|". As in legacy, an end time includes its whole minute.
func ParseLegacy(s string) (Policy, error) {
	if strings.TrimSpace(s) == "" {
		return Policy{}, errors.New("empty policy")
	}
	var p Policy
	for i, spec := range strings.Split(s, "|") {
		r, err := parseLegacyRule(spec)
		if err != nil {
			return Policy{}, fmt.Errorf("rule %d: %w", i+1, err)
		}
		p.Rules = append(p.Rules, r)
	}
	p = p.Normalize()
	return p, p.Validate()
}

func parseLegacyRule(spec string) (Rule, error) {
	parts := strings.Split(spec, ";")
	if len(parts) != 3 {
		return Rule{}, errors.New("want days;times;effect")
	}
	var r Rule
	var err error
	if r.Days, err = parseLegacyDays(parts[0]); err != nil {
		return r, err
	}
	if r.From, r.To, err = parseLegacyTimes(parts[1]); err != nil {
		return r, err
	}
	r.Effect, r.Quota, err = parseLegacyEffect(parts[2])
	return r, err
}

func parseLegacyDays(s string) (Weekdays, error) {
	s = strings.TrimSpace(s)
	switch strings.ToLower(s) {
	case "":
		return AllDays, nil
	case "weekday", "weekdays":
		return Workdays, nil
	case "weekend", "weekends":
		return Weekend, nil
	}
	if from, to, ok := strings.Cut(s, "-"); ok {
		a, ok1 := parseDay(from)
		b, ok2 := parseDay(to)
		if !ok1 || !ok2 {
			return 0, fmt.Errorf("bad day range %q", s)
		}
		var w Weekdays
		for d := a; ; d = (d + 1) % 7 {
			w |= 1 << d
			if d == b {
				return w, nil
			}
		}
	}
	var w Weekdays
	for _, f := range strings.Split(s, ",") {
		d, ok := parseDay(f)
		if !ok {
			return 0, fmt.Errorf("unknown day %q", f)
		}
		w |= 1 << d
	}
	return w, nil
}

func parseLegacyTimes(s string) (from, to int, err error) {
	s = strings.TrimSpace(s)
	if s == "" {
		return 0, dayMinutes, nil
	}
	a, b, ok := strings.Cut(s, "-")
	from, ok1 := parseMinute(a)
	to, ok2 := parseMinute(b)
	if !ok || !ok1 || !ok2 || from == dayMinutes {
		return 0, 0, fmt.Errorf("bad times %q", s)
	}
	if to < dayMinutes {
		to++
	}
	return from, to, nil
}

func parseLegacyEffect(s string) (Effect, *Quota, error) {
	fields := strings.Split(strings.TrimSpace(s), ",")
	var e Effect
	switch strings.ToLower(strings.TrimSpace(fields[0])) {
	case "allow", "allowed":
	case "disallow", "deny":
		e = Deny
	default:
		return 0, nil, fmt.Errorf("unknown effect %q", fields[0])
	}
	switch len(fields) {
	case 1:
		return e, nil, nil
	case 3:
		n, err1 := strconv.Atoi(strings.TrimSpace(fields[1]))
		m, err2 := strconv.Atoi(strings.TrimSpace(fields[2]))
		if err1 != nil || err2 != nil {
			return 0, nil, fmt.Errorf("bad quota %q", s)
		}
		return e, &Quota{Count: n, Window: time.Duration(m) * time.Minute}, nil
	}
	return 0, nil, fmt.Errorf("want effect or effect,count,windowMinutes, got %q", s)
}

// Legacy formats p in the legacy syntax.
func (p Policy) Legacy() string {
	var specs []string
	for _, r := range p.Normalize().Rules {
		specs = append(specs, r.Days.legacy()+";"+r.legacyTimes()+";"+r.legacyEffect())
	}
	return strings.Join(specs, "|")
}

func (w Weekdays) legacy() string {
	switch w {
	case AllDays:
		return ""
	case Workdays:
		return "Mon-Fri"
	}
	var names []string
	for d := time.Sunday; d <= time.Saturday; d++ {
		if w.Has(d) {
			names = append(names, d.String()[:3])
		}
	}
	return strings.Join(names, ",")
}

func (r Rule) legacyTimes() string {
	if r.From == 0 && r.To == dayMinutes {
		return ""
	}
	return formatMinute(r.From) + "-" + formatMinute((r.To+dayMinutes-1)%dayMinutes)
}

func (r Rule) legacyEffect() string {
	s := "allow"
	if r.Effect == Deny {
		s = "disallow"
	}
	if r.Quota != nil {
		s += fmt.Sprintf(",%d,%d", r.Quota.Count, r.Quota.Window/time.Minute)
	}
	return s
}
