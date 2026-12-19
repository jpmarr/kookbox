package room

import (
	"context"
	"slices"
	"testing"
	"testing/synctest"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/theme"
)

func onceEvent(id string, priority int32, from, until time.Duration, patch string, fx ...string) *kookboxv1.RoomEvent {
	now := time.Now()
	return &kookboxv1.RoomEvent{
		Id: id, Name: id, Priority: priority, Enabled: true, PatchJson: patch, Fx: fx,
		Schedule: &kookboxv1.RoomEvent_Once{Once: &kookboxv1.EventSpan{
			StartsAtUnixMs: now.Add(from).UnixMilli(), EndsAtUnixMs: now.Add(until).UnixMilli(),
		}},
	}
}

func yearly(sm, sd, em, ed uint32) *kookboxv1.RoomEvent_Yearly {
	return &kookboxv1.RoomEvent_Yearly{Yearly: &kookboxv1.YearlyWindow{
		Start: &kookboxv1.MonthDay{Month: sm, Day: sd}, End: &kookboxv1.MonthDay{Month: em, Day: ed},
	}}
}

func (f *pollFixture) putEvent(user string, ev *kookboxv1.RoomEvent) *kookboxv1.Error {
	_, e := f.r.PutRoomEvent(context.Background(), auth.Principal{UserID: user}, &kookboxv1.PutRoomEvent{Event: ev})
	return e
}

func (f *pollFixture) mustPutEvent(t *testing.T, ev *kookboxv1.RoomEvent) {
	t.Helper()
	if e := f.putEvent("own", ev); e != nil {
		t.Fatalf("put %s: %v", ev.GetId(), e)
	}
}

func (f *pollFixture) lastTheme(t *testing.T) *kookboxv1.ResolvedTheme {
	t.Helper()
	ths := f.themeEvents()
	if len(ths) == 0 {
		t.Fatal("no ThemeChanged")
	}
	return ths[len(ths)-1]
}

func (f *pollFixture) upcomingTracks(t *testing.T) []int64 {
	t.Helper()
	var ids []int64
	if !f.r.do(func() {
		for _, e := range f.r.upcoming {
			ids = append(ids, e.Track.ID)
		}
	}) {
		t.Fatal("room closed")
	}
	return ids
}

func after(d time.Duration) {
	time.Sleep(d)
	synctest.Wait()
}

func TestEventStartsAndRevertsDuringSession(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		base := f.snapshot(t).GetTheme()
		f.mustPutEvent(t, onceEvent("party", 0, 10*time.Minute, 20*time.Minute, `{"color.accent":"#FFD54A"}`, "snow"))
		synctest.Wait()
		if n := len(f.themeEvents()); n != 0 {
			t.Fatalf("%d theme changes before the event", n)
		}

		after(10*time.Minute + time.Second)
		on := f.lastTheme(t)
		if on.GetActiveEventId() != "party" || token(on, "color.accent") != "#FFFFD54A" || !slices.Equal(on.GetFx(), []string{"snow"}) {
			t.Fatalf("event theme %v", on)
		}
		if on.GetRoomTokensJson() != base.GetRoomTokensJson() {
			t.Fatalf("room tokens changed to %s", on.GetRoomTokensJson())
		}
		checkModel(t, f.r, f.sub)

		after(10 * time.Minute)
		ths := f.themeEvents()
		if len(ths) != 2 {
			t.Fatalf("%d theme changes, want on and off", len(ths))
		}
		off := ths[1]
		if off.GetActiveEventId() != "" || len(off.GetFx()) != 0 || token(off, "color.accent") != token(base, "color.accent") {
			t.Fatalf("reverted theme %v, base %v", off, base)
		}
		checkModel(t, f.r, f.sub)

		after(48 * time.Hour)
		if n := len(f.themeEvents()); n != 2 {
			t.Fatalf("%d theme changes after a one-off event ended", n)
		}
	})
}

