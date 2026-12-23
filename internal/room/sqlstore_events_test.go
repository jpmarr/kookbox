package room

import (
	"context"
	"errors"
	"maps"
	"reflect"
	"slices"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/theme"
)

func md(m time.Month, d int) theme.MonthDay { return theme.MonthDay{Month: m, Day: d} }

func tagTracks(t *testing.T, st *store.Store, tag string, seasonal bool, ids ...int64) {
	t.Helper()
	ctx := context.Background()
	if err := st.CreateTag(ctx, tag, seasonal, 1); err != nil && !errors.Is(err, store.ErrTagExists) {
		t.Fatal(err)
	}
	targets := make([]store.RateTarget, 0, len(ids))
	for _, id := range ids {
		targets = append(targets, store.RateTarget{TrackSource: "local", TrackID: id})
	}
	if _, err := st.ApplyTags(ctx, targets, []string{tag}, nil, 1); err != nil {
		t.Fatal(err)
	}
}

func drawAll(t *testing.T, s *SQLStore, roomID int64, season Season) []int64 {
	t.Helper()
	ctx := context.Background()
	var got []int64
	for {
		tr, ok, err := s.Draw(ctx, roomID, DrawOpts{Season: season, ExcludeTracks: got}, time.Now())
		if err != nil {
			t.Fatal(err)
		}
		if !ok {
			slices.Sort(got)
			return got
		}
		got = append(got, tr.ID)
	}
}

func TestSQLSeasonalTagsDrawOnlyInSeason(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 5, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	tagTracks(t, st, "xmas", true, ids[0])
	tagTracks(t, st, "winter", true, ids[1])
	tagTracks(t, st, "party", false, ids[1], ids[2])
	for name, c := range map[string]struct {
		season Season
		want   []int64
	}{
		"off season":           {Season{}, ids[2:]},
		"event tag":            {Season{Tags: []string{"xmas"}}, []int64{ids[0], ids[2], ids[3], ids[4]}},
		"either seasonal tag":  {Season{Tags: []string{"winter"}}, ids[1:]},
		"ordinary tag unlocks": {Season{Tags: []string{"party"}}, ids[2:]},
		"boost with stock":     {Season{Tags: []string{"xmas"}, Boost: true}, []int64{ids[0], ids[2], ids[3], ids[4]}},
	} {
		if got := drawAll(t, s, roomID, c.season); !slices.Equal(got, c.want) {
			t.Errorf("%s: drew %v, want %v", name, got, c.want)
		}
	}
	out, filtered, err := s.Unfit(ctx, roomID, ids, Season{Tags: []string{"xmas", "party"}})
	if err != nil || !slices.Equal(out, []int64{ids[1]}) || len(filtered) != 0 {
		t.Fatalf("unfit %v %v %v", out, filtered, err)
	}
}

func TestSQLBoostPrefersTaggedTracks(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 6, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	tagTracks(t, st, "xmas", true, ids[5])
	tagTracks(t, st, "party", false, ids[4])
	got := map[int64]bool{}
	for range 2 {
		tr, ok, err := s.Draw(ctx, roomID, DrawOpts{Season: Season{Tags: []string{"xmas", "party"}, Boost: true}, ExcludeTracks: slices.Collect(maps.Keys(got))}, time.Now())
		if err != nil || !ok {
			t.Fatalf("boosted draw %v %v", ok, err)
		}
		got[tr.ID] = true
	}
	if !got[ids[4]] || !got[ids[5]] {
		t.Fatalf("boosted draws %v, want the seasonal and the ordinary tagged track", got)
	}
}

func TestSQLOutOfSeasonTracksDoNotHoldTheCycle(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 2, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	tagTracks(t, st, "xmas", true, ids[0])
	for i := range 3 {
		tr, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
		if err != nil || !ok || tr.ID != ids[1] {
			t.Fatalf("draw %d: %v %v %v", i, tr.ID, ok, err)
		}
		playOut(t, s, roomID, tr)
	}
	if c := cycleOf(t, st, roomID); c != 3 {
		t.Fatalf("cycle %d, want 3", c)
	}
	tagTracks(t, st, "xmas", true, ids[1])
	for range 3 {
		if _, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now()); ok || err != nil {
			t.Fatalf("wholly out-of-season library drew: ok=%v err=%v", ok, err)
		}
	}
	if c := cycleOf(t, st, roomID); c != 3 {
		t.Fatalf("cycle rolled to %d with nothing in season", c)
	}
}

