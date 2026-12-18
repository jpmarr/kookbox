package room

import (
	"context"
	"reflect"
	"slices"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/theme"
)

func md(m time.Month, d int) theme.MonthDay { return theme.MonthDay{Month: m, Day: d} }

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

func TestSQLSeasonalTracksDrawOnlyInSeason(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	other := createRoom(t, st, "o")
	ids := addTracks(t, st, 4, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	for _, r := range []int64{roomID, other} {
		if _, _, err := s.Load(ctx, r); err != nil {
			t.Fatal(err)
		}
	}
	xmas := &theme.Window{Start: md(time.December, 20), End: md(time.January, 2)}
	if err := s.SetTrackSeasons(ctx, roomID, ids[0], []TrackSeason{{Tag: "xmas"}}); err != nil {
		t.Fatal(err)
	}
	if err := s.SetTrackSeasons(ctx, roomID, ids[1], []TrackSeason{{Window: xmas}, {Tag: "party"}}); err != nil {
		t.Fatal(err)
	}
	summer := md(time.July, 1)
	for name, c := range map[string]struct {
		season Season
		want   []int64
	}{
		"off season":       {Season{Today: summer}, ids[2:]},
		"event tag":        {Season{Today: summer, Tags: []string{"xmas"}}, []int64{ids[0], ids[2], ids[3]}},
		"other tag":        {Season{Today: summer, Tags: []string{"party"}}, ids[1:]},
		"window wraps":     {Season{Today: md(time.January, 1)}, ids[1:]},
		"window start":     {Season{Today: md(time.December, 20)}, ids[1:]},
		"window ended":     {Season{Today: md(time.January, 3)}, ids[2:]},
		"boost with stock": {Season{Today: summer, Tags: []string{"xmas"}, Boost: true}, []int64{ids[0], ids[2], ids[3]}},
	} {
		if got := drawAll(t, s, roomID, c.season); !slices.Equal(got, c.want) {
			t.Errorf("%s: drew %v, want %v", name, got, c.want)
		}
	}
	if got := drawAll(t, s, other, Season{Today: summer}); !slices.Equal(got, ids) {
		t.Errorf("another room's seasons leaked: %v", got)
	}

	out, err := s.OutOfSeason(ctx, roomID, ids, Season{Today: summer, Tags: []string{"xmas"}})
	if err != nil || !slices.Equal(out, []int64{ids[1]}) {
		t.Fatalf("out of season %v %v", out, err)
	}
	if ok, err := s.HasSeasonWindows(ctx, roomID); !ok || err != nil {
		t.Fatalf("windows %v %v", ok, err)
	}
	got, err := s.TrackSeasons(ctx, roomID, ids[1])
	if err != nil || len(got) != 2 || *got[0].Window != *xmas || got[1].Tag != "party" {
		t.Fatalf("seasons %+v %v", got, err)
	}
	if err := s.SetTrackSeasons(ctx, roomID, ids[1], nil); err != nil {
		t.Fatal(err)
	}
	if ok, _ := s.HasSeasonWindows(ctx, roomID); ok {
		t.Fatal("windows left after clearing")
	}
}

func TestSQLBoostPrefersActiveSeasonalTracks(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 6, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	if err := s.SetTrackSeasons(ctx, roomID, ids[5], []TrackSeason{{Tag: "xmas"}}); err != nil {
		t.Fatal(err)
	}
	for range 5 {
		tr, ok, err := s.Draw(ctx, roomID, DrawOpts{Season: Season{Today: md(time.July, 1), Tags: []string{"xmas"}, Boost: true}}, time.Now())
		if err != nil || !ok || tr.ID != ids[5] {
			t.Fatalf("boosted draw %v %v %v", tr.ID, ok, err)
		}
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
	if err := s.SetTrackSeasons(ctx, roomID, ids[0], []TrackSeason{{Tag: "xmas"}}); err != nil {
		t.Fatal(err)
	}
	off := Season{Today: md(time.July, 1)}
	for i := range 3 {
		tr, ok, err := s.Draw(ctx, roomID, DrawOpts{Season: off}, time.Now())
		if err != nil || !ok || tr.ID != ids[1] {
			t.Fatalf("draw %d: %v %v %v", i, tr.ID, ok, err)
		}
		playOut(t, s, roomID, tr)
	}
	if c := cycleOf(t, st, roomID); c != 3 {
		t.Fatalf("cycle %d, want 3", c)
	}

	if err := s.SetTrackSeasons(ctx, roomID, ids[1], []TrackSeason{{Tag: "xmas"}}); err != nil {
		t.Fatal(err)
	}
	for range 3 {
		if _, ok, err := s.Draw(ctx, roomID, DrawOpts{Season: off}, time.Now()); ok || err != nil {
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
		Fx: []string{"snow"}, SeasonTags: []string{"xmas"}, SeasonShare: 40,
		Schedule: theme.Schedule{From: from, Until: from.Add(time.Hour)},
	}
	yearly := StoredEvent{ID: "xmas", Patch: []byte(`{}`), Fx: []string{}, SeasonTags: []string{},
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
	if err := s.SetTrackSeasons(ctx, roomID, ids[3], []TrackSeason{{Tag: "xmas"}}); err != nil {
		t.Fatal(err)
	}
	boosted := DrawOpts{Season: Season{Today: md(time.July, 1), Tags: []string{"xmas"}, Boost: true}}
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
		SeasonTags: []string{"xmas"}, SeasonShare: 40,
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