func TestOverlappingEventsMergeByPriority(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		f.mustPutEvent(t, onceEvent("low", 1, time.Minute, 30*time.Minute, `{"color.accent":"#FF0000","radius.tile":4}`, "snow"))
		f.mustPutEvent(t, onceEvent("high", 5, 10*time.Minute, 20*time.Minute, `{"color.accent":"#66CCFF"}`, "glow"))

		after(5 * time.Minute)
		th := f.lastTheme(t)
		if th.GetActiveEventId() != "low" || token(th, "color.accent") != "#FFFF0000" {
			t.Fatalf("low only: %v", th)
		}
		after(10 * time.Minute)
		th = f.lastTheme(t)
		if th.GetActiveEventId() != "high" || token(th, "color.accent") != "#FF66CCFF" || token(th, "radius.tile") != 4.0 ||
			!slices.Equal(th.GetFx(), []string{"glow", "snow"}) {
			t.Fatalf("both: %v", th)
		}
		after(10 * time.Minute)
		th = f.lastTheme(t)
		if th.GetActiveEventId() != "low" || token(th, "color.accent") != "#FFFF0000" || !slices.Equal(th.GetFx(), []string{"snow"}) {
			t.Fatalf("low again: %v", th)
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestYearlyEventFollowsTheRoomTimeZone(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, func(m *memStore) { m.policies.TimeZone = "Pacific/Auckland" })
		ev := &kookboxv1.RoomEvent{Id: "second", Enabled: true, PatchJson: `{"color.accent":"#A0E0FF"}`, Schedule: yearly(1, 2, 1, 2)}
		f.mustPutEvent(t, ev)
		nz, _ := time.LoadLocation("Pacific/Auckland")
		start := time.Date(time.Now().In(nz).Year(), 1, 2, 0, 0, 0, 0, nz)

		after(time.Until(start) - time.Minute)
		if n := len(f.themeEvents()); n != 0 {
			t.Fatalf("started early: %v", f.themeEvents())
		}
		after(2 * time.Minute)
		if th := f.lastTheme(t); th.GetActiveEventId() != "second" {
			t.Fatalf("not started at Auckland midnight: %v", th)
		}

		if _, e := f.r.SetRoomTimeZone(context.Background(), auth.Principal{UserID: "own"}, &kookboxv1.SetRoomTimeZone{TimeZone: "UTC"}); e != nil {
			t.Fatal(e)
		}
		synctest.Wait()
		if th := f.lastTheme(t); th.GetActiveEventId() != "" {
			t.Fatalf("still active after moving to UTC, where it is January 1: %v", th)
		}
		utcStart := time.Date(start.Year(), 1, 2, 0, 0, 0, 0, time.UTC)
		after(time.Until(utcStart) + time.Second)
		if th := f.lastTheme(t); th.GetActiveEventId() != "second" {
			t.Fatalf("not started at UTC midnight: %v", th)
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestEventEditsDeletesAndList(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		ev := onceEvent("party", 0, -time.Minute, time.Hour, `{"color.accent":"#FFD54A"}`)
		ev.Enabled = false
		f.mustPutEvent(t, ev)
		synctest.Wait()
		if n := len(f.themeEvents()); n != 0 {
			t.Fatalf("a disabled event changed the theme: %v", f.themeEvents())
		}

		ev.Enabled = true
		f.mustPutEvent(t, ev)
		synctest.Wait()
		if th := f.lastTheme(t); th.GetActiveEventId() != "party" {
			t.Fatalf("enabled event %v", th)
		}
		ev.PatchJson = `{"color.accent":"#FFB04A"}`
		f.mustPutEvent(t, ev)
		synctest.Wait()
		if th := f.lastTheme(t); token(th, "color.accent") != "#FFFFB04A" {
			t.Fatalf("edited active event %v", th)
		}

		res, e := f.r.ListRoomEvents(context.Background(), auth.Principal{UserID: "own"}, &kookboxv1.ListRoomEvents{})
		if e != nil || len(res.GetEvents()) != 1 || !slices.Equal(res.GetActiveIds(), []string{"party"}) ||
			res.GetEvents()[0].GetPatchJson() != `{"color.accent":"#FFB04A"}` {
			t.Fatalf("list %v %v", res, e)
		}

		if _, e := f.r.DeleteRoomEvent(context.Background(), auth.Principal{UserID: "own"}, &kookboxv1.DeleteRoomEvent{Id: "nope"}); code(e) != invalid {
			t.Fatalf("delete unknown: %v", e)
		}
		if _, e := f.r.DeleteRoomEvent(context.Background(), auth.Principal{UserID: "own"}, &kookboxv1.DeleteRoomEvent{Id: "party"}); e != nil {
			t.Fatal(e)
		}
		synctest.Wait()
		if th := f.lastTheme(t); th.GetActiveEventId() != "" {
			t.Fatalf("deleted event still applies: %v", th)
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestPutRoomEventValidation(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		ok := func() *kookboxv1.RoomEvent { return onceEvent("e", 0, time.Minute, time.Hour, `{}`) }
		if e := f.putEvent("amy", ok()); code(e) != denied {
			t.Fatalf("listener: %v", e)
		}
		for name, mut := range map[string]func(*kookboxv1.RoomEvent){
			"bad id":        func(e *kookboxv1.RoomEvent) { e.Id = "Party!" },
			"unknown token": func(e *kookboxv1.RoomEvent) { e.PatchJson = `{"nope":1}` },
			"bad colour":    func(e *kookboxv1.RoomEvent) { e.PatchJson = `{"color.accent":"red"}` },
			"unknown fx":    func(e *kookboxv1.RoomEvent) { e.Fx = []string{"sparkle"} },
			"share":         func(e *kookboxv1.RoomEvent) { e.SeasonShare = 101 },
			"tag":           func(e *kookboxv1.RoomEvent) { e.SeasonTags = []string{""} },
			"priority":      func(e *kookboxv1.RoomEvent) { e.Priority = 5000 },
			"no schedule":   func(e *kookboxv1.RoomEvent) { e.Schedule = nil },
			"backwards": func(e *kookboxv1.RoomEvent) {
				e.GetOnce().EndsAtUnixMs = e.GetOnce().GetStartsAtUnixMs()
			},
			"leap day": func(e *kookboxv1.RoomEvent) { e.Schedule = yearly(2, 29, 3, 1) },
			"april 31": func(e *kookboxv1.RoomEvent) { e.Schedule = yearly(4, 31, 5, 1) },
		} {
			ev := ok()
			mut(ev)
			if e := f.putEvent("own", ev); code(e) != invalid {
				t.Errorf("%s: %v", name, e)
			}
		}
		if n := len(f.store.events); n != 0 {
			t.Fatalf("%d events stored after rejected puts", n)
		}
		blank := ok()
		blank.PatchJson = "  "
		f.mustPutEvent(t, blank)
		if got := string(f.store.events[0].Patch); got != "{}" {
			t.Fatalf("blank patch stored as %q", got)
		}
	})
}

func TestSkinChangeRecompilesEvents(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		f.mustPutEvent(t, onceEvent("snowy", 0, -time.Minute, time.Hour, `{"radius.tile":3}`, "snow"))
		synctest.Wait()
		if th := f.lastTheme(t); !slices.Equal(th.GetFx(), []string{"snow"}) {
			t.Fatalf("neo-gel %v", th)
		}
		if e := f.setTheme("own", "minimal", `{}`); e != nil {
			t.Fatal(e)
		}
		synctest.Wait()
		th := f.lastTheme(t)
		if th.GetSkinId() != "minimal" || th.GetActiveEventId() != "snowy" || len(th.GetFx()) != 0 || token(th, "radius.tile") != 3.0 {
			t.Fatalf("minimal %v", th)
		}
		checkModel(t, f.r, f.sub)
	})
}

func seasonal(tag string, ids ...int64) func(*memStore) {
	return func(m *memStore) {
		m.seasonal[tag] = true
		for _, id := range ids {
			m.tags[id] = append(m.tags[id], tag)
		}
	}
}

func TestSeasonalTracksJoinTheFillerDuringTheirEvent(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, seasonal("xmas", 2, 3))
		if up := f.upcomingTracks(t); slices.Contains(up, 2) || slices.Contains(up, 3) {
			t.Fatalf("out-of-season tracks queued: %v", up)
		}
		before := f.upcomingTracks(t)
		ev := onceEvent("xmas", 0, 10*time.Minute, 20*time.Minute, `{}`)
		ev.SeasonTags, ev.SeasonShare = []string{"xmas"}, 100
		f.mustPutEvent(t, ev)

		after(10*time.Minute + time.Second)
		up := f.upcomingTracks(t)
		if !slices.Equal(up[:seasonKeep], before[:seasonKeep]) || up[seasonKeep] != 2 {
			t.Fatalf("during the event %v (before %v): want the first %d kept and a seasonal track next", up, before, seasonKeep)
		}
		checkModel(t, f.r, f.sub)
		res, e := f.r.Request(context.Background(), auth.Principal{UserID: "own"},
			&kookboxv1.Request{Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: "3"}}})
		if e != nil {
			t.Fatal(e)
		}
		req := res.GetEntryIds()[0]

		after(10 * time.Minute)
		up = f.upcomingTracks(t)
		if slices.Contains(up, 2) {
			t.Fatalf("seasonal filler still queued after the event: %v", up)
		}
		if !slices.Contains(stateOf(t, f.r).upcoming, req) {
			t.Fatalf("the request for a seasonal track was dropped: %v", stateOf(t, f.r).upcoming)
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestTagsChangedReseasonsAndReloadsEvents(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		up := f.upcomingTracks(t)
		f.store.mu.Lock()
		f.store.seasonal["xmas"] = true
		f.store.tags[up[0]] = []string{"xmas"}
		f.store.events = append(f.store.events, StoredEvent{ID: "later", Name: "Later", Enabled: true, Patch: []byte("{}"),
			SeasonTags: []string{"xmas"}, Schedule: theme.Schedule{From: time.Now().Add(time.Hour), Until: time.Now().Add(2 * time.Hour)}})
		f.store.mu.Unlock()
		f.r.TagsChanged()
		synctest.Wait()
		if now := f.upcomingTracks(t); slices.Contains(now, up[0]) {
			t.Fatalf("track whose tag turned seasonal stays queued: %v", now)
		}
		res, e := f.r.ListRoomEvents(context.Background(), auth.Principal{UserID: "own"}, &kookboxv1.ListRoomEvents{})
		if e != nil || len(res.GetEvents()) != 1 || res.GetEvents()[0].GetId() != "later" {
			t.Fatalf("events not reloaded: %v %v", res, e)
		}
		f.sub.mu.Lock()
		n := f.sub.tagsChanged
		f.sub.mu.Unlock()
		if n != 1 {
			t.Fatalf("TagsChanged sent %d times", n)
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestBoostedOrdinaryTagDoesNotUnlockASeasonalOne(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, func(m *memStore) {
			seasonal("xmas", 2)(m)
			m.tags[2] = append(m.tags[2], "party")
			m.tags[3] = []string{"party"}
		})
		ev := onceEvent("party", 0, 10*time.Minute, 20*time.Minute, `{}`)
		ev.SeasonTags, ev.SeasonShare = []string{"party"}, 100
		f.mustPutEvent(t, ev)
		after(10*time.Minute + time.Second)
		up := f.upcomingTracks(t)
		if slices.Contains(up, 2) {
			t.Fatalf("a party event unlocked an xmas track: %v", up)
		}
		if !slices.Contains(up, 3) {
			t.Fatalf("the boosted ordinary tag's track isn't queued: %v", up)
		}
		checkModel(t, f.r, f.sub)
	})
}

