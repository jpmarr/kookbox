package room

import (
	"context"
	"errors"
	"slices"
	"testing"
	"time"
)

func setFilter(t *testing.T, s *SQLStore, roomID int64, f TagFilter) {
	t.Helper()
	if _, _, err := s.SetTagFilter(context.Background(), roomID, f, Season{}, nil, time.Now()); err != nil {
		t.Fatal(err)
	}
}

func TestSQLTagFilterRestrictsDraws(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	other := createRoom(t, st, "o")
	ids := addTracks(t, st, 6, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	for _, r := range []int64{roomID, other} {
		if _, _, err := s.Load(ctx, r); err != nil {
			t.Fatal(err)
		}
	}
	tagTracks(t, st, "rock", false, ids[0], ids[1])
	tagTracks(t, st, "jazz", false, ids[2])
	tagTracks(t, st, "loud", false, ids[1], ids[3])
	tagTracks(t, st, "xmas", true, ids[4])
	for name, c := range map[string]struct {
		filter TagFilter
		season Season
		want   []int64
	}{
		"none":                    {TagFilter{}, Season{}, []int64{ids[0], ids[1], ids[2], ids[3], ids[5]}},
		"only any of":             {TagFilter{Only: []string{"rock", "jazz"}}, Season{}, ids[:3]},
		"never":                   {TagFilter{Never: []string{"loud"}}, Season{}, []int64{ids[0], ids[2], ids[5]}},
		"only and never":          {TagFilter{Only: []string{"rock"}, Never: []string{"loud"}}, Season{}, ids[:1]},
		"event outside filter":    {TagFilter{Only: []string{"rock"}}, Season{Tags: []string{"xmas"}, Boost: true}, ids[:2]},
		"seasonal held in filter": {TagFilter{Only: []string{"rock", "xmas"}}, Season{}, ids[:2]},
		"season inside filter":    {TagFilter{Only: []string{"rock", "xmas"}}, Season{Tags: []string{"xmas"}}, []int64{ids[0], ids[1], ids[4]}},
	} {
		setFilter(t, s, roomID, c.filter)
		if got := drawAll(t, s, roomID, c.season); !slices.Equal(got, c.want) {
			t.Errorf("%s: drew %v, want %v", name, got, c.want)
		}
		if n, err := s.FilterMatches(ctx, roomID, c.season, nil, time.Now()); err != nil || n != len(c.want) {
			t.Errorf("%s: matches %d %v, want %d", name, n, err, len(c.want))
		}
	}
	if got := drawAll(t, s, other, Season{}); len(got) != 5 {
		t.Errorf("another room's draws were filtered: %v", got)
	}
}

func TestSQLTagFilterBoostStaysInside(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 4, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	tagTracks(t, st, "rock", false, ids[0], ids[1])
	tagTracks(t, st, "party", false, ids[1], ids[2])
	setFilter(t, s, roomID, TagFilter{Only: []string{"rock"}})
	boost := Season{Tags: []string{"party"}, Boost: true}
	tr, ok, err := s.Draw(ctx, roomID, DrawOpts{Season: boost}, time.Now())
	if err != nil || !ok || tr.ID != ids[1] {
		t.Fatalf("boosted draw %v %v %v, want the tagged track inside the filter", tr.ID, ok, err)
	}
	tr, ok, err = s.Draw(ctx, roomID, DrawOpts{Season: boost, ExcludeTracks: []int64{ids[1]}}, time.Now())
	if err != nil || !ok || tr.ID != ids[0] {
		t.Fatalf("fallback draw %v %v %v, want the rest of the filter", tr.ID, ok, err)
	}
}

func TestSQLTagFilterCycle(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 4, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	tagTracks(t, st, "rock", false, ids[0])
	tagTracks(t, st, "jazz", false, ids[1])
	setFilter(t, s, roomID, TagFilter{Only: []string{"rock"}})
	for i := range 3 {
		tr, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
		if err != nil || !ok || tr.ID != ids[0] {
			t.Fatalf("draw %d: %v %v %v", i, tr.ID, ok, err)
		}
		playOut(t, s, roomID, tr)
	}
	if c := cycleOf(t, st, roomID); c != 3 {
		t.Fatalf("cycle %d, want 3", c)
	}
	setFilter(t, s, roomID, TagFilter{Only: []string{"rock", "jazz"}})
	tr, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
	if err != nil || !ok || tr.ID != ids[1] {
		t.Fatalf("widened draw %v %v %v, want the newly allowed track in this cycle", tr.ID, ok, err)
	}
	if c := cycleOf(t, st, roomID); c != 3 {
		t.Fatalf("widening rolled the cycle to %d", c)
	}
}

func TestSQLTagFilterNothingMatches(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 3, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	if err := st.CreateTag(ctx, "empty", false, 1); err != nil {
		t.Fatal(err)
	}
	tagTracks(t, st, "rock", false, ids[0])
	setFilter(t, s, roomID, TagFilter{Only: []string{"empty"}})
	for range 3 {
		if _, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now()); ok || err != nil {
			t.Fatalf("empty filter drew: ok=%v err=%v", ok, err)
		}
	}
	if c := cycleOf(t, st, roomID); c != 1 {
		t.Fatalf("cycle rolled to %d with nothing matching", c)
	}
	out, filtered, err := s.Unfit(ctx, roomID, ids, Season{})
	if err != nil || len(out) != 0 || !slices.Equal(filtered, ids) {
		t.Fatalf("unfit %v %v %v", out, filtered, err)
	}
}

func TestSQLTagFilterRoundTrip(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 1, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	tagTracks(t, st, "rock", false, ids[0])
	tagTracks(t, st, "loud", false, ids[0])
	_, _, err := s.SetTagFilter(ctx, roomID, TagFilter{Only: []string{"rock", "nope"}}, Season{}, nil, time.Now())
	var unknown ErrUnknownTag
	if !errors.As(err, &unknown) || unknown.Tag != "nope" {
		t.Fatalf("unknown tag: %v", err)
	}
	if f, err := s.TagFilter(ctx, roomID); err != nil || len(f.Only)+len(f.Never) != 0 {
		t.Fatalf("failed set left %v %v", f, err)
	}
	setFilter(t, s, roomID, TagFilter{Only: []string{"rock"}, Never: []string{"loud"}})
	old, n, err := s.SetTagFilter(ctx, roomID, TagFilter{Only: []string{"rock"}}, Season{}, nil, time.Now())
	if err != nil || !slices.Equal(old.Never, []string{"loud"}) || n != 1 {
		t.Fatalf("replaced %v matching %d: %v", old, n, err)
	}
	f, err := s.TagFilter(ctx, roomID)
	if err != nil || !slices.Equal(f.Only, []string{"rock"}) || len(f.Never) != 0 {
		t.Fatalf("filter %v %v", f, err)
	}
}
