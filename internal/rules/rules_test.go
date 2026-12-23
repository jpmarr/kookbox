package rules

import (
	"slices"
	"strconv"
	"strings"
	"testing"
)

// item parses "rA3": r = request / f = filler, artist letter (- = unknown), track id.
func item(s string) Item {
	id, _ := strconv.ParseInt(s[2:], 10, 64)
	var artist int64
	if s[1] != '-' {
		artist = int64(s[1]-'A') + 1
	}
	return Item{TrackID: id, ArtistID: artist, Request: s[0] == 'r'}
}

func items(s string) []Item {
	var out []Item
	for _, f := range strings.Fields(s) {
		out = append(out, item(f))
	}
	return out
}

func playing(s string) *Item {
	if s == "" {
		return nil
	}
	it := item(s)
	return &it
}

func artist(c byte) int64 {
	if c == '-' {
		return 0
	}
	return int64(c-'A') + 1
}

func TestCheck(t *testing.T) {
	for _, tc := range []struct {
		name, playing, queue string
		track                int64
		want                 Rejection
	}{
		{"empty room", "", "", 1, Accepted},
		{"playing request", "rA1", "fB2", 1, Playing},
		{"playing filler", "fA1", "fB2", 1, Playing},
		{"already requested", "fA1", "rB2 fC3", 2, AlreadyRequested},
		{"upcoming filler is fine", "fA1", "rB2 fC3", 3, Accepted},
		{"new track", "fA1", "rB2 fC3", 9, Accepted},
	} {
		if got := Check(playing(tc.playing), items(tc.queue), Item{TrackID: tc.track}); got != tc.want {
			t.Errorf("%s: Check = %v, want %v", tc.name, got, tc.want)
		}
	}
}

func TestFillerCopy(t *testing.T) {
	for _, tc := range []struct {
		queue string
		track int64
		want  int
	}{
		{"", 1, -1},
		{"rA1 fB2 fC3", 3, 2},
		{"rA1 fB2 fC3", 1, -1},
		{"rA1 fB2 fC3", 9, -1},
	} {
		if got := FillerCopy(items(tc.queue), Item{TrackID: tc.track}); got != tc.want {
			t.Errorf("FillerCopy(%q, %d) = %d, want %d", tc.queue, tc.track, got, tc.want)
		}
	}
}

func TestSameSong(t *testing.T) {
	for _, tc := range []struct {
		name string
		a, b Item
		want bool
	}{
		{"same track", Item{TrackID: 1}, Item{TrackID: 1, ISRC: "X"}, true},
		{"another release", Item{TrackID: 1, ISRC: "X"}, Item{TrackID: 2, ISRC: "X"}, true},
		{"another recording", Item{TrackID: 1, ISRC: "X"}, Item{TrackID: 2, ISRC: "Y"}, false},
		{"both unknown", Item{TrackID: 1}, Item{TrackID: 2}, false},
		{"one unknown", Item{TrackID: 1, ISRC: "X"}, Item{TrackID: 2}, false},
	} {
		if got := tc.a.SameSong(tc.b); got != tc.want {
			t.Errorf("%s: SameSong = %v, want %v", tc.name, got, tc.want)
		}
		upcoming := []Item{{TrackID: 9, Request: true}, tc.a}
		if got := FillerCopy(upcoming, tc.b) == 1; got != tc.want {
			t.Errorf("%s: filler copy found = %v, want %v", tc.name, got, tc.want)
		}
		if got := Check(&tc.a, nil, tc.b) == Playing; got != tc.want {
			t.Errorf("%s: playing = %v, want %v", tc.name, got, tc.want)
		}
		upcoming[1].Request = true
		if got := Check(nil, upcoming, tc.b) == AlreadyRequested; got != tc.want {
			t.Errorf("%s: already requested = %v, want %v", tc.name, got, tc.want)
		}
	}
}

func TestRequestIndex(t *testing.T) {
	for _, tc := range []struct {
		queue string
		want  int
	}{
		{"", 0},
		{"fA1 fB2", 0},
		{"rA1", 1},
		{"rA1 rB2 fC3", 2},
		{"rA1 fB2 rA3 fC4", 3},
	} {
		if got := RequestIndex(items(tc.queue)); got != tc.want {
			t.Errorf("RequestIndex(%q) = %d, want %d", tc.queue, got, tc.want)
		}
	}
}

