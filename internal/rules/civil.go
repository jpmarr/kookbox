package rules

import "time"

type civilDate struct {
	y int
	m time.Month
	d int
}

func dateIn(t time.Time, loc *time.Location) civilDate {
	y, m, d := t.In(loc).Date()
	return civilDate{y, m, d}
}

func (c civilDate) utc() time.Time { return time.Date(c.y, c.m, c.d, 0, 0, 0, 0, time.UTC) }

func (c civilDate) add(days int) civilDate {
	y, m, d := time.Date(c.y, c.m, c.d+days, 0, 0, 0, 0, time.UTC).Date()
	return civilDate{y, m, d}
}

func (c civilDate) weekday() time.Weekday { return c.utc().Weekday() }

// at is the instant the wall clock in loc reads minute on c. A time skipped by a
// clock change resolves to the change itself; a repeated time to its first occurrence.
func (c civilDate) at(minute int, loc *time.Location) time.Time {
	if minute >= dayMinutes {
		return c.add(minute/dayMinutes).at(minute%dayMinutes, loc)
	}
	wall := c.utc().Add(time.Duration(minute) * time.Minute)
	var best, earliest time.Time
	for _, probe := range []time.Duration{-24 * time.Hour, 24 * time.Hour} {
		_, off := wall.Add(probe).In(loc).Zone()
		cand := wall.Add(-time.Duration(off) * time.Second)
		if earliest.IsZero() || cand.Before(earliest) {
			earliest = cand
		}
		if sameWall(cand.In(loc), wall) && (best.IsZero() || cand.Before(best)) {
			best = cand
		}
	}
	if !best.IsZero() {
		return best
	}
	if _, end := earliest.In(loc).ZoneBounds(); !end.IsZero() {
		return end
	}
	return earliest
}

func sameWall(local, wall time.Time) bool {
	y1, m1, d1 := local.Date()
	y2, m2, d2 := wall.Date()
	return y1 == y2 && m1 == m2 && d1 == d2 && local.Hour() == wall.Hour() && local.Minute() == wall.Minute()
}

// StartOfDay is the instant the civil day y-m-d begins in loc; out-of-range days normalise like time.Date.
func StartOfDay(y int, m time.Month, d int, loc *time.Location) time.Time {
	return civilDate{y, m, d}.add(0).at(0, loc)
}

// NextMidnight is the start of the civil day in loc after the one holding now.
func NextMidnight(now time.Time, loc *time.Location) time.Time {
	return dateIn(now, loc).add(1).at(0, loc)
}

// At is the instant the wall clock in loc reads hour:minute on y-m-d, resolved as civilDate.at does.
func At(y int, m time.Month, d, hour, minute int, loc *time.Location) time.Time {
	return civilDate{y, m, d}.add(0).at(hour*60+minute, loc)
}
