package rules

import (
	"slices"
	"testing"
)

func TestOpen(t *testing.T) {
	tests := []struct {
		name, starter, requester string
		want                     Tally
	}{
		{"filler", "amy", "", Tally{Skip: []string{"amy"}}},
		{"someone else's request", "amy", "bob", Tally{Keep: []string{"bob"}, Skip: []string{"amy"}}},
		{"own request", "bob", "bob", Tally{Skip: []string{"bob"}}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got := Open(tt.starter, tt.requester)
			if !slices.Equal(got.Keep, tt.want.Keep) || !slices.Equal(got.Skip, tt.want.Skip) {
				t.Fatalf("Open = %+v, want %+v", got, tt.want)
			}
		})
	}
}

func TestAdd(t *testing.T) {
	tl := Open("amy", "bob")
	if tl.Add("amy", Keep) {
		t.Fatal("starter voted twice")
	}
	if tl.Add("bob", SkipIt) {
		t.Fatal("requester voted after the automatic keep")
	}
	if !tl.Add("cat", Keep) || tl.Add("cat", SkipIt) {
		t.Fatal("cat: want one vote only")
	}
	if !slices.Equal(tl.Keep, []string{"bob", "cat"}) || !slices.Equal(tl.Skip, []string{"amy"}) {
		t.Fatalf("tally = %+v", tl)
	}
}

func TestResolve(t *testing.T) {
	tests := []struct {
		name       string
		keep, skip int
		want       Outcome
	}{
		{"lone skip on a filler", 0, 1, VotedOff},
		{"lone objection to a request", 1, 1, Tied},
		{"two against the requester", 1, 2, VotedOff},
		{"majority keeps", 2, 1, Kept},
		{"tie", 2, 2, Tied},
		{"empty", 0, 0, Tied},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			tl := Tally{Keep: make([]string, tt.keep), Skip: make([]string, tt.skip)}
			if got := Resolve(tl); got != tt.want {
				t.Fatalf("Resolve(%d keep, %d skip) = %v, want %v", tt.keep, tt.skip, got, tt.want)
			}
		})
	}
}

func TestListenerVotesButCannotSkip(t *testing.T) {
	if !(Listener{}).Allows("amy", Vote) || (Listener{}).Allows("amy", Skip) {
		t.Fatal("Listener: want Vote allowed and Skip denied")
	}
	if !(Everything{}).Allows("amy", Skip) {
		t.Fatal("Everything: want Skip allowed")
	}
}
