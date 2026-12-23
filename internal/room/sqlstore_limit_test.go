package room

import (
	"context"
	"errors"
	"slices"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/theme"
)

func TestSQLEventFilterCombinesWithTheRooms(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 6, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	tagTracks(t, st, "party", false, ids[0], ids[1])
	tagTracks(t, st, "xmas", true, ids[2], ids[3], ids[4])
	tagTracks(t, st, "loud", false, ids[1], ids[3])
	tagTracks(t, st, "slow", false, ids[4])
	setFilter(t, s, roomID, TagFilter{Only: []string{"party"}, Never: []string{"loud"}})
	for name, c := range map[string]struct {
		filter TagFilter
		want   []int64
	}{
		"no event filter":      {TagFilter{}, ids[:1]},
		"only replaces":        {TagFilter{Only: []string{"xmas"}}, []int64{ids[2], ids[4]}},
		"never adds":           {TagFilter{Only: []string{"xmas"}, Never: []string{"slow"}}, ids[2:3]},
		"never keeps the only": {TagFilter{Never: []string{"party"}}, nil},
	} {
		season := Season{Filter: c.filter}
		if got := drawAll(t, s, roomID, season); !slices.Equal(got, c.want) {
			t.Errorf("%s: drew %v, want %v", name, got, c.want)
		}
		if n, err := s.FilterMatches(ctx, roomID, season, nil, time.Now()); err != nil || n != len(c.want) {
			t.Errorf("%s: matches %d %v", name, n, err)
		}
		out, filtered, err := s.Unfit(ctx, roomID, ids, season)
		if err != nil {
			t.Fatal(err)
		}
		var fit []int64
		for _, id := range ids {
			if !slices.Contains(out, id) && !slices.Contains(filtered, id) {
				fit = append(fit, id)
			}
		}
		if !slices.Equal(fit, c.want) {
			t.Errorf("%s: fit %v, want %v", name, fit, c.want)
		}
	}
	boosted := Season{Tags: []string{"slow"}, Boost: true, Filter: TagFilter{Only: []string{"xmas"}}}
	for range 10 {
		if tr, ok, err := s.Draw(ctx, roomID, DrawOpts{Season: boosted}, time.Now()); err != nil || !ok || tr.ID != ids[4] {
			t.Fatalf("boosted draw %v %v %v, want the boosted tag's track", tr.ID, ok, err)
		}
	}
	if out, err := s.Outside(ctx, ids, TagFilter{Only: []string{"xmas"}, Never: []string{"slow"}}); err != nil ||
		!slices.Equal(out, []int64{ids[0], ids[1], ids[4], ids[5]}) {
		t.Errorf("outside %v %v", out, err)
	}
}

func TestSQLPutEventNeedsKnownFilterTags(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	s := NewSQLStore(st)
	ctx := context.Background()
	ev := StoredEvent{ID: "e", Patch: []byte(`{}`), Limit: theme.Limit{Filter: TagFilter{Never: []string{"loud"}}, Library: true, SearchOnly: true},
		Schedule: theme.Schedule{Yearly: &theme.Window{Start: md(time.May, 1), End: md(time.May, 2)}}}
	var unknown ErrUnknownTag
	if err := s.PutEvent(ctx, roomID, ev, "", time.Now()); !errors.As(err, &unknown) || unknown.Tag != "loud" {
		t.Fatalf("unknown tag: %v", err)
	}
	if err := st.CreateTag(ctx, "loud", false, 1); err != nil {
		t.Fatal(err)
	}
	if err := s.PutEvent(ctx, roomID, ev, "", time.Now()); err != nil {
		t.Fatal(err)
	}
	got, err := s.Events(ctx, roomID)
	if err != nil || len(got) != 1 {
		t.Fatalf("events %v %v", got, err)
	}
	if l := got[0].Limit; !l.Filter.Equal(ev.Limit.Filter) || !l.Library || !l.SearchOnly {
		t.Fatalf("limit %+v", l)
	}
}
