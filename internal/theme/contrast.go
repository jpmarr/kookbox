package theme

import (
	"errors"
	"fmt"
	"math"
	"slices"
	"strconv"
	"strings"
	"time"
)

// Layer is a colour token painted at an opacity on top of what is beneath it.
type Layer struct {
	Key   string  `json:"key"`
	Alpha float64 `json:"alpha"`
	Mix   *Mix    `json:"mix,omitempty"`
}

// Mix tints a layer's colour toward another token by T before it is painted.
type Mix struct {
	Key string  `json:"key"`
	T   float64 `json:"t"`
}

func (l Layer) resolve(t Tokens) ColorLayer {
	c := ColorLayer{Color: t[l.Key].Str, Alpha: l.Alpha}
	if l.Mix != nil {
		c.Mix = &ColorMix{t[l.Mix.Key].Str, l.Mix.T}
	}
	return c
}

// ContrastPair is text or a UI part (Fg) over Layers painted on the opaque Base, needing at least Min : 1.
type ContrastPair struct {
	Label  string  `json:"label"`
	Fg     Layer   `json:"fg"`
	Layers []Layer `json:"layers,omitempty"`
	Base   string  `json:"base"`
	Min    float64 `json:"min"`
}

func (p ContrastPair) validate(s *Schema) error {
	if p.Label == "" {
		return errors.New("needs a label")
	}
	if p.Min < 1 || p.Min > 21 {
		return errors.New("min must be between 1 and 21")
	}
	layers := append([]Layer{p.Fg, {Key: p.Base, Alpha: 1}}, p.Layers...)
	for _, l := range layers {
		if sp, ok := s.Specs[l.Key]; !ok || sp.Type != Color {
			return fmt.Errorf("%s is not a colour token", l.Key)
		}
		if l.Alpha <= 0 || l.Alpha > 1 {
			return fmt.Errorf("%s: alpha must be in (0, 1]", l.Key)
		}
		if l.Mix == nil {
			continue
		}
		if sp, ok := s.Specs[l.Mix.Key]; !ok || sp.Type != Color {
			return fmt.Errorf("%s: mix %s is not a colour token", l.Key, l.Mix.Key)
		}
		if l.Mix.T < 0 || l.Mix.T > 1 {
			return fmt.Errorf("%s: mix t must be in [0, 1]", l.Key)
		}
	}
	return nil
}

type rgb [3]float64

// ColorLayer is a #AARRGGBB colour, optionally tinted by Mix, painted at an extra opacity.
type ColorLayer struct {
	Color string
	Alpha float64
	Mix   *ColorMix
}

// ColorMix lerps a colour toward Color by T, channel by channel including alpha.
type ColorMix struct {
	Color string
	T     float64
}

func parseARGB(s string) (a float64, c rgb) {
	v, _ := strconv.ParseUint(strings.TrimPrefix(s, "#"), 16, 32)
	return float64(v>>24&0xff) / 255, rgb{float64(v>>16&0xff) / 255, float64(v>>8&0xff) / 255, float64(v&0xff) / 255}
}

func (l ColorLayer) over(under rgb) rgb {
	a, c := parseARGB(l.Color)
	if l.Mix != nil {
		ma, mc := parseARGB(l.Mix.Color)
		f := l.Mix.T
		a += (ma - a) * f
		for i := range c {
			c[i] += (mc[i] - c[i]) * f
		}
	}
	a *= l.Alpha
	return rgb{c[0]*a + under[0]*(1-a), c[1]*a + under[1]*(1-a), c[2]*a + under[2]*(1-a)}
}

func luminance(c rgb) float64 {
	lin := func(v float64) float64 {
		if v <= 0.04045 {
			return v / 12.92
		}
		return math.Pow((v+0.055)/1.055, 2.4)
	}
	return 0.2126*lin(c[0]) + 0.7152*lin(c[1]) + 0.0722*lin(c[2])
}