func TestPlace(t *testing.T) {
	for _, tc := range []struct {
		name, playing, queue string
		artist               byte
		want                 Placement
	}{
		{"empty queue", "", "", 'A', Placement{Index: 0}},
		{"ahead of fillers", "fB9", "fA1 fB2", 'A', Placement{Index: 0}},
		{"fifo among requests", "", "rB1 rC2 fD3", 'A', Placement{Index: 2}},
		{"same artist pushed past next filler", "", "rA1 fB2 fC3", 'A', Placement{Index: 2}},
		{"pushed past same-artist fillers", "", "rA1 fA2 fA3 fB4 fC5", 'A', Placement{Index: 4}},
		{"unknown-artist filler separates", "", "rA1 f-2", 'A', Placement{Index: 2}},
		{"no different filler needs a separator", "", "rA1 fA2", 'A', Placement{Index: 1, NeedSeparator: true}},
		{"no fillers needs a separator", "", "rA1", 'A', Placement{Index: 1, NeedSeparator: true}},
		{"playing request counts as neighbour", "rA9", "fB1 fC2", 'A', Placement{Index: 1}},
		{"playing filler does not count", "fA9", "fB1", 'A', Placement{Index: 0}},
		{"only the last request counts", "", "rA1 rB2 fC3", 'A', Placement{Index: 2}},
		{"after a separator", "", "rA1 fB2 rA3 fC4", 'A', Placement{Index: 4}},
		{"unknown request artist is never pushed", "", "r-1 fB2", '-', Placement{Index: 1}},
		{"unknown neighbour artist is never matched", "", "r-1 fB2", 'A', Placement{Index: 1}},
	} {
		if got := Place(playing(tc.playing), items(tc.queue), artist(tc.artist)); got != tc.want {
			t.Errorf("%s: Place = %+v, want %+v", tc.name, got, tc.want)
		}
	}
}

func TestSeparates(t *testing.T) {
	for _, tc := range []struct {
		name, playing, queue string
		i                    int
		artist               int64
		ok                   bool
	}{
		{"separator", "", "rA1 fB2 rA3", 1, 1, true},
		{"separator after playing request", "rA9", "fB2 rA3", 0, 1, true},
		{"different artists", "", "rA1 fB2 rC3", 1, 0, false},
		{"trailing filler", "", "rA1 fB2", 1, 0, false},
		{"not a filler", "", "rA1 rB2 rA3", 1, 0, false},
		{"filler before filler", "", "rA1 fB2 fA3", 1, 0, false},
		{"after a same-artist filler run", "", "rA1 fA2 fB3 rA4", 2, 1, true},
		{"before a same-artist filler run", "", "rA1 fB3 fA2 rA4", 1, 1, true},
		{"same-artist filler is no separator", "", "rA1 fA2 fB3 rA4", 1, 0, false},
		{"another separator remains", "", "rA1 fB2 fC3 rA4", 1, 0, false},
		{"playing filler", "fA9", "fB2 rA3", 0, 0, false},
		{"out of range", "", "rA1", 5, 0, false},
	} {
		a, ok := Separates(playing(tc.playing), items(tc.queue), tc.i)
		if a != tc.artist || ok != tc.ok {
			t.Errorf("%s: Separates = %d, %v; want %d, %v", tc.name, a, ok, tc.artist, tc.ok)
		}
	}
}

func TestJoins(t *testing.T) {
	for _, tc := range []struct {
		name, playing, queue string
		i                    int
		artist               int64
		ok                   bool
	}{
		{"request between", "", "rA1 rB2 rA3", 1, 1, true},
		{"request after playing request", "rA9", "rB2 rA3", 0, 1, true},
		{"same-artist fillers either side", "", "rA1 fA4 rB2 fA5 rA3", 2, 1, true},
		{"different artists", "", "rA1 rB2 rC3", 1, 0, false},
		{"no later request", "", "rA1 rB2 fC3", 1, 0, false},
		{"another filler remains", "", "rA1 rB2 fC4 rA3", 1, 0, false},
		{"same artist as both", "", "rA1 rA2 rA3", 1, 0, false},
		{"not a request", "", "rA1 fB2 rA3", 1, 0, false},
		{"playing filler", "fA9", "rB2 rA3", 0, 0, false},
		{"unknown artist", "", "r-1 rB2 r-3", 1, 0, false},
		{"out of range", "", "rA1", 5, 0, false},
	} {
		a, ok := Joins(playing(tc.playing), items(tc.queue), tc.i)
		if a != tc.artist || ok != tc.ok {
			t.Errorf("%s: Joins = %d, %v; want %d, %v", tc.name, a, ok, tc.artist, tc.ok)
		}
	}
}

