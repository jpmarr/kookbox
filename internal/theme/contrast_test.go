package theme

import (
	"encoding/json"
	"math"
	"os"
	"slices"
	"strings"
	"testing"
	"time"
)

type caseLayer struct {
	Color string  `json:"color"`
	Alpha float64 `json:"alpha"`
	Mix   *struct {
		Color string  `json:"color"`
		T     float64 `json:"t"`
	} `json:"mix"`
}

func (l caseLayer) layer() ColorLayer {
	c := ColorLayer{Color: l.Color, Alpha: l.Alpha}
	if l.Mix != nil {
		c.Mix = &ColorMix{l.Mix.Color, l.Mix.T}
	}
	return c
}

type contrastCase struct {
	Name   string      `json:"name"`
	Base   string      `json:"base"`
	Layers []caseLayer `json:"layers"`
	Fg     caseLayer   `json:"fg"`
	Ratio  float64     `json:"ratio"`
}

func TestContrastSharedCases(t *testing.T) {
	b, err := os.ReadFile("../../testdata/theme/contrast_cases.json")
	if err != nil {
		t.Fatal(err)
	}
	var cases []contrastCase
	if err := json.Unmarshal(b, &cases); err != nil {
		t.Fatal(err)
	}
	for _, c := range cases {
		layers := make([]ColorLayer, len(c.Layers))
		for i, l := range c.Layers {
			layers[i] = l.layer()
		}
		if got := CompositeRatio(c.Base, layers, c.Fg.layer()); math.Abs(got-c.Ratio) > 1e-4 {
			t.Errorf("%s: %f, want %f", c.Name, got, c.Ratio)
		}
	}
}

func TestFormatRatioNeverRoundsUpToAPass(t *testing.T) {
	if got := FormatRatio(4.4999); got != "4.49" {
		t.Fatalf("got %s", got)
	}
}

func TestBuiltinDefaultsPassTheirPairs(t *testing.T) {
	for _, id := range []string{"neo-gel", "minimal"} {
		s, _ := catalog(t).Skin(id)
		if len(s.Contrast) == 0 {
			t.Fatalf("%s declares no contrast pairs", id)
		}
		if f := s.Check(s.Defaults); len(f) > 0 {
			t.Fatalf("%s defaults fail %v", id, f)
		}
	}
}

func TestContrastPairsAreValidated(t *testing.T) {
	base := `{"id":"x","specs":[` + coreSpecs() + `],"defaults":` + coreDefaults() + `,"contrast":%s}`
	for name, tc := range map[string]struct{ pairs, want string }{
		"unknown key":  {`[{"label":"a","fg":{"key":"color.nope","alpha":1},"base":"color.background","min":4.5}]`, "not a colour"},
		"not a colour": {`[{"label":"a","fg":{"key":"radius.tile","alpha":1},"base":"color.background","min":4.5}]`, "not a colour"},
		"zero alpha":   {`[{"label":"a","fg":{"key":"color.onSurface","alpha":0},"base":"color.background","min":4.5}]`, "alpha"},
		"bad min":      {`[{"label":"a","fg":{"key":"color.onSurface","alpha":1},"base":"color.background","min":30}]`, "min"},
		"duplicate": {`[{"label":"a","fg":{"key":"color.onSurface","alpha":1},"base":"color.background","min":1},` +
			`{"label":"a","fg":{"key":"color.onSurface","alpha":1},"base":"color.background","min":1}]`, "duplicate"},
		"defaults fail": {`[{"label":"a","fg":{"key":"color.onSurface","alpha":1},"base":"color.surface","min":4.5}]`, "defaults fail"},
		"mix not a colour": {`[{"label":"a","fg":{"key":"color.onSurface","alpha":1,"mix":{"key":"radius.tile","t":0.3}},` +
			`"base":"color.background","min":4.5}]`, "mix radius.tile is not a colour"},
		"mix out of range": {`[{"label":"a","fg":{"key":"color.onSurface","alpha":1,"mix":{"key":"color.background","t":2}},` +
			`"base":"color.background","min":4.5}]`, "mix t"},
		"tint is judged": {`[{"label":"a","fg":{"key":"color.onSurface","alpha":1,"mix":{"key":"color.background","t":1}},` +
			`"base":"color.background","min":4.5}]`, "defaults fail"},
	} {
		_, err := parseSchema([]byte(strings.Replace(base, "%s", tc.pairs, 1)))
		if err == nil || !strings.Contains(err.Error(), tc.want) {
			t.Errorf("%s: %v, want %q", name, err, tc.want)
		}
	}
}

func coreSpecs() string {
	parts := make([]string, len(coreKeys))
	for i, k := range coreKeys {
		switch {
		case k == "brightness":
			parts[i] = `{"key":"brightness","type":"choice","choices":["dark"]}`
		case strings.HasPrefix(k, "color."):
			parts[i] = `{"key":"` + k + `","type":"color"}`
		default:
			parts[i] = `{"key":"` + k + `","type":"number","min":0,"max":48}`
		}
	}
	return strings.Join(parts, ",")
}

// coreDefaults paints everything white except a black background, so onSurface on surface fails.
func coreDefaults() string {
	m := map[string]any{}
	for _, k := range coreKeys {
		switch {
		case k == "brightness":
			m[k] = "dark"
		case k == "color.background":
			m[k] = "#000000"
		case strings.HasPrefix(k, "color."):
			m[k] = "#FFFFFF"
		default:
			m[k] = 1.0
		}
	}
	b, _ := json.Marshal(m)
	return string(b)
}

