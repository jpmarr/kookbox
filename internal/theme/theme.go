// Package theme validates room themes against skin token schemas and resolves them (ADR-0012).
package theme

import (
	"bytes"
	"embed"
	"encoding/json"
	"errors"
	"fmt"
	"math"
	"path"
	"regexp"
	"slices"
	"sort"
	"strings"
	"sync"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

// DefaultSkin is the skin a room uses until its owner picks another.
const DefaultSkin = "neo-gel"

// Type is a token's value type.
type Type string

// Token types.
const (
	Color  Type = "color"
	Number Type = "number"
	Choice Type = "choice"
	Flag   Type = "flag"
)

// Value is one typed token value. Colours are canonical #AARRGGBB.
type Value struct {
	Type   Type
	Str    string
	Number float64
	Flag   bool
}

// Tokens maps token keys to values.
type Tokens map[string]Value

// Spec declares one token.
type Spec struct {
	Key     string   `json:"key"`
	Type    Type     `json:"type"`
	Min     *float64 `json:"min,omitempty"`
	Max     *float64 `json:"max,omitempty"`
	Choices []string `json:"choices,omitempty"`
}

// Schema is a skin's token schema with its defaults and supported FX.
type Schema struct {
	ID       string
	Specs    map[string]Spec
	Defaults Tokens
	Fx       map[string]bool
	Contrast []ContrastPair
}

// FieldError is one problem with a theme; an empty Key means the whole document.
type FieldError struct {
	Key     string
	Message string
}

func (e FieldError) String() string {
	if e.Key == "" {
		return e.Message
	}
	return e.Key + ": " + e.Message
}

// Errors joins field errors one per line, sorted by key.
func Errors(errs []FieldError) string {
	lines := make([]string, len(errs))
	for i, e := range errs {
		lines[i] = e.String()
	}
	sort.Strings(lines)
	return strings.Join(lines, "\n")
}

var coreKeys = []string{
	"brightness",
	"color.background", "color.backgroundAlt", "color.surface", "color.surfaceAlt", "color.onSurface",
	"color.muted", "color.outline", "color.accent", "color.onAccent", "color.danger", "color.balloon", "color.onBalloon",
	"radius.tile", "radius.panel", "space.unit", "elevation", "art.accent",
	"sound.request", "sound.pollStart", "sound.pollEnd", "sound.track", "sound.event", "sound.volume",
}

var hexColor = regexp.MustCompile(`^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$`)

func (s Spec) decode(raw any) (Value, string) {
	switch s.Type {
	case Color:
		str, ok := raw.(string)
		if !ok || !hexColor.MatchString(str) {
			return Value{}, "expected #RRGGBB or #AARRGGBB"
		}
		hex := strings.ToUpper(str[1:])
		if len(hex) == 6 {
			hex = "FF" + hex
		}
		return Value{Type: Color, Str: "#" + hex}, ""
	case Number:
		n, ok := raw.(float64)
		if !ok || math.IsNaN(n) || math.IsInf(n, 0) {
			return Value{}, "expected a number"
		}
		if n < *s.Min || n > *s.Max {
			return Value{}, fmt.Sprintf("must be between %s and %s", num(*s.Min), num(*s.Max))
		}
		return Value{Type: Number, Number: n}, ""
	case Choice:
		str, ok := raw.(string)
		if !ok || !slices.Contains(s.Choices, str) {
			return Value{}, "must be one of " + strings.Join(s.Choices, ", ")
		}
		return Value{Type: Choice, Str: str}, ""
	case Flag:
		b, ok := raw.(bool)
		if !ok {
			return Value{}, "expected true or false"
		}
		return Value{Type: Flag, Flag: b}, ""
	}
	return Value{}, "unsupported token type"
}

// num formats like Dart's double toString for whole numbers (0.0, 48.0).
func num(f float64) string {
	if f == math.Trunc(f) {
		return fmt.Sprintf("%.1f", f)
	}
	return fmt.Sprint(f)
}

// Validate decodes a JSON object of token overrides. Invalid entries are dropped and reported.
func (s *Schema) Validate(doc []byte) (Tokens, []FieldError) {
	if len(bytes.TrimSpace(doc)) == 0 {
		return Tokens{}, nil
	}
	var raw any
	if err := json.Unmarshal(doc, &raw); err != nil {
		return Tokens{}, []FieldError{{Message: "not valid JSON"}}
	}
	obj, ok := raw.(map[string]any)
	if !ok {
		return Tokens{}, []FieldError{{Message: "expected a JSON object"}}
	}
	out := Tokens{}
	var errs []FieldError
	for k, v := range obj {
		spec, ok := s.Specs[k]
		if !ok {
			errs = append(errs, FieldError{k, "unknown token"})
			continue
		}
		val, msg := spec.decode(v)
		if msg != "" {
			errs = append(errs, FieldError{k, msg})
			continue
		}
		out[k] = val
	}
	return out, errs
}

// MarshalTokens encodes tokens as the JSON object Validate accepts, with sorted keys.
func MarshalTokens(t Tokens) []byte {
	m := make(map[string]any, len(t))
	for k, v := range t {
		switch v.Type {
		case Number:
			m[k] = v.Number
		case Flag:
			m[k] = v.Flag
		default:
			m[k] = v.Str
		}
	}
	b, _ := json.Marshal(m)
	return b
}

// Event is an overlay: a token patch plus FX at a priority, with the season tags it brings into play.
type Event struct {
	ID          string
	Name        string
	Priority    int
	Enabled     bool
	Patch       Tokens
	Fx          []string
	SeasonTags  []string
	SeasonShare int
	Limit       Limit
	Schedule    Schedule
}

func byPriority(events []Event) []Event {
	ordered := slices.Clone(events)
	slices.SortStableFunc(ordered, func(a, b Event) int {
		if a.Priority != b.Priority {
			return a.Priority - b.Priority
		}
		return strings.Compare(b.ID, a.ID)
	})
	return ordered
}

// Merge applies skin defaults ← room ← events (priority ascending, id descending on ties).
func (s *Schema) Merge(room Tokens, events []Event) Tokens {
	tokens := make(Tokens, len(s.Defaults))
	for k, v := range s.Defaults {
		tokens[k] = v
	}
	apply := func(p Tokens) {
		for k, v := range p {
			if _, ok := tokens[k]; ok {
				tokens[k] = v
			}
		}
	}
	apply(room)
	for _, e := range byPriority(events) {
		apply(e.Patch)
	}
	return tokens
}

// Resolve is Merge plus the events' supported FX, library limit and the winning event.
func Resolve(s *Schema, room Tokens, events []Event) *kookboxv1.ResolvedTheme {
	tokens := s.Merge(room, events)
	ordered := byPriority(events)
	fx := map[string]bool{}
	for _, e := range ordered {
		for _, f := range e.Fx {
			if s.Fx[f] {
				fx[f] = true
			}
		}
	}
	out := &kookboxv1.ResolvedTheme{SkinId: s.ID, Tokens: make(map[string]*kookboxv1.TokenValue, len(tokens)),
		LibraryLimit: CombineLimits(events).proto()}
	for k, v := range tokens {
		out.Tokens[k] = toProto(v)
	}
	for f := range fx {
		out.Fx = append(out.Fx, f)
	}
	sort.Strings(out.Fx)
	if n := len(ordered); n > 0 {
		out.ActiveEventId = ordered[n-1].ID
	}
	return out
}

func toProto(v Value) *kookboxv1.TokenValue {
	switch v.Type {
	case Color:
		return &kookboxv1.TokenValue{Value: &kookboxv1.TokenValue_Color{Color: v.Str}}
	case Number:
		return &kookboxv1.TokenValue{Value: &kookboxv1.TokenValue_Number{Number: v.Number}}
	case Choice:
		return &kookboxv1.TokenValue{Value: &kookboxv1.TokenValue_Choice{Choice: v.Str}}
	default:
		return &kookboxv1.TokenValue{Value: &kookboxv1.TokenValue_Flag{Flag: v.Flag}}
	}
}

// Catalog holds the skins the server knows.
type Catalog struct {
	skins map[string]*Schema
}

// Skin returns the schema for id.
func (c *Catalog) Skin(id string) (*Schema, bool) {
	s, ok := c.skins[id]
	return s, ok
}

// Default returns the default skin's schema.
func (c *Catalog) Default() *Schema { return c.skins[DefaultSkin] }

//go:embed skins/*.json
var embedded embed.FS

// Builtin returns the embedded catalog, loaded once; a broken embed panics because the build is wrong.
var Builtin = sync.OnceValue(func() *Catalog {
	c, err := Load()
	if err != nil {
		panic(err)
	}
	return c
})

// Load reads the schemas exported from the client's skins.
func Load() (*Catalog, error) {
	entries, err := embedded.ReadDir("skins")
	if err != nil {
		return nil, err
	}
	files := map[string][]byte{}
	for _, e := range entries {
		b, err := embedded.ReadFile(path.Join("skins", e.Name()))
		if err != nil {
			return nil, err
		}
		files[e.Name()] = b
	}
	return parseCatalog(files)
}

type schemaFile struct {
	ID       string         `json:"id"`
	Specs    []Spec         `json:"specs"`
	Defaults map[string]any `json:"defaults"`
	Fx       []string       `json:"fx"`
	Contrast []ContrastPair `json:"contrast"`
}

func parseCatalog(files map[string][]byte) (*Catalog, error) {
	c := &Catalog{skins: map[string]*Schema{}}
	for name, b := range files {
		s, err := parseSchema(b)
		if err != nil {
			return nil, fmt.Errorf("skin schema %s: %w", name, err)
		}
		if name != s.ID+".json" {
			return nil, fmt.Errorf("skin schema %s: id %q does not match the file name", name, s.ID)
		}
		c.skins[s.ID] = s
	}
	if c.skins[DefaultSkin] == nil {
		return nil, fmt.Errorf("no schema for the default skin %s", DefaultSkin)
	}
	return c, nil
}

func parseSchema(b []byte) (*Schema, error) {
	var f schemaFile
	if err := json.Unmarshal(b, &f); err != nil {
		return nil, err
	}
	if f.ID == "" {
		return nil, errors.New("missing id")
	}
	s := &Schema{ID: f.ID, Specs: map[string]Spec{}, Defaults: Tokens{}, Fx: map[string]bool{}}
	for _, sp := range f.Specs {
		if _, dup := s.Specs[sp.Key]; dup {
			return nil, fmt.Errorf("duplicate token %s", sp.Key)
		}
		switch sp.Type {
		case Color, Choice, Flag:
		case Number:
			if sp.Min == nil || sp.Max == nil {
				return nil, fmt.Errorf("%s: a number needs min and max", sp.Key)
			}
		default:
			return nil, fmt.Errorf("%s: unknown type %q", sp.Key, sp.Type)
		}
		s.Specs[sp.Key] = sp
	}
	for _, k := range coreKeys {
		if _, ok := s.Specs[k]; !ok {
			return nil, fmt.Errorf("missing core token %s", k)
		}
	}
	for k, sp := range s.Specs {
		raw, ok := f.Defaults[k]
		if !ok {
			return nil, fmt.Errorf("no default for %s", k)
		}
		v, msg := sp.decode(raw)
		if msg != "" {
			return nil, fmt.Errorf("default for %s: %s", k, msg)
		}
		s.Defaults[k] = v
	}
	for k := range f.Defaults {
		if _, ok := s.Specs[k]; !ok {
			return nil, fmt.Errorf("default for undeclared token %s", k)
		}
	}
	for _, x := range f.Fx {
		s.Fx[x] = true
	}
	labels := map[string]bool{}
	for _, p := range f.Contrast {
		if labels[p.Label] {
			return nil, fmt.Errorf("duplicate contrast pair %q", p.Label)
		}
		labels[p.Label] = true
		if err := p.validate(s); err != nil {
			return nil, fmt.Errorf("contrast %q: %w", p.Label, err)
		}
	}
	s.Contrast = f.Contrast
	if fails := s.Check(s.Defaults); len(fails) > 0 {
		return nil, fmt.Errorf("the defaults fail contrast: %s", fails[0])
	}
	return s, nil
}
