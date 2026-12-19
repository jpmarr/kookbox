package store

import (
	"fmt"
	"maps"
	"slices"
	"testing"
)

func TestAdmitImported(t *testing.T) {
	l := seedRatingLib(t)
	ctx := t.Context()
	if _, err := l.s.DB.ExecContext(ctx, `UPDATE tracks SET autoplay = 0 WHERE id = ?`, l.g1); err != nil {
		t.Fatal(err)
	}
	res, err := l.s.AdmitImported(ctx, []int64{l.pending, l.g1}, "amy", []string{"party", "xmas"}, 50)
	if err != nil || res != (ImportResult{Admitted: 1}) {
		t.Fatalf("res %+v %v", res, err)
	}
	var admitted, autoplay int
	var by string
	if err := l.s.DB.QueryRowContext(ctx, `SELECT admitted, autoplay, added_by FROM tracks WHERE id = ?`, l.pending).Scan(&admitted, &autoplay, &by); err != nil {
		t.Fatal(err)
	}
	if admitted != 1 || autoplay != 1 || by != "amy" {
		t.Fatalf("pending track: admitted %d autoplay %d by %q", admitted, autoplay, by)
	}
	if err := l.s.DB.QueryRowContext(ctx, `SELECT autoplay FROM tracks WHERE id = ?`, l.g1).Scan(&autoplay); err != nil || autoplay != 0 {
		t.Fatalf("existing track's filler changed: %d %v", autoplay, err)
	}
	want := map[int64][]string{l.pending: {"party", "xmas"}, l.g1: {"party", "xmas"}}
	if got := l.trackTags(t, l.pending, l.g1); !maps.EqualFunc(got, want, slices.Equal) {
		t.Fatalf("tags %v, want %v", got, want)
	}

	if res, err := l.s.AdmitImported(ctx, []int64{l.pending}, "ben", nil, 60); err != nil || res != (ImportResult{}) {
		t.Fatalf("re-import %+v %v", res, err)
	}
}

func TestAdmitImportedSkipsFullTracks(t *testing.T) {
	l := seedRatingLib(t)
	ctx := t.Context()
	many := make([]string, MaxTrackTags)
	for i := range many {
		many[i] = fmt.Sprintf("t%d", i)
	}
	if _, err := l.s.ApplyTags(ctx, []RateTarget{local(l.g1)}, many, nil, 1); err != nil {
		t.Fatal(err)
	}
	res, err := l.s.AdmitImported(ctx, []int64{l.g1, l.g2}, "", []string{"party"}, 2)
	if err != nil || res != (ImportResult{Untagged: 1}) {
		t.Fatalf("res %+v %v", res, err)
	}
	got := l.trackTags(t, l.g1, l.g2)
	if len(got[l.g1]) != MaxTrackTags || slices.Contains(got[l.g1], "party") || !slices.Equal(got[l.g2], []string{"party"}) {
		t.Fatalf("tags %v", got)
	}
}