func balloonEvent(id string, prio int, from, until time.Time, patch Tokens) Event {
	return Event{ID: id, Priority: prio, Enabled: true, Patch: patch, Schedule: Schedule{From: from, Until: until}}
}

func color(hex string) Value { return Value{Type: Color, Str: hex} }

func TestOverlappingEventsThatPassAloneCanFailTogether(t *testing.T) {
	s, _ := catalog(t).Skin("neo-gel")
	now := time.Date(2026, 12, 1, 12, 0, 0, 0, time.UTC)
	grey := balloonEvent("grey", 1, now.Add(time.Hour), now.Add(3*time.Hour), Tokens{"color.balloon": color("#FFAAAAAA")})
	dark := balloonEvent("dark", 2, now.Add(2*time.Hour), now.Add(4*time.Hour), Tokens{"color.onBalloon": color("#FF555555")})
	for _, alone := range []Event{grey, dark} {
		if v := Violations(s, Tokens{}, []Event{alone}, now, time.UTC); len(v) > 0 {
			t.Fatalf("%s alone: %v", alone.ID, v)
		}
	}
	v := Violations(s, Tokens{}, []Event{grey, dark}, now, time.UTC)
	if len(v) != 1 || !slices.Equal(v[0].Events, []string{"dark", "grey"}) || v[0].Label != "Dedications" {
		t.Fatalf("together: %v", v)
	}
	if got := v[0].String(); !strings.HasPrefix(got, "dark+grey: Dedications is 3.") {
		t.Fatalf("message %q", got)
	}
}

func TestReachableSetsSweepYearlyWindowsAndFutureOneOffs(t *testing.T) {
	now := time.Date(2026, 6, 1, 0, 0, 0, 0, time.UTC)
	xmas := Event{ID: "xmas", Enabled: true, Schedule: Schedule{Yearly: &Window{MonthDay{12, 1}, MonthDay{1, 6}}}}
	party := balloonEvent("party", 5, now.AddDate(0, 6, 15), now.AddDate(0, 6, 16), nil)
	later := balloonEvent("later", 0, now.AddDate(2, 0, 0), now.AddDate(2, 0, 1), nil)
	off := Event{ID: "off", Schedule: Schedule{Yearly: &Window{MonthDay{1, 1}, MonthDay{12, 31}}}}
	var keys []string
	for _, set := range ReachableSets([]Event{xmas, party, later, off}, now, time.UTC) {
		keys = append(keys, strings.Join(eventIDs(set), "+"))
	}
	slices.Sort(keys)
	if want := []string{"", "later", "party+xmas", "xmas"}; !slices.Equal(keys, want) {
		t.Fatalf("sets %q, want %q", keys, want)
	}
}

func TestRegressionsAllowExistingFailuresButNotWorseOnes(t *testing.T) {
	v := func(label string, r float64) Violation { return Violation{Failure: Failure{label, r, 4.5}} }
	before := []Violation{v("Dedications", 2)}
	if r := Regressions(before, []Violation{v("Dedications", 2)}); len(r) != 0 {
		t.Fatalf("unchanged failure rejected: %v", r)
	}
	if r := Regressions(before, []Violation{v("Dedications", 3)}); len(r) != 0 {
		t.Fatalf("improvement rejected: %v", r)
	}
	if r := Regressions(before, []Violation{v("Dedications", 1.5)}); len(r) != 1 {
		t.Fatalf("worse failure allowed")
	}
	if r := Regressions(before, []Violation{v("Buttons", 4)}); len(r) != 1 {
		t.Fatalf("new failure allowed")
	}
}

func TestRegressionsAreExcusedOnlyBySubsetsOfTheSameEvents(t *testing.T) {
	v := func(r float64, ids ...string) Violation {
		return Violation{Events: ids, Failure: Failure{"Dedications", r, 4.5}}
	}
	before := []Violation{v(1, "legacy")}
	if r := Regressions(before, []Violation{v(3)}); len(r) != 1 {
		t.Fatal("a legacy event's failure excused a new one in the room theme")
	}
	if r := Regressions(before, []Violation{v(3, "other")}); len(r) != 1 {
		t.Fatal("a legacy event's failure excused one in an unrelated event")
	}
	if r := Regressions(before, []Violation{v(1, "fresh", "legacy")}); len(r) != 0 {
		t.Fatalf("overlapping a legacy failure without worsening it was rejected: %v", r)
	}
}

func TestReachableSetsSeeYearlyWindowsAgainAfterTheLastOneOff(t *testing.T) {
	now := time.Date(2026, 12, 18, 0, 0, 0, 0, time.UTC)
	xmas := Event{ID: "xmas", Enabled: true, Schedule: Schedule{Yearly: &Window{MonthDay{12, 1}, MonthDay{12, 26}}}}
	mask := balloonEvent("mask", 5, now.AddDate(-1, 0, 0), now.AddDate(1, 0, 10), nil)
	var keys []string
	for _, set := range ReachableSets([]Event{xmas, mask}, now, time.UTC) {
		keys = append(keys, strings.Join(eventIDs(set), "+"))
	}
	if !slices.Contains(keys, "xmas") {
		t.Fatalf("sets %q never show xmas without the one-off", keys)
	}
}