func TestSQLEventsRoundTrip(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	s := NewSQLStore(st)
	ctx := context.Background()
	from := time.UnixMilli(time.Now().UnixMilli())
	once := StoredEvent{
		ID: "party", Name: "Party", Priority: -3, Enabled: true, Patch: []byte(`{"color.accent":"#FF112233"}`),
		Fx: []string{"snow"}, SeasonTags: []string{"xmas"}, SeasonShare: 40, Limit: theme.Limit{Filter: TagFilter{Only: []string{}, Never: []string{}}},
		Schedule: theme.Schedule{From: from, Until: from.Add(time.Hour)},
	}
	yearly := StoredEvent{ID: "xmas", Patch: []byte(`{}`), Fx: []string{}, SeasonTags: []string{}, Limit: theme.Limit{Filter: TagFilter{Only: []string{}, Never: []string{}}},
		Schedule: theme.Schedule{Yearly: &theme.Window{Start: md(time.December, 1), End: md(time.December, 26)}}}
	for _, e := range []StoredEvent{once, yearly} {
		if err := s.PutEvent(ctx, roomID, e, "", time.Now()); err != nil {
			t.Fatal(err)
		}
	}
	got, err := s.Events(ctx, roomID)
	if err != nil || !reflect.DeepEqual(got, []StoredEvent{once, yearly}) {
		t.Fatalf("events %+v %v", got, err)
	}
	once.Priority = 9
	if err := s.PutEvent(ctx, roomID, once, "", time.Now()); err != nil {
		t.Fatal(err)
	}
	if got, _ := s.Events(ctx, roomID); len(got) != 2 || got[0].Priority != 9 {
		t.Fatalf("after replace %+v", got)
	}
	if ok, err := s.DeleteEvent(ctx, roomID, "party"); !ok || err != nil {
		t.Fatalf("delete %v %v", ok, err)
	}
	if ok, err := s.DeleteEvent(ctx, roomID, "party"); ok || err != nil {
		t.Fatalf("delete again %v %v", ok, err)
	}
}

func TestSQLBoostSurvivesACycleRoll(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 4, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	tagTracks(t, st, "xmas", true, ids[3])
	boosted := DrawOpts{Season: Season{Tags: []string{"xmas"}, Boost: true}}
	for cycle := int64(1); cycle <= 3; cycle++ {
		tr, ok, err := s.Draw(ctx, roomID, boosted, time.Now())
		if err != nil || !ok || tr.ID != ids[3] {
			t.Fatalf("cycle %d opened with %v %v %v", cycle, tr.ID, ok, err)
		}
		playOut(t, s, roomID, tr)
		for range 3 {
			tr, ok, err := s.Draw(ctx, roomID, boosted, time.Now())
			if err != nil || !ok {
				t.Fatalf("cycle %d: %v %v", cycle, ok, err)
			}
			playOut(t, s, roomID, tr)
		}
		if c := cycleOf(t, st, roomID); c != cycle {
			t.Fatalf("cycle %d, want %d", c, cycle)
		}
	}
}

func TestSQLInstallPackOnce(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	other := createRoom(t, st, "o")
	s := NewSQLStore(st)
	ctx := context.Background()
	pack := StoredEvent{ID: "xmas", Name: "Xmas", Priority: 10, Enabled: true, Patch: []byte(`{}`), Fx: []string{"snow"},
		SeasonTags: []string{"xmas"}, SeasonShare: 40, Limit: theme.Limit{Filter: TagFilter{Only: []string{}, Never: []string{}}},
		Schedule: theme.Schedule{Yearly: &theme.Window{Start: md(time.December, 1), End: md(time.January, 1)}}}

	broken := pack
	broken.Patch = []byte(`{`)
	if err := s.InstallPack(ctx, roomID, broken, time.Now()); err == nil {
		t.Fatal("installed a broken patch")
	}
	for range 2 {
		if err := s.InstallPack(ctx, roomID, pack, time.Now()); err != nil {
			t.Fatal(err)
		}
	}
	managed := pack
	managed.Managed = true
	if got, err := s.Events(ctx, roomID); err != nil || !reflect.DeepEqual(got, []StoredEvent{managed}) {
		t.Fatalf("after install %+v %v", got, err)
	}
	moved := managed
	moved.Patch = []byte(`{"color.accent":"#FF112233"}`)
	if err := s.SetTheme(ctx, roomID, "minimal", []byte(`{}`), "", time.Now(), []StoredEvent{moved}); err != nil {
		t.Fatal(err)
	}
	if got, _ := s.Events(ctx, roomID); !reflect.DeepEqual(got, []StoredEvent{moved}) {
		t.Fatalf("after following the skin %+v", got)
	}
	if err := s.SetTheme(ctx, roomID, "neo-gel", []byte(`not json`), "", time.Now(), []StoredEvent{managed}); err == nil {
		t.Fatal("saved a broken theme")
	}
	if got, _ := s.Events(ctx, roomID); !reflect.DeepEqual(got, []StoredEvent{moved}) {
		t.Fatalf("a failed theme save moved the pack %+v", got)
	}
	if err := s.PutEvent(ctx, roomID, pack, "", time.Now()); err != nil {
		t.Fatal(err)
	}
	if got, _ := s.Events(ctx, roomID); len(got) != 1 || got[0].Managed {
		t.Fatalf("an owner edit stayed managed %+v", got)
	}
	if ok, err := s.DeleteEvent(ctx, roomID, "xmas"); !ok || err != nil {
		t.Fatalf("delete %v %v", ok, err)
	}
	if err := s.InstallPack(ctx, roomID, pack, time.Now()); err != nil {
		t.Fatal(err)
	}
	if got, _ := s.Events(ctx, roomID); len(got) != 0 {
		t.Fatalf("a deleted pack came back: %+v", got)
	}

	own := pack
	own.Name, own.Fx = "Ours", []string{}
	if err := s.PutEvent(ctx, other, own, "", time.Now()); err != nil {
		t.Fatal(err)
	}
	if err := s.InstallPack(ctx, other, pack, time.Now()); err != nil {
		t.Fatal(err)
	}
	if got, _ := s.Events(ctx, other); len(got) != 1 || got[0].Name != "Ours" || got[0].Managed {
		t.Fatalf("pack overwrote the owner's event: %+v", got)
	}
}
