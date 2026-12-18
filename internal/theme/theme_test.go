package theme

import (
	"encoding/json"
	"os"
	"slices"
	"strings"
	"testing"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

type parityCase struct {
	Name   string `json:"name"`
	Skin   string `json:"skin"`
	Room   string `json:"room"`
	Events []struct {
		ID       string         `json:"id"`
		Priority int            `json:"priority"`
		Patch    map[string]any `json:"patch"`
		Fx       []string       `json:"fx"`
	} `json:"events"`
	Want struct {
		Tokens        map[string]any `json:"tokens"`
		Fx            []string       `json:"fx"`
		ActiveEventID *string        `json:"activeEventId"`
	} `json:"want"`
	RoomErrors []string `json:"roomErrors"`
}

func catalog(t *testing.T) *Catalog {
	t.Helper()
	c, err := Load()
	if err != nil {
		t.Fatal(err)
	}
	return c
}

func plain(v *kookboxv1.TokenValue) any {
	switch x := v.Value.(type) {
	case *kookboxv1.TokenValue_Color:
		return x.Color
	case *kookboxv1.TokenValue_Number:
		return x.Number
	case *kookboxv1.TokenValue_Choice:
		return x.Choice
	case *kookboxv1.TokenValue_Flag:
		return x.Flag
	}
	return nil
}

func TestResolveParity(t *testing.T) {
	b, err := os.ReadFile("../../testdata/theme/resolve_cases.json")
	if err != nil {
		t.Fatal(err)
	}
	var cases []parityCase
	if err := json.Unmarshal(b, &cases); err != nil {
		t.Fatal(err)
	}
	c := catalog(t)
	for _, tc := range cases {
		t.Run(tc.Name, func(t *testing.T) {
			s, ok := c.Skin(tc.Skin)
			if !ok {
				t.Fatalf("no skin %s", tc.Skin)
			}
			room, errs := s.Validate([]byte(tc.Room))
			var keys []string
			for _, e := range errs {
				keys = append(keys, e.Key)
			}
			slices.Sort(keys)
			if !slices.Equal(keys, tc.RoomErrors) && len(keys)+len(tc.RoomErrors) > 0 {
				t.Errorf("room errors %q, want %q", keys, tc.RoomErrors)
			}
			var events []Event
			for _, e := range tc.Events {
				patch, _ := json.Marshal(e.Patch)
				p, perrs := s.Validate(patch)
				if len(perrs) > 0 {
					t.Fatalf("event %s: %v", e.ID, perrs)
				}
				events = append(events, Event{ID: e.ID, Priority: e.Priority, Patch: p, Fx: e.Fx})
			}
			got := Resolve(s, room, events)
			if got.SkinId != s.ID || len(got.Tokens) != len(s.Defaults) {
				t.Fatalf("skin %s with %d tokens, want %s with %d", got.SkinId, len(got.Tokens), s.ID, len(s.Defaults))
			}
			for k, want := range tc.Want.Tokens {
				if g := plain(got.Tokens[k]); g != want {
					t.Errorf("%s = %v, want %v", k, g, want)
				}
			}
			for k, d := range s.Defaults {
				if _, set := tc.Want.Tokens[k]; !set && plain(got.Tokens[k]) != plain(toProto(d)) {
					t.Errorf("%s = %v, want the default %v", k, plain(got.Tokens[k]), plain(toProto(d)))
				}
			}
			if !slices.Equal(got.Fx, tc.Want.Fx) && len(got.Fx)+len(tc.Want.Fx) > 0 {
				t.Errorf("fx %q, want %q", got.Fx, tc.Want.Fx)
			}
			want := ""
			if tc.Want.ActiveEventID != nil {
				want = *tc.Want.ActiveEventID
			}
			if got.ActiveEventId != want {
				t.Errorf("active event %q, want %q", got.ActiveEventId, want)
			}
		})
	}
}

func TestValidateMessages(t *testing.T) {
	s := catalog(t).Default()
	_, errs := s.Validate([]byte(`{"radius.tile": -1, "color.accent": 3, "brightness": "dim", "gel.gloss": "x", "bg.artTint": "yes", "x": 1}`))
	got := Errors(errs)
	want := strings.Join([]string{
		"bg.artTint: expected true or false",
		"brightness: must be one of light, dark",
		"color.accent: expected #RRGGBB or #AARRGGBB",
		"gel.gloss: expected a number",
		"radius.tile: must be between 0.0 and 48.0",
		"x: unknown token",
	}, "\n")
	if got != want {
		t.Errorf("errors:\n%s\nwant:\n%s", got, want)
	}
}

func TestMarshalTokensRoundTrips(t *testing.T) {
	s := catalog(t).Default()
	in, errs := s.Validate([]byte(`{"color.accent": "#abcdef", "radius.tile": 7.5, "bg.artTint": true, "brightness": "light"}`))
	if len(errs) > 0 {
		t.Fatal(errs)
	}
	out, errs := s.Validate(MarshalTokens(in))
	if len(errs) > 0 || len(out) != len(in) {
		t.Fatalf("round trip: %v %v", out, errs)
	}
	for k, v := range in {
		if out[k] != v {
			t.Errorf("%s: %v, want %v", k, out[k], v)
		}
	}
}

func TestCatalogRejectsBadSchemas(t *testing.T) {
	good, err := embedded.ReadFile("skins/neo-gel.json")
	if err != nil {
		t.Fatal(err)
	}
	mutate := func(f func(m map[string]any)) []byte {
		var m map[string]any
		_ = json.Unmarshal(good, &m)
		f(m)
		b, _ := json.Marshal(m)
		return b
	}
	specs := func(m map[string]any) []any { return m["specs"].([]any) }
	cases := map[string][]byte{
		"missing default": mutate(func(m map[string]any) { delete(m["defaults"].(map[string]any), "color.accent") }),
		"bad default":     mutate(func(m map[string]any) { m["defaults"].(map[string]any)["radius.tile"] = 99 }),
		"undeclared":      mutate(func(m map[string]any) { m["defaults"].(map[string]any)["x"] = 1 }),
		"duplicate key":   mutate(func(m map[string]any) { m["specs"] = append(specs(m), specs(m)[0]) }),
		"missing core": mutate(func(m map[string]any) {
			m["specs"] = specs(m)[1:]
			delete(m["defaults"].(map[string]any), "brightness")
		}),
	}
	for name, b := range cases {
		if _, err := parseCatalog(map[string][]byte{"neo-gel.json": b}); err == nil {
			t.Errorf("%s: loaded", name)
		}
	}
	if _, err := parseCatalog(map[string][]byte{"other.json": good}); err == nil {
		t.Error("a file named for another skin loaded")
	}
	minimal, _ := embedded.ReadFile("skins/minimal.json")
	if _, err := parseCatalog(map[string][]byte{"minimal.json": minimal}); err == nil {
		t.Error("loaded without the default skin")
	}
}

func TestCatalogLoadsEverySkin(t *testing.T) {
	c := catalog(t)
	for _, id := range []string{"neo-gel", "minimal"} {
		if _, ok := c.Skin(id); !ok {
			t.Errorf("no %s", id)
		}
	}
	if !c.Default().Fx["snow"] {
		t.Error("neo-gel should support snow")
	}
}