func TestFrontGap(t *testing.T) {
	for _, tc := range []struct {
		name, playing, queue string
		artist               int64
		ok                   bool
	}{
		{"request next", "rA9", "rA1 fB2", 1, true},
		{"same-artist fillers first", "rA9", "fA2 rA1", 1, true},
		{"separator first", "rA9", "fB2 rA1", 0, false},
		{"other artist next", "rA9", "rB1", 0, false},
		{"playing filler", "fA9", "rA1", 0, false},
		{"unknown artist", "r-9", "r-1", 0, false},
		{"no request", "rA9", "fA1", 0, false},
		{"nothing playing", "", "rA1", 0, false},
	} {
		a, ok := FrontGap(playing(tc.playing), items(tc.queue))
		if ok != tc.ok || (ok && a != tc.artist) {
			t.Errorf("%s: FrontGap = %d, %v; want %d, %v", tc.name, a, ok, tc.artist, tc.ok)
		}
	}
}

func TestUnseparated(t *testing.T) {
	for _, tc := range []struct {
		name, playing, queue string
		i                    int
		hi                   int
		ok                   bool
	}{
		{"between requests", "", "rA1 rA2", 1, 1, true},
		{"before a same-artist filler run", "", "rA1 fA3 rA2", 1, 2, true},
		{"after playing request", "rA9", "rA1", 0, 0, true},
		{"separator present", "", "rA1 fB3 rA2", 1, 0, false},
		{"other artist after", "", "rA1 rB2", 1, 0, false},
		{"no request after", "", "rA1 fA2", 1, 0, false},
		{"nothing before", "", "rA1", 0, 0, false},
		{"out of range", "", "rA1", 3, 0, false},
	} {
		hi, ok := Unseparated(playing(tc.playing), items(tc.queue), tc.i, 1)
		if ok != tc.ok || (ok && hi != tc.hi) {
			t.Errorf("%s: Unseparated = %d, %v; want %d, %v", tc.name, hi, ok, tc.hi, tc.ok)
		}
	}
}

func TestAssignSpares(t *testing.T) {
	for _, tc := range []struct {
		name             string
		gaps, candidates []int64
		want             []int
	}{
		{"first fit", []int64{1, 2}, []int64{3, 4}, []int{0, 1}},
		{"skips same artist", []int64{1}, []int64{1, 2}, []int{1}},
		{"swap frees a candidate", []int64{1, 2, 3}, []int64{2, 3, 3}, []int{2, 1, 0}},
		{"nothing fits", []int64{1}, []int64{1}, []int{-1}},
	} {
		if got := AssignSpares(tc.gaps, tc.candidates); !slices.Equal(got, tc.want) {
			t.Errorf("%s: AssignSpares = %v, want %v", tc.name, got, tc.want)
		}
	}
}

func TestAssignSparesIsMaximal(t *testing.T) {
	var seqs [][]int64
	var grow func(s []int64)
	grow = func(s []int64) {
		if len(s) > 0 {
			seqs = append(seqs, s)
		}
		if len(s) == 4 {
			return
		}
		for a := int64(1); a <= 3; a++ {
			grow(append(slices.Clone(s), a))
		}
	}
	grow(nil)
	for _, gaps := range seqs {
		for _, cands := range seqs {
			pick := AssignSpares(gaps, cands)
			filled, seen := 0, map[int]bool{}
			for g, c := range pick {
				if c < 0 {
					continue
				}
				if seen[c] || cands[c] == gaps[g] {
					t.Fatalf("gaps %v candidates %v: invalid pick %v", gaps, cands, pick)
				}
				seen[c] = true
				filled++
			}
			if best := bestFill(gaps, cands, make([]bool, len(cands))); filled != best {
				t.Fatalf("gaps %v candidates %v: filled %d, best %d", gaps, cands, filled, best)
			}
		}
	}
}

func bestFill(gaps, cands []int64, used []bool) int {
	if len(gaps) == 0 {
		return 0
	}
	best := bestFill(gaps[1:], cands, used)
	for c := range cands {
		if !used[c] && cands[c] != gaps[0] {
			used[c] = true
			best = max(best, 1+bestFill(gaps[1:], cands, used))
			used[c] = false
		}
	}
	return best
}

func TestListener(t *testing.T) {
	l := Listener{}
	for p, want := range map[Permission]bool{
		RequestTrack: true, RequestAlbum: true, RequestLocked: false, RequestConsecutiveArtistTracks: false,
		Transport: false, Volume: false, BanUser: false, BanTrack: false, Join: true, Invite: false,
	} {
		if got := l.Allows("u", p); got != want {
			t.Errorf("Listener.Allows(%d) = %v, want %v", p, got, want)
		}
	}
}
