package theme

import (
	"errors"
	"fmt"
	"regexp"
	"time"

	"github.com/jpmarr/kookbox/internal/rules"
)

// MonthDay is a day of the year; February 29 is not allowed so every year has it.
type MonthDay struct {
	Month time.Month
	Day   int
}

// Code is the day as MMDD.
func (md MonthDay) Code() int { return int(md.Month)*100 + md.Day }

// Valid reports whether md names a day every year has.
func (md MonthDay) Valid() bool {
	if md.Month < time.January || md.Month > time.December || md.Day < 1 {
		return false
	}
	if md.Month == time.February && md.Day == 29 {
		return false
	}
	return md.Day <= time.Date(2001, md.Month+1, 0, 0, 0, 0, 0, time.UTC).Day()
}

func (md MonthDay) String() string { return fmt.Sprintf("%02d-%02d", int(md.Month), md.Day) }

// Window is an inclusive run of days each year; it wraps the new year when End comes before Start.
type Window struct {
	Start, End MonthDay
}

// Validate reports a window whose days don't exist every year.
func (w Window) Validate() error {
	if !w.Start.Valid() || !w.End.Valid() {
		return errors.New("days must be real dates other than February 29")
	}
	return nil
}

// Contains reports whether the day falls inside the window.
func (w Window) Contains(md MonthDay) bool {
	s, e, c := w.Start.Code(), w.End.Code(), md.Code()
	if s <= e {
		return s <= c && c <= e
	}
	return c >= s || c <= e
}

// Today is the civil day holding now in loc.
func Today(now time.Time, loc *time.Location) MonthDay {
	_, m, d := now.In(loc).Date()
	return MonthDay{m, d}
}

// Schedule is either one span [From, Until) or, when Yearly is set, a window every year in the room's zone.
type Schedule struct {
	From, Until time.Time
	Yearly      *Window
}

// Validate reports a schedule that can never run.
func (s Schedule) Validate() error {
	if s.Yearly != nil {
		return s.Yearly.Validate()
	}
	if s.From.IsZero() || !s.Until.After(s.From) {
		return errors.New("the end must come after the start")
	}
	return nil
}

func (s Schedule) spans(now time.Time, loc *time.Location) [][2]time.Time {
	if s.Yearly == nil {
		return [][2]time.Time{{s.From, s.Until}}
	}
	w := *s.Yearly
	wraps := w.End.Code() < w.Start.Code()
	y := now.In(loc).Year()
	out := make([][2]time.Time, 0, 3)
	for year := y - 1; year <= y+1; year++ {
		endYear := year
		if wraps {
			endYear++
		}
		out = append(out, [2]time.Time{
			rules.StartOfDay(year, w.Start.Month, w.Start.Day, loc),
			rules.StartOfDay(endYear, w.End.Month, w.End.Day+1, loc),
		})
	}
	return out
}

// Active reports whether the schedule covers now.
func (s Schedule) Active(now time.Time, loc *time.Location) bool {
	for _, sp := range s.spans(now, loc) {
		if !now.Before(sp[0]) && now.Before(sp[1]) {
			return true
		}
	}
	return false
}

// Next is the first start or end after now; zero when there is none.
func (s Schedule) Next(now time.Time, loc *time.Location) time.Time {
	var next time.Time
	for _, sp := range s.spans(now, loc) {
		for _, t := range sp {
			if t.After(now) && (next.IsZero() || t.Before(next)) {
				next = t
			}
		}
	}
	return next
}

// Event limits.
const (
	// MaxSeasonShare is the highest season share: every filler draw prefers seasonal tracks.
	MaxSeasonShare   = 100
	MaxEventName     = 80
	MaxEventPriority = 1000
	MaxEventTags     = 16
)

var slug = regexp.MustCompile(`^[a-z0-9][a-z0-9-]{0,39}$`)

// ValidSlug reports whether s may name an event or a season tag.
func ValidSlug(s string) bool { return slug.MatchString(s) }

// ActiveSet returns the enabled events covering now and the next instant any of them starts or ends.
func ActiveSet(events []Event, now time.Time, loc *time.Location) (active []Event, next time.Time) {
	for _, e := range events {
		if !e.Enabled {
			continue
		}
		if e.Schedule.Active(now, loc) {
			active = append(active, e)
		}
		if t := e.Schedule.Next(now, loc); !t.IsZero() && (next.IsZero() || t.Before(next)) {
			next = t
		}
	}
	return active, next
}