// CompositeRatio is the WCAG 2 contrast of fg over layers painted back to front on base. A translucent base may be
// shown opaque or over anything, so it is judged at the worst of opaque, over black and over white.
func CompositeRatio(base string, layers []ColorLayer, fg ColorLayer) float64 {
	alpha, opaque := parseARGB(base)
	worst := math.Inf(1)
	for _, under := range []rgb{opaque, ColorLayer{Color: base, Alpha: 1}.over(rgb{}), ColorLayer{Color: base, Alpha: 1}.over(rgb{1, 1, 1})} {
		for _, l := range layers {
			under = l.over(under)
		}
		a, b := luminance(fg.over(under)), luminance(under)
		worst = min(worst, (max(a, b)+0.05)/(min(a, b)+0.05))
		if alpha == 1 {
			break
		}
	}
	return worst
}

// Ratio is the pair's contrast under t, which must hold every key the pair names.
func (p ContrastPair) Ratio(t Tokens) float64 {
	layers := make([]ColorLayer, len(p.Layers))
	for i, l := range p.Layers {
		layers[i] = l.resolve(t)
	}
	return CompositeRatio(t[p.Base].Str, layers, p.Fg.resolve(t))
}

// Failure is a pair below its minimum.
type Failure struct {
	Label      string
	Ratio, Min float64
}

// FormatRatio truncates to two decimals so a failing ratio never displays as passing.
func FormatRatio(r float64) string { return fmt.Sprintf("%.2f", math.Floor(r*100)/100) }

func (f Failure) String() string {
	return fmt.Sprintf("%s is %s:1, needs %s", f.Label, FormatRatio(f.Ratio), strconv.FormatFloat(f.Min, 'f', -1, 64))
}

// Check returns the skin's pairs that fail under the complete token set t.
func (s *Schema) Check(t Tokens) []Failure {
	var out []Failure
	for _, p := range s.Contrast {
		if r := p.Ratio(t); r < p.Min {
			out = append(out, Failure{p.Label, r, p.Min})
		}
	}
	return out
}

// Violation is a contrast failure while Events are active; none means the room theme alone.
type Violation struct {
	Events []string
	Failure
}

func (v Violation) String() string {
	who := "room"
	if len(v.Events) > 0 {
		who = strings.Join(v.Events, "+")
	}
	return who + ": " + v.Failure.String()
}

const (
	sweepHorizon = 367 * 24 * time.Hour
	maxSweep     = 4096
)

func eventIDs(events []Event) []string {
	out := make([]string, len(events))
	for i, e := range byPriority(events) {
		out[len(events)-1-i] = e.ID
	}
	return out
}

// ReachableSets lists each distinct set of enabled events active together from now until a year after the last one-off ends.
func ReachableSets(events []Event, now time.Time, loc *time.Location) [][]Event {
	last := now
	for _, e := range events {
		if e.Enabled && e.Schedule.Yearly == nil && e.Schedule.Until.After(last) {
			last = e.Schedule.Until
		}
	}
	end := last.Add(sweepHorizon)
	seen := map[string]bool{}
	var out [][]Event
	for t, i := now, 0; i < maxSweep; i++ {
		active, next := ActiveSet(events, t, loc)
		if key := strings.Join(eventIDs(active), "+"); !seen[key] {
			seen[key] = true
			out = append(out, active)
		}
		if next.IsZero() || next.After(end) {
			break
		}
		t = next
	}
	return out
}

// Violations checks the room theme under every reachable set of events.
func Violations(s *Schema, room Tokens, events []Event, now time.Time, loc *time.Location) []Violation {
	var out []Violation
	for _, set := range ReachableSets(events, now, loc) {
		for _, f := range s.Check(s.Merge(room, set)) {
			out = append(out, Violation{eventIDs(set), f})
		}
	}
	return out
}

// Regressions are the violations in after that no violation before excuses: one on the same pair, from a subset of
// the same events, at least as bad.
func Regressions(before, after []Violation) []Violation {
	var out []Violation
	for _, v := range after {
		if !slices.ContainsFunc(before, func(b Violation) bool {
			return b.Label == v.Label && b.Ratio <= v.Ratio+1e-9 && subset(b.Events, v.Events)
		}) {
			out = append(out, v)
		}
	}
	return out
}

func subset(a, b []string) bool {
	for _, id := range a {
		if !slices.Contains(b, id) {
			return false
		}
	}
	return true
}

// ViolationErrors renders violations one per line, sorted.
func ViolationErrors(vs []Violation) string {
	errs := make([]FieldError, len(vs))
	for i, v := range vs {
		errs[i] = FieldError{Message: v.String()}
	}
	return Errors(errs)
}
