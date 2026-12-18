package theme

import (
	"testing"
	"time"
)

func zone(t *testing.T, name string) *time.Location {
	t.Helper()
	loc, err := time.LoadLocation(name)
	if err != nil {
		t.Fatal(err)
	}
	return loc
}

func TestMonthDayValid(t *testing.T) {
	for _, c := range []struct {
		md MonthDay
		ok bool
	}{
		{MonthDay{time.January, 1}, true},
		{MonthDay{time.December, 31}, true},
		{MonthDay{time.April, 30}, true},
		{MonthDay{time.April, 31}, false},
		{MonthDay{time.February, 28}, true},
		{MonthDay{time.February, 29}, false},
		{MonthDay{0, 1}, false},
		{MonthDay{13, 1}, false},
		{MonthDay{time.March, 0}, false},
	} {
		if got := c.md.Valid(); got != c.ok {
			t.Errorf("%v valid = %v", c.md, got)
		}
	}
}

func TestWindowContains(t *testing.T) {
	xmas := Window{MonthDay{time.December, 1}, MonthDay{time.December, 26}}
	newYear := Window{MonthDay{time.December, 20}, MonthDay{time.January, 2}}
	for _, c := range []struct {
		w  Window
		md MonthDay
		in bool
	}{
		{xmas, MonthDay{time.December, 1}, true},
		{xmas, MonthDay{time.December, 26}, true},
		{xmas, MonthDay{time.December, 27}, false},
		{xmas, MonthDay{time.November, 30}, false},
		{newYear, MonthDay{time.December, 31}, true},
		{newYear, MonthDay{time.January, 2}, true},
		{newYear, MonthDay{time.January, 3}, false},
		{newYear, MonthDay{time.December, 19}, false},
	} {
		if got := c.w.Contains(c.md); got != c.in {
			t.Errorf("%v contains %v = %v", c.w, c.md, got)
		}
	}
}

func TestOnceSchedule(t *testing.T) {
	from := time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)
	s := Schedule{From: from, Until: from.Add(time.Hour)}
	if err := s.Validate(); err != nil {
		t.Fatal(err)
	}
	for _, c := range []struct {
		at     time.Time
		active bool
		next   time.Time
	}{
		{from.Add(-time.Minute), false, from},
		{from, true, from.Add(time.Hour)},
		{from.Add(59 * time.Minute), true, from.Add(time.Hour)},
		{from.Add(time.Hour), false, time.Time{}},
	} {
		if got := s.Active(c.at, time.UTC); got != c.active {
			t.Errorf("active at %v = %v", c.at, got)
		}
		if got := s.Next(c.at, time.UTC); !got.Equal(c.next) {
			t.Errorf("next after %v = %v, want %v", c.at, got, c.next)
		}
	}
	if (Schedule{From: from, Until: from}).Validate() == nil {
		t.Error("empty span accepted")
	}
	if (Schedule{Yearly: &Window{MonthDay{time.February, 29}, MonthDay{time.March, 1}}}).Validate() == nil {
		t.Error("February 29 accepted")
	}
}

func TestYearlyScheduleWrapsTheYearInTheRoomZone(t *testing.T) {
	loc := zone(t, "Pacific/Auckland")
	s := Schedule{Yearly: &Window{MonthDay{time.December, 20}, MonthDay{time.January, 2}}}
	start := time.Date(2026, 12, 20, 0, 0, 0, 0, loc)
	end := time.Date(2027, 1, 3, 0, 0, 0, 0, loc)
	for _, c := range []struct {
		at     time.Time
		active bool
		next   time.Time
	}{
		{start.Add(-time.Second), false, start},
		{start, true, end},
		{time.Date(2027, 1, 2, 23, 59, 0, 0, loc), true, end},
		{end, false, time.Date(2027, 12, 20, 0, 0, 0, 0, loc)},
		{time.Date(2026, 1, 1, 12, 0, 0, 0, loc), true, time.Date(2026, 1, 3, 0, 0, 0, 0, loc)},
	} {
		if got := s.Active(c.at, loc); got != c.active {
			t.Errorf("active at %v = %v", c.at, got)
		}
		if got := s.Next(c.at, loc); !got.Equal(c.next) {
			t.Errorf("next after %v = %v, want %v", c.at, got, c.next)
		}
	}
}

func TestYearlyScheduleStartsWhenMidnightIsSkipped(t *testing.T) {
	loc := zone(t, "America/Havana")
	s := Schedule{Yearly: &Window{MonthDay{time.March, 8}, MonthDay{time.March, 8}}}
	before := time.Date(2026, 3, 7, 12, 0, 0, 0, loc)
	next := s.Next(before, loc)
	if got := next.In(loc); got.Day() != 8 || got.Hour() != 1 {
		t.Fatalf("start %v, want 01:00 on the 8th after the skipped midnight", got)
	}
	if !s.Active(next, loc) || s.Active(next.Add(-time.Second), loc) {
		t.Fatal("not active from the skipped midnight")
	}
}

func TestActiveSet(t *testing.T) {
	now := time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)
	on := Event{ID: "on", Enabled: true, Schedule: Schedule{From: now.Add(-time.Hour), Until: now.Add(2 * time.Hour)}}
	later := Event{ID: "later", Enabled: true, Schedule: Schedule{From: now.Add(time.Hour), Until: now.Add(3 * time.Hour)}}
	off := Event{ID: "off", Schedule: Schedule{From: now.Add(-time.Hour), Until: now.Add(30 * time.Minute)}}
	active, next := ActiveSet([]Event{on, later, off}, now, time.UTC)
	if len(active) != 1 || active[0].ID != "on" {
		t.Fatalf("active %v", active)
	}
	if !next.Equal(now.Add(time.Hour)) {
		t.Fatalf("next %v", next)
	}
	if _, next := ActiveSet([]Event{off}, now, time.UTC); !next.IsZero() {
		t.Fatalf("a disabled event woke the room at %v", next)
	}
}

func TestValidSlug(t *testing.T) {
	for s, ok := range map[string]bool{"christmas": true, "new-year-2027": true, "": false, "-x": false, "Xmas": false, "a b": false} {
		if ValidSlug(s) != ok {
			t.Errorf("%q valid = %v", s, !ok)
		}
	}
}
