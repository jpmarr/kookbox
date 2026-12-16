package qrterm

import (
	"bytes"
	"strings"
	"testing"

	"rsc.io/qr"
)

func parse(t *testing.T, out string) [][]bool {
	t.Helper()
	dark := map[rune][2]bool{'█': {false, false}, '▀': {false, true}, '▄': {true, false}, ' ': {true, true}}
	var m [][]bool
	for line := range strings.SplitSeq(strings.TrimSuffix(out, "\n"), "\n") {
		top, bottom := []bool{}, []bool{}
		for _, r := range line {
			d, ok := dark[r]
			if !ok {
				t.Fatalf("unexpected glyph %q", r)
			}
			top, bottom = append(top, d[0]), append(bottom, d[1])
		}
		m = append(m, top, bottom)
	}
	return m
}

func TestRenderRoundTripsTheModules(t *testing.T) {
	for _, text := range []string{"x", "http://localhost:8080/join#t=" + strings.Repeat("A", 43)} {
		var buf bytes.Buffer
		if err := Render(&buf, text); err != nil {
			t.Fatal(err)
		}
		c, err := qr.Encode(text, qr.M)
		if err != nil {
			t.Fatal(err)
		}
		got := parse(t, buf.String())
		n := c.Size + 2*QuietZone
		if len(got) != n+n%2 {
			t.Fatalf("%d rows, want %d", len(got), n+n%2)
		}
		for y := range got {
			if len(got[y]) != n {
				t.Fatalf("row %d: %d modules, want %d", y, len(got[y]), n)
			}
			for x := range got[y] {
				want := y < n && c.Black(x-QuietZone, y-QuietZone)
				if y >= n {
					want = true
				}
				if got[y][x] != want {
					t.Fatalf("module (%d,%d) = %v, want %v", x, y, got[y][x], want)
				}
				inZone := y < n && (x < QuietZone || y < QuietZone || x >= n-QuietZone || y >= n-QuietZone)
				if inZone && got[y][x] {
					t.Fatalf("dark module (%d,%d) in the quiet zone", x, y)
				}
			}
		}
	}
}
