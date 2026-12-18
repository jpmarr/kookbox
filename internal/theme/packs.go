package theme

import (
	"cmp"
	"embed"
	"encoding/json"
	"errors"
	"fmt"
	"path"
	"slices"
	"sync"
	"time"
	"unicode/utf8"
)

// Pack is a built-in yearly event installed once into every room, with a patch per skin.
type Pack struct {
	ID          string
	Name        string
	Priority    int
	SeasonTags  []string
	SeasonShare int
	Window      Window
	Variants    map[string]PackVariant
}

// PackVariant is a pack's look on one skin; Patch is canonical token JSON.
type PackVariant struct {
	Patch []byte
	Fx    []string
}

type packFile struct {
	ID          string   `json:"id"`
	Name        string   `json:"name"`
	Priority    int      `json:"priority"`
	SeasonTags  []string `json:"seasonTags"`
	SeasonShare int      `json:"seasonShare"`
	Yearly      struct {
		Start string `json:"start"`
		End   string `json:"end"`
	} `json:"yearly"`
	Skins map[string]struct {
		Patch json.RawMessage `json:"patch"`
		Fx    []string        `json:"fx"`
	} `json:"skins"`
}

//go:embed packs/*.json
var embeddedPacks embed.FS

// BuiltinPacks returns the embedded packs checked against the built-in skins; bad pack data panics.
var BuiltinPacks = sync.OnceValue(func() []Pack {
	entries, err := embeddedPacks.ReadDir("packs")
	if err != nil {
		panic(err)
	}
	files := map[string][]byte{}
	for _, e := range entries {
		b, err := embeddedPacks.ReadFile(path.Join("packs", e.Name()))
		if err != nil {
			panic(err)
		}
		files[e.Name()] = b
	}
	packs, err := ParsePacks(Builtin(), files)
	if err != nil {
		panic(err)
	}
	if err := Builtin().covers(packs); err != nil {
		panic(err)
	}
	return packs
})

// ParsePacks reads pack files named <id>.json, sorted by id.
func ParsePacks(c *Catalog, files map[string][]byte) ([]Pack, error) {
	out := make([]Pack, 0, len(files))
	for name, b := range files {
		p, err := parsePack(c, b)
		if err != nil {
			return nil, fmt.Errorf("pack %s: %w", name, err)
		}
		if name != p.ID+".json" {
			return nil, fmt.Errorf("pack %s: id %q does not match the file name", name, p.ID)
		}
		out = append(out, p)
	}
	slices.SortFunc(out, func(a, b Pack) int { return cmp.Compare(a.ID, b.ID) })
	return out, nil
}

func parseMonthDay(s string) (MonthDay, error) {
	var m, d int
	if _, err := fmt.Sscanf(s, "%d-%d", &m, &d); err != nil || (MonthDay{time.Month(m), d}).String() != s {
		return MonthDay{}, fmt.Errorf("%q is not MM-DD", s)
	}
	return MonthDay{Month: time.Month(m), Day: d}, nil
}

func parsePack(c *Catalog, b []byte) (Pack, error) {
	var f packFile
	if err := json.Unmarshal(b, &f); err != nil {
		return Pack{}, err
	}
	if !ValidSlug(f.ID) {
		return Pack{}, fmt.Errorf("bad id %q", f.ID)
	}
	if f.Name == "" || utf8.RuneCountInString(f.Name) > MaxEventName {
		return Pack{}, errors.New("the name must be 1 to 80 characters")
	}
	if f.Priority < -MaxEventPriority || f.Priority > MaxEventPriority {
		return Pack{}, fmt.Errorf("priority %d out of range", f.Priority)
	}
	if len(f.SeasonTags) > MaxEventTags {
		return Pack{}, errors.New("too many season tags")
	}
	for _, t := range f.SeasonTags {
		if !ValidSlug(t) {
			return Pack{}, fmt.Errorf("bad season tag %q", t)
		}
	}
	if f.SeasonShare < 0 || f.SeasonShare > MaxSeasonShare {
		return Pack{}, fmt.Errorf("season share %d out of range", f.SeasonShare)
	}
	start, err := parseMonthDay(f.Yearly.Start)
	if err != nil {
		return Pack{}, err
	}
	end, err := parseMonthDay(f.Yearly.End)
	if err != nil {
		return Pack{}, err
	}
	p := Pack{ID: f.ID, Name: f.Name, Priority: f.Priority, SeasonTags: f.SeasonTags, SeasonShare: f.SeasonShare,
		Window: Window{Start: start, End: end}, Variants: map[string]PackVariant{}}
	if err := p.Window.Validate(); err != nil {
		return Pack{}, err
	}
	if len(f.Skins) == 0 {
		return Pack{}, errors.New("no skin variants")
	}
	for id, v := range f.Skins {
		s, ok := c.Skin(id)
		if !ok {
			return Pack{}, fmt.Errorf("unknown skin %s", id)
		}
		tokens, errs := s.Validate(v.Patch)
		if len(errs) > 0 {
			return Pack{}, fmt.Errorf("%s patch:\n%s", id, Errors(errs))
		}
		for _, x := range v.Fx {
			if !s.Fx[x] {
				return Pack{}, fmt.Errorf("the %s skin has no %s effect", id, x)
			}
		}
		p.Variants[id] = PackVariant{Patch: MarshalTokens(tokens), Fx: append([]string{}, v.Fx...)}
	}
	return p, nil
}

func (c *Catalog) covers(packs []Pack) error {
	for _, p := range packs {
		for id := range c.skins {
			if _, ok := p.Variants[id]; !ok {
				return fmt.Errorf("pack %s has no %s variant", p.ID, id)
			}
		}
	}
	return nil
}