func activeXmas(until time.Duration) func(*memStore) {
	return func(m *memStore) {
		m.events = append(m.events, StoredEvent{
			ID: "xmas", Enabled: true, Patch: []byte(`{}`), SeasonTags: []string{"xmas"},
			Schedule: theme.Schedule{From: time.Now().Add(-time.Minute), Until: time.Now().Add(until)},
		})
	}
}

func TestSeasonOpeningFillsAnEmptyQueue(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, seasonal("xmas", 2, 3, 4, 5, 6, 7, 8))
		if up := f.upcomingTracks(t); len(up) != 0 {
			t.Fatalf("out-of-season library queued %v", up)
		}
		ev := onceEvent("xmas", 0, -time.Minute, time.Hour, `{}`)
		ev.SeasonTags = []string{"xmas"}
		f.mustPutEvent(t, ev)
		synctest.Wait()
		if up := f.upcomingTracks(t); len(up) != 3 {
			t.Fatalf("queue %v after the season opened", up)
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestSeasonEndKeepsRequestsByOneArtistApart(t *testing.T) {
	for name, c := range map[string]struct {
		seasonal []int64
		between  int64
		moved    bool
	}{
		"a spare filler moves up":          {[]int64{2, 3}, 4, true},
		"the old filler stays if none can": {[]int64{2, 3, 4}, 2, false},
	} {
		t.Run(name, func(t *testing.T) {
			synctest.Test(t, func(t *testing.T) {
				f := quotaRoomN(t, func(m *memStore) {
					m.remove(7)
					m.remove(8)
					m.setArtist(9, 5, 6)
					seasonal("xmas", c.seasonal...)(m)
					activeXmas(10 * time.Minute)(m)
				}, 5)
				for _, id := range []string{"5", "6"} {
					if _, e := f.r.Request(context.Background(), auth.Principal{UserID: "own"},
						&kookboxv1.Request{Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: id}}}); e != nil {
						t.Fatal(e)
					}
				}
				if up := f.upcomingTracks(t); !slices.Equal(up, []int64{5, 2, 6, 3, 4}) {
					t.Fatalf("before the season ends %v", up)
				}
				keyOf4 := stateOf(t, f.r).upcoming[4]
				after(10 * time.Minute)
				up := f.upcomingTracks(t)
				if len(up) < 3 || up[0] != 5 || up[1] != c.between || up[2] != 6 {
					t.Fatalf("after the season ended %v, want 5, %d, 6", up, c.between)
				}
				if c.moved && stateOf(t, f.r).upcoming[1] != keyOf4 {
					t.Fatal("the spare filler was redrawn instead of moved")
				}
				checkModel(t, f.r, f.sub)
			})
		})
	}
}
