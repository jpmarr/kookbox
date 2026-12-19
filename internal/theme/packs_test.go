package theme

import (
	"strings"
	"testing"
	"time"
)

func TestBuiltinChristmasPack(t *testing.T) {
	packs := BuiltinPacks()
	if len(packs) != 1 || packs[0].ID != "christmas" {
		t.Fatalf("packs %+v", packs)
	}
	p := packs[0]
	want := Window{Start: MonthDay{time.December, 1}, End: MonthDay{time.January, 1}}
	if p.Window != want || p.Priority != 10 || p.SeasonShare != 40 || len(p.SeasonTags) != 1 || p.SeasonTags[0] != "christmas" {
		t.Fatalf("christmas %+v", p)
	}
	for _, skin := range []string{"neo-gel", "minimal"} {
		if _, ok := p.Variants[skin]; !ok {
			t.Fatalf("no %s variant", skin)
		}
	}
	if fx := p.Variants["neo-gel"].Fx; len(fx) != 1 || fx[0] != "snow" {
		t.Fatalf("neo-gel fx %v", fx)
	}
	s, _ := Builtin().Skin("neo-gel")
	patch, errs := s.Validate(p.Variants["neo-gel"].Patch)
	if len(errs) > 0 || patch["gel.frost"].Number != 1 || patch["bg.artTint"].Flag || patch["color.accent"].Str != "#FFFF4F65" {
		t.Fatalf("neo-gel patch %v %v", patch, errs)
	}
	for _, skin := range []string{"neo-gel", "minimal"} {
		s, _ := Builtin().Skin(skin)
		patch, errs := s.Validate(p.Variants[skin].Patch)
		if len(errs) > 0 || patch["sound.event"].Str != "sleigh-bell" || patch["sound.request"].Str != "jingle" {
			t.Fatalf("%s sound cues %v %v", skin, patch, errs)
		}
	}
	loc := time.UTC
	for day, active := range map[string]bool{"2026-11-30T23:59:59Z": false, "2026-12-01T00:00:00Z": true, "2026-12-18T12:00:00Z": true,
		"2027-01-01T23:59:59Z": true, "2027-01-02T00:00:00Z": false} {
		now, _ := time.Parse(time.RFC3339, day)
		if got := (Schedule{Yearly: &p.Window}).Active(now, loc); got != active {
			t.Errorf("%s active %v, want %v", day, got, active)
		}
	}
}

func TestBuiltinPacksCoverEverySkin(t *testing.T) {
	p, err := ParsePacks(Builtin(), map[string][]byte{"x.json": []byte(
		`{"id":"x","name":"X","yearly":{"start":"12-01","end":"12-02"},"skins":{"neo-gel":{"patch":{},"fx":[]}}}`)})
	if err != nil {
		t.Fatal(err)
	}
	if err := Builtin().covers(p); err == nil || !strings.Contains(err.Error(), "no minimal variant") {
		t.Fatalf("covers %v", err)
	}
	if err := Builtin().covers(BuiltinPacks()); err != nil {
		t.Fatal(err)
	}
}

func TestParsePacksRejectsBadData(t *testing.T) {
	ok := `{"id":"x","name":"X","yearly":{"start":"12-01","end":"12-02"},"skins":{"neo-gel":{"patch":{},"fx":[]}}}`
	if _, err := ParsePacks(Builtin(), map[string][]byte{"x.json": []byte(ok)}); err != nil {
		t.Fatalf("good pack: %v", err)
	}
	for name, c := range map[string]struct{ file, doc, want string }{
		"file name":   {"y.json", ok, "does not match"},
		"bad id":      {"X.json", strings.Replace(ok, `"id":"x"`, `"id":"X"`, 1), "bad id"},
		"no name":     {"x.json", strings.Replace(ok, `"name":"X"`, `"name":""`, 1), "1 to 80"},
		"long name":   {"x.json", strings.Replace(ok, `"name":"X"`, `"name":"`+strings.Repeat("x", 81)+`"`, 1), "1 to 80"},
		"priority":    {"x.json", strings.Replace(ok, `"name":"X"`, `"name":"X","priority":1001`, 1), "priority"},
		"tags":        {"x.json", strings.Replace(ok, `"name":"X"`, `"name":"X","seasonTags":["a","b","c","d","e","f","g","h","i","j","k","l","m","n","o","p","q"]`, 1), "too many"},
		"partial day": {"x.json", strings.Replace(ok, `"12-02"`, `"12-2O"`, 1), "MM-DD"},
		"bad day":     {"x.json", strings.Replace(ok, `"12-02"`, `"02-30"`, 1), "real dates"},
		"bad format":  {"x.json", strings.Replace(ok, `"12-02"`, `"12/02"`, 1), "MM-DD"},
		"skin":        {"x.json", strings.Replace(ok, `"neo-gel"`, `"nope"`, 1), "unknown skin"},
		"token":       {"x.json", strings.Replace(ok, `"patch":{}`, `"patch":{"rule.width":1}`, 1), "unknown token"},
		"fx":          {"x.json", strings.Replace(ok, `"fx":[]`, `"fx":["rain"]`, 1), "no rain effect"},
		"no variants": {"x.json", strings.Replace(ok, `{"neo-gel":{"patch":{},"fx":[]}}`, `{}`, 1), "no skin variants"},
		"share":       {"x.json", strings.Replace(ok, `"name":"X"`, `"name":"X","seasonShare":101`, 1), "season share"},
	} {
		_, err := ParsePacks(Builtin(), map[string][]byte{c.file: []byte(c.doc)})
		if err == nil || !strings.Contains(err.Error(), c.want) {
			t.Errorf("%s: %v, want %q", name, err, c.want)
		}
	}
}
