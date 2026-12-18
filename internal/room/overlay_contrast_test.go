package room

import (
	"context"
	"strings"
	"testing"
	"testing/synctest"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
)

func (f *pollFixture) eventsChanged() int {
	f.sub.mu.Lock()
	defer f.sub.mu.Unlock()
	return f.sub.eventsChanged
}

func (f *pollFixture) listEvents(t *testing.T) *kookboxv1.ListRoomEventsResult {
	t.Helper()
	res, e := f.r.ListRoomEvents(context.Background(), auth.Principal{UserID: "own"}, &kookboxv1.ListRoomEvents{})
	if e != nil {
		t.Fatal(e)
	}
	return res
}

func TestOverlappingEventsMayNotMakeTextUnreadable(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		f.mustPutEvent(t, onceEvent("grey", 1, time.Hour, 3*time.Hour, `{"color.balloon":"#AAAAAA"}`))
		e := f.putEvent("own", onceEvent("dark", 2, 2*time.Hour, 4*time.Hour, `{"color.onBalloon":"#555555"}`))
		if code(e) != invalid || !strings.HasPrefix(e.GetDetail(), "dark+grey: Dedications is 3.") {
			t.Fatalf("overlap: %v", e)
		}
		if len(f.store.events) != 1 {
			t.Fatalf("rejected event stored: %v", f.store.events)
		}
		apart := onceEvent("dark", 2, 5*time.Hour, 6*time.Hour, `{"color.onBalloon":"#555555"}`)
		f.mustPutEvent(t, apart)

		off := onceEvent("clash", 3, 0, time.Hour, `{"color.onBalloon":"#FFE066"}`)
		off.Enabled = false
		f.mustPutEvent(t, off)

		if e := f.setTheme("own", "", `{"color.balloon":"#555555"}`); code(e) != invalid ||
			!strings.Contains(e.GetDetail(), "dark: Dedications") || !strings.Contains(e.GetDetail(), "room: Dedications") {
			t.Fatalf("room theme clashing with an event: %v", e)
		}
		if f.store.themeSet {
			t.Fatal("rejected theme stored")
		}
	})
}

func TestStoredFailuresDoNotBlockOtherEdits(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, func(m *memStore) {
			m.themeSkin, m.themeTokens, m.themeSet = "neo-gel", []byte(`{"color.onBalloon":"#9A8020"}`), true
		})
		f.mustPutEvent(t, onceEvent("party", 0, time.Hour, 2*time.Hour, `{"color.accent":"#FFD54A"}`))
		if e := f.setTheme("own", "", `{"color.onBalloon":"#9A8020","radius.tile":20}`); e != nil {
			t.Fatalf("unrelated edit blocked by a stored failure: %v", e)
		}
		if e := f.setTheme("own", "", `{"color.onBalloon":"#FFE066"}`); code(e) != invalid {
			t.Fatalf("a worse ratio was accepted: %v", e)
		}
		if e := f.setTheme("own", "", `{}`); e != nil {
			t.Fatalf("repair: %v", e)
		}
	})
}

func TestOneOffEventsUseWallClockTimesInTheRoomZone(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, func(m *memStore) { m.policies.TimeZone = "" })
		if z := f.listEvents(t).GetTimeZone(); !strings.HasPrefix(z, "server time (") {
			t.Fatalf("server zone named %q", z)
		}
		if _, e := f.r.SetRoomTimeZone(context.Background(), auth.Principal{UserID: "own"}, &kookboxv1.SetRoomTimeZone{TimeZone: "Europe/London"}); e != nil {
			t.Fatal(e)
		}
		ev := &kookboxv1.RoomEvent{Id: "clocks", Enabled: true, PatchJson: `{}`,
			Schedule: &kookboxv1.RoomEvent_Once{Once: &kookboxv1.EventSpan{StartsLocal: "2027-03-28T01:30", EndsLocal: "2027-10-31T01:30"}}}
		f.mustPutEvent(t, ev)
		got := f.store.events[0].Schedule
		if want := time.Date(2027, 3, 28, 1, 0, 0, 0, time.UTC); !got.From.Equal(want) {
			t.Fatalf("skipped start %v, want the clock change %v", got.From.UTC(), want)
		}
		if want := time.Date(2027, 10, 31, 0, 30, 0, 0, time.UTC); !got.Until.Equal(want) {
			t.Fatalf("repeated end %v, want the first %v", got.Until.UTC(), want)
		}
		res := f.listEvents(t)
		span := res.GetEvents()[0].GetOnce()
		if res.GetTimeZone() != "Europe/London" || span.GetStartsLocal() != "2027-03-28T02:00" || span.GetEndsLocal() != "2027-10-31T01:30" {
			t.Fatalf("listed %v in %s", span, res.GetTimeZone())
		}
		ev.GetOnce().StartsLocal = "28/03/2027"
		if e := f.putEvent("own", ev); code(e) != invalid {
			t.Fatalf("bad local time: %v", e)
		}
	})
}

func TestEventEditsAreAnnounced(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		f.mustPutEvent(t, onceEvent("later", 0, time.Hour, 2*time.Hour, `{}`))
		synctest.Wait()
		if n := f.eventsChanged(); n != 1 {
			t.Fatalf("%d announcements after a put", n)
		}
		after(time.Hour + time.Second)
		if n := f.eventsChanged(); n != 2 {
			t.Fatalf("%d announcements after the event started", n)
		}
		if _, e := f.r.DeleteRoomEvent(context.Background(), auth.Principal{UserID: "own"}, &kookboxv1.DeleteRoomEvent{Id: "later"}); e != nil {
			t.Fatal(e)
		}
		synctest.Wait()
		if n := f.eventsChanged(); n != 3 {
			t.Fatalf("%d announcements after a delete", n)
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestEventPutsCanRefuseToReplaceAndDisablingIsAlwaysAllowed(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		f.mustPutEvent(t, onceEvent("party", 0, time.Hour, 2*time.Hour, `{"color.accent":"#FFD54A"}`))
		_, e := f.r.PutRoomEvent(context.Background(), auth.Principal{UserID: "own"},
			&kookboxv1.PutRoomEvent{Event: onceEvent("party", 0, time.Hour, 2*time.Hour, `{}`), CreateOnly: true})
		if code(e) != conflict {
			t.Fatalf("create over an existing id: %v", e)
		}

		f.mustPutEvent(t, onceEvent("mask", 9, time.Hour, 3*time.Hour, `{"color.onBalloon":"#000000"}`))
		f.mustPutEvent(t, onceEvent("grey", 1, time.Hour, 3*time.Hour, `{"color.balloon":"#AAAAAA","color.onBalloon":"#555555"}`))
		off := onceEvent("mask", 9, time.Hour, 3*time.Hour, `{"color.onBalloon":"#000000"}`)
		off.Enabled = false
		if e := f.putEvent("own", off); e != nil {
			t.Fatalf("disabling a masking event: %v", e)
		}
		if now := f.listEvents(t).GetNowLocal(); len(now) != len("2006-01-02T15:04") {
			t.Fatalf("now_local %q", now)
		}
	})
}

func TestOnlySubscribersThatAskGetEventsChanged(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		f.sub.mu.Lock()
		f.sub.noRoomEvents = true
		f.sub.mu.Unlock()
		f.mustPutEvent(t, onceEvent("later", 0, time.Hour, 2*time.Hour, `{}`))
		synctest.Wait()
		checkModel(t, f.r, f.sub)
	})
}
