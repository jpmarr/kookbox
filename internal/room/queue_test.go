package room

import (
	"slices"
	"strings"
	"testing"
)

// parseQueue turns "r1 f2 f3" into entries: r = request, f = filler, digits = id.
func parseQueue(s string) []*Entry {
	var out []*Entry
	for _, f := range strings.Fields(s) {
		k := Filler
		if f[0] == 'r' {
			k = Request
		}
		var id int64
		for _, c := range f[1:] {
			id = id*10 + int64(c-'0')
		}
		out = append(out, &Entry{ID: id, Kind: k})
	}
	return out
}

func formatQueue(es []*Entry) string {
	parts := make([]string, len(es))
	for i, e := range es {
		parts[i] = string(e.Kind[0]) + e.key()
	}
	return strings.Join(parts, " ")
}

func TestRequestIndex(t *testing.T) {
	for _, tc := range []struct {
		queue string
		want  int
	}{
		{"", 0},
		{"f1 f2 f3", 0},
		{"r1", 1},
		{"r1 r2", 2},
		{"r1 r2 f3 f4", 2},
		{"f1 r2 f3", 2},
	} {
		if got := requestIndex(parseQueue(tc.queue)); got != tc.want {
			t.Errorf("requestIndex(%q) = %d, want %d", tc.queue, got, tc.want)
		}
	}
}

func TestNormalize(t *testing.T) {
	for _, tc := range []struct {
		in, want string
		changed  bool
	}{
		{"", "", false},
		{"r1 r2 f3", "r1 r2 f3", false},
		{"f1 r2 f3 r4", "r2 r4 f1 f3", true},
		{"f1 f2", "f1 f2", false},
	} {
		got, changed := normalize(parseQueue(tc.in))
		if formatQueue(got) != tc.want || changed != tc.changed {
			t.Errorf("normalize(%q) = %q, %v; want %q, %v", tc.in, formatQueue(got), changed, tc.want, tc.changed)
		}
	}
}

func TestTrimFillers(t *testing.T) {
	for _, tc := range []struct {
		in           string
		target       int
		kept, trimed string
	}{
		{"r1 f2 f3", 3, "r1 f2 f3", ""},
		{"r1 f2 f3 f4", 3, "r1 f2 f3", "f4"},
		{"r1 r2 r3 f4 f5", 3, "r1 r2 r3", "f5 f4"},
		{"r1 r2 r3 r4", 3, "r1 r2 r3 r4", ""},
		{"", 0, "", ""},
	} {
		kept, removed := trimFillers(parseQueue(tc.in), tc.target)
		if formatQueue(kept) != tc.kept || formatQueue(removed) != tc.trimed {
			t.Errorf("trimFillers(%q, %d) = %q, %q", tc.in, tc.target, formatQueue(kept), formatQueue(removed))
		}
	}
}

func TestQueueHelpersDoNotAlias(t *testing.T) {
	up := parseQueue("r1 f2 f3")
	orig := slices.Clone(up)
	_ = inserted(up, 1, &Entry{ID: 9, Kind: Request})
	_ = without(up, up[1])
	_ = withHead(&Entry{ID: 7}, up)
	if !slices.Equal(up, orig) {
		t.Fatalf("helpers mutated their input: %s", formatQueue(up))
	}
}
