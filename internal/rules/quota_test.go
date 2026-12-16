package rules

import (
	"encoding/json"
	"strings"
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

// local parses "2006-01-02 15:04[:05]" in loc; "" is the zero time.
func local(t *testing.T, loc *time.Location, s string) time.Time {
	t.Helper()
	if s == "" {
		return time.Time{}
	}
	layout := "2006-01-02 15:04"
	if strings.Count(s, ":") == 2 {
		layout += ":05"
	}
	v, err := time.ParseInLocation(layout, s, loc)
	if err != nil {
		t.Fatal(err)
	}
	return v
}

func legacy(t *testing.T, s string) Policy {
	t.Helper()
	p, err := ParseLegacy(s)
	if err != nil {
		t.Fatalf("ParseLegacy(%q): %v", s, err)
	}
	return p
}

type want struct {
	allowed, limited bool
	remaining, limit int
	resets, next     string
	retry            string
}

func checkWindow(t *testing.T, loc *time.Location, got Window, w want) {
	t.Helper()
	if got.Allowed != w.allowed || got.Limited != w.limited || got.Remaining != w.remaining || got.Limit != w.limit {
		t.Errorf("allowed/limited/remaining/limit = %v/%v/%d/%d, want %v/%v/%d/%d",
			got.Allowed, got.Limited, got.Remaining, got.Limit, w.allowed, w.limited, w.remaining, w.limit)
	}
	for _, c := range []struct {
		name string
		got  time.Time
		want string
	}{{"ResetsAt", got.ResetsAt, w.resets}, {"NextChangeAt", got.NextChangeAt, w.next}, {"RetryAt", got.RetryAt, w.retry}} {
		if wt := local(t, loc, c.want); !c.got.Equal(wt) {
			t.Errorf("%s = %v, want %v", c.name, c.got.In(loc), wt)
		}
	}
}

// The week of 2026-12-14 runs Monday 14th to Sunday 20th; London is on GMT.
const (
	officeQuota    = "Mon-Fri;08:00-17:30;allow,2,60|;;disallow"
	officeHours    = "Mon-Fri;08:00-16:30;allow,6,30|;;allow"
	workingHours   = "Weekday;09:00-17:30;allow,3,60|;;disallow"
	fridayAfternon = "Mon-Thu;09:00-17:30;allow,3,60|Fri;09:00-13:59;allow,3,60|Fri;14:00-17:30;allow,6,60|;;allow"
)

func TestEvaluate(t *testing.T) {
	ldn := zone(t, "Europe/London")
	tests := []struct {
		name   string
		policy string
		now    string
		uses   []string
		want   want
	}{
		{"closed before office hours", officeQuota, "2026-12-14 07:59", nil,
			want{next: "2026-12-14 08:00", retry: "2026-12-14 08:00"}},
		{"opens at 08:00", officeQuota, "2026-12-14 08:00", nil,
			want{allowed: true, limited: true, remaining: 2, limit: 2, next: "2026-12-14 17:31"}},
		{"the end minute is included", officeQuota, "2026-12-14 17:30:59", nil,
			want{allowed: true, limited: true, remaining: 2, limit: 2, next: "2026-12-14 17:31"}},
		{"closed after office hours", officeQuota, "2026-12-14 17:31", nil,
			want{next: "2026-12-15 08:00", retry: "2026-12-15 08:00"}},
		{"one use left", officeQuota, "2026-12-14 09:00", []string{"2026-12-14 08:10"},
			want{allowed: true, limited: true, remaining: 1, limit: 2, resets: "2026-12-14 09:10", next: "2026-12-14 17:31"}},
		{"used up until the oldest use expires", officeQuota, "2026-12-14 09:00", []string{"2026-12-14 08:10", "2026-12-14 08:40"},
			want{limited: true, limit: 2, resets: "2026-12-14 09:10", next: "2026-12-14 17:31", retry: "2026-12-14 09:10"}},
		{"used up just before closing waits for the next opening", officeQuota, "2026-12-18 17:29", []string{"2026-12-18 17:00", "2026-12-18 17:20"},
			want{limited: true, limit: 2, resets: "2026-12-18 18:00", next: "2026-12-18 17:31", retry: "2026-12-21 08:00"}},
		{"closed at the weekend", officeQuota, "2026-12-19 12:00", nil,
			want{next: "2026-12-21 08:00", retry: "2026-12-21 08:00"}},
		{"unlimited after hours", officeHours, "2026-12-14 16:31", nil,
			want{allowed: true, next: "2026-12-15 08:00"}},
		{"unlimited at the weekend", officeHours, "2026-12-19 12:00", nil,
			want{allowed: true, next: "2026-12-21 08:00"}},
		{"working hours", workingHours, "2026-12-16 12:00", nil,
			want{allowed: true, limited: true, remaining: 3, limit: 3, next: "2026-12-16 17:31"}},
		{"friday morning", fridayAfternon, "2026-12-18 13:59:30", nil,
			want{allowed: true, limited: true, remaining: 3, limit: 3, next: "2026-12-18 14:00"}},
		{"friday afternoon", fridayAfternon, "2026-12-18 14:00", nil,
			want{allowed: true, limited: true, remaining: 6, limit: 6, next: "2026-12-18 17:31"}},
		{"a used-up morning reopens with the afternoon's bigger quota", fridayAfternon, "2026-12-18 13:59:30",
			[]string{"2026-12-18 13:00", "2026-12-18 13:10", "2026-12-18 13:20"},
			want{limited: true, limit: 3, resets: "2026-12-18 14:00", next: "2026-12-18 14:00", retry: "2026-12-18 14:00"}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			var uses []time.Time
			for _, u := range tt.uses {
				uses = append(uses, local(t, ldn, u))
			}
			checkWindow(t, ldn, Evaluate(legacy(t, tt.policy), ldn, uses, local(t, ldn, tt.now)), tt.want)
		})
	}
}

func TestSpecificity(t *testing.T) {
	ldn := zone(t, "Europe/London")
	tests := []struct {
		name, policy, now string
		allowed           bool
	}{
		{"a single day beats a range", "Mon;;deny|Mon-Wed;;allow", "2026-12-14 12:00", false},
		{"a list beats weekdays", "Mon,Wed;;deny|Mon-Fri;;allow", "2026-12-14 12:00", false},
		{"a range beats the weekend", "Fri-Sun;;deny|weekend;;allow", "2026-12-19 12:00", false},
		{"the weekend beats every day", ";;deny|weekend;;allow", "2026-12-19 12:00", true},
		{"days outrank times", "Mon-Fri;;deny|;09:00-17:00;allow", "2026-12-14 10:00", false},
		{"a narrower window wins on equal days", ";;allow|;09:00-17:00;deny", "2026-12-14 10:00", false},
		{"Mon-Fri and weekday rank equal", "Mon-Fri;;deny|weekday;12:00-12:59;allow", "2026-12-14 12:30", true},
		{"the earlier rule wins a tie", "Mon-Fri;;allow|weekday;;deny", "2026-12-14 12:00", true},
		{"fewer days win within a category", "Mon-Wed;;deny|Mon,Tue;;allow", "2026-12-14 12:00", true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := Evaluate(legacy(t, tt.policy), ldn, nil, local(t, ldn, tt.now)).Allowed; got != tt.allowed {
				t.Errorf("Allowed = %v, want %v", got, tt.allowed)
			}
		})
	}
}

func TestEvaluateQuotaAndChanges(t *testing.T) {
	ldn := zone(t, "Europe/London")
	tests := []struct {
		name   string
		policy string
		now    string
		uses   []string
		want   want
	}{
		{"a lowered limit waits for enough uses to expire", "Mon-Fri;10:00-11:59;allow,2,60|;;allow", "2026-12-14 10:00",
			[]string{"2026-12-14 09:05", "2026-12-14 09:20", "2026-12-14 09:40"},
			want{limited: true, limit: 2, resets: "2026-12-14 10:05", next: "2026-12-14 12:00", retry: "2026-12-14 10:20"}},
		{"a use expires exactly one window later", ";;allow,1,60", "2026-12-14 10:00", []string{"2026-12-14 09:00"},
			want{allowed: true, limited: true, remaining: 1, limit: 1}},
		{"a use counts until then", ";;allow,1,60", "2026-12-14 09:59:59", []string{"2026-12-14 09:00"},
			want{limited: true, limit: 1, resets: "2026-12-14 10:00", retry: "2026-12-14 10:00"}},
		{"remaining is never negative", ";;allow,2,60", "2026-12-14 10:00",
			[]string{"2026-12-14 09:10", "2026-12-14 09:20", "2026-12-14 09:30"},
			want{limited: true, limit: 2, resets: "2026-12-14 10:10", retry: "2026-12-14 10:20"}},
		{"retry skips a second closed day", "Mon;;deny|Tue;;deny|;;allow", "2026-12-14 12:00", nil,
			want{next: "2026-12-15 00:00", retry: "2026-12-16 00:00"}},
		{"uses from an earlier quota period still count", "Mon;10:00-10:59;allow,1,180|Mon;11:00-11:29;allow|;;allow,1,180",
			"2026-12-14 11:31", []string{"2026-12-14 10:30"},
			want{limited: true, limit: 1, resets: "2026-12-14 13:30", next: "2026-12-21 10:00", retry: "2026-12-14 13:30"}},
		{"a constant policy never changes", ";;allow", "2026-12-14 10:00", nil, want{allowed: true}},
		{"an empty policy denies for good", "", "2026-12-14 10:00", nil, want{}},
		{"a shadowed boundary is no change", "Mon;;allow|;10:00-10:59;deny", "2026-12-14 09:00", nil,
			want{allowed: true, next: "2026-12-15 00:00"}},
		{"overnight from friday", "Fri;22:00-01:59;deny|;;allow", "2026-12-19 01:00", nil,
			want{next: "2026-12-19 02:00", retry: "2026-12-19 02:00"}},
		{"overnight starts on its own day", "Fri;22:00-01:59;deny|;;allow", "2026-12-18 21:00", nil,
			want{allowed: true, next: "2026-12-18 22:00"}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			var p Policy
			if tt.policy != "" {
				p = legacy(t, tt.policy)
			}
			var uses []time.Time
			for _, u := range tt.uses {
				uses = append(uses, local(t, ldn, u))
			}
			checkWindow(t, ldn, Evaluate(p, ldn, uses, local(t, ldn, tt.now)), tt.want)
		})
	}
}

func TestEvaluateDST(t *testing.T) {
	ldn, nyc := zone(t, "Europe/London"), zone(t, "America/New_York")
	utc := func(s string) time.Time { return local(t, time.UTC, s) }
	tests := []struct {
		name   string
		loc    *time.Location
		policy string
		now    time.Time
		uses   []time.Time
		next   time.Time
		retry  time.Time
	}{
		{"spring: a start in the gap moves to the change", nyc, "Sun;02:30-03:59;deny|;;allow",
			utc("2026-03-08 05:00"), nil, utc("2026-03-08 07:00"), time.Time{}},
		{"spring: a window wholly in the gap waits a week", ldn, "Sun;01:15-01:44;deny|;;allow",
			utc("2026-03-29 00:00"), nil, utc("2026-04-05 00:15"), time.Time{}},
		{"spring: a whole day lasts 23 hours", ldn, "Sun;;deny|;;allow",
			utc("2026-03-29 12:00"), nil, utc("2026-03-29 23:00"), utc("2026-03-29 23:00")},
		{"autumn: a whole day lasts 25 hours", ldn, "Sun;;deny|;;allow",
			utc("2026-10-25 12:00"), nil, utc("2026-10-26 00:00"), utc("2026-10-26 00:00")},
		{"autumn: a repeated time is its first occurrence", ldn, "Sun;01:30-03:59;deny|;;allow",
			utc("2026-10-24 12:00"), nil, utc("2026-10-25 00:30"), time.Time{}},
		{"a quota window is real time across the change", ldn, ";;allow,1,60",
			utc("2026-03-29 01:29"), []time.Time{utc("2026-03-29 00:30")}, time.Time{}, utc("2026-03-29 01:30")},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			w := Evaluate(legacy(t, tt.policy), tt.loc, tt.uses, tt.now)
			if !w.NextChangeAt.Equal(tt.next) {
				t.Errorf("NextChangeAt = %v, want %v", w.NextChangeAt.UTC(), tt.next)
			}
			if !w.RetryAt.Equal(tt.retry) {
				t.Errorf("RetryAt = %v, want %v", w.RetryAt.UTC(), tt.retry)
			}
		})
	}
}

func TestCivilAt(t *testing.T) {
	ldn, nyc := zone(t, "Europe/London"), zone(t, "America/New_York")
	akl, kiri := zone(t, "Pacific/Auckland"), zone(t, "Pacific/Kiritimati")
	utc := func(s string) time.Time { return local(t, time.UTC, s) }
	tests := []struct {
		name   string
		loc    *time.Location
		date   civilDate
		minute int
		want   time.Time
	}{
		{"ordinary", ldn, civilDate{2026, 12, 14}, 8 * 60, utc("2026-12-14 08:00")},
		{"summer", ldn, civilDate{2026, 6, 1}, 8 * 60, utc("2026-06-01 07:00")},
		{"london gap", ldn, civilDate{2026, 3, 29}, 90, utc("2026-03-29 01:00")},
		{"new york gap", nyc, civilDate{2026, 3, 8}, 150, utc("2026-03-08 07:00")},
		{"london fold", ldn, civilDate{2026, 10, 25}, 90, utc("2026-10-25 00:30")},
		{"new york fold", nyc, civilDate{2026, 11, 1}, 90, utc("2026-11-01 05:30")},
		{"auckland fold", akl, civilDate{2026, 4, 5}, 150, utc("2026-04-04 13:30")},
		{"auckland gap", akl, civilDate{2026, 9, 27}, 150, utc("2026-09-26 14:00")},
		{"utc+14", kiri, civilDate{2026, 12, 14}, 8 * 60, utc("2026-12-13 18:00")},
		{"midnight after a short day", ldn, civilDate{2026, 3, 29}, dayMinutes, utc("2026-03-29 23:00")},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := tt.date.at(tt.minute, tt.loc); !got.Equal(tt.want) {
				t.Errorf("at = %v, want %v", got.UTC(), tt.want)
			}
		})
	}
}

func TestParseLegacy(t *testing.T) {
	roundTrips := []string{
		officeQuota, officeHours, fridayAfternon,
		"Fri;22:00-01:59;disallow|;;allow",
		"Mon,Wed,Sat;;allow,10,1440",
		";00:00-23:59;allow",
	}
	for _, s := range roundTrips {
		p := legacy(t, s)
		again := legacy(t, p.Legacy())
		if p.Legacy() != again.Legacy() {
			t.Errorf("%q: Legacy() = %q, then %q", s, p.Legacy(), again.Legacy())
		}
	}
	if got := legacy(t, workingHours).Legacy(); got != "Mon-Fri;09:00-17:30;allow,3,60|;;disallow" {
		t.Errorf("weekday formats as %q", got)
	}
	if got := legacy(t, "Fri-Mon;;allow").Rules[0].Days; got != DaysOf(time.Friday, time.Saturday, time.Sunday, time.Monday) {
		t.Errorf("Fri-Mon = %07b", got)
	}
	r := legacy(t, "Mon;08:00-17:30;allowed").Rules[0]
	if r.From != 8*60 || r.To != 17*60+31 || r.Effect != Allow {
		t.Errorf("rule = %+v", r)
	}
	if r := legacy(t, ";08:00-23:59;deny").Rules[0]; r.To != dayMinutes || r.overnight() {
		t.Errorf("23:59 = %+v", r)
	}

	bad := []string{
		"", "Xyz;;allow", "Mon;25:00-26:00;allow", "Mon;08:00;allow", ";;allow,2",
		";;disallow,2,60", ";;maybe", "Mon;;allow;extra", ";;allow,0,60", ";;allow,2,0", ";;allow,2,1441",
		"Mon-;;allow", ";8:0-9:00;allow", ";;allow,1,9007199254740993",
	}
	for _, s := range bad {
		if _, err := ParseLegacy(s); err == nil {
			t.Errorf("ParseLegacy(%q) succeeded", s)
		}
	}
}

func TestPolicyJSON(t *testing.T) {
	p := legacy(t, fridayAfternon+"|Sat;22:00-01:59;disallow")
	b, err := json.Marshal(p)
	if err != nil {
		t.Fatal(err)
	}
	var q Policy
	if err := json.Unmarshal(b, &q); err != nil {
		t.Fatalf("%s: %v", b, err)
	}
	if p.Legacy() != q.Legacy() {
		t.Errorf("round trip %s: %q != %q", b, q.Legacy(), p.Legacy())
	}
	if !strings.Contains(string(b), `{"days":["sat"],"from":"22:00","to":"02:00","effect":"deny"}`) {
		t.Errorf("json = %s", b)
	}

	bad := []string{
		`{"rules":[]}`,
		`{"rules":[{"days":["funday"],"effect":"allow"}]}`,
		`{"rules":[{"from":"08:00","effect":"allow"}]}`,
		`{"rules":[{"effect":"maybe"}]}`,
		`{"rules":[{"effect":"deny","quota":{"count":1,"windowMinutes":60}}]}`,
		`{"rules":[{"from":"24:00","to":"01:00","effect":"allow"}]}`,
		`{"rules":[{"effect":"allow","quota":{"count":1001,"windowMinutes":60}}]}`,
		`{"rules":[{"effect":"allow","quota":{"count":1,"windowMinutes":9007199254740993}}]}`,
	}
	for _, s := range bad {
		if err := json.Unmarshal([]byte(s), &q); err == nil {
			t.Errorf("Unmarshal(%s) succeeded", s)
		}
	}
}

func TestResolvePolicy(t *testing.T) {
	m, r, d := legacy(t, ";;deny"), legacy(t, ";;allow,1,60"), AllowAlways()
	if got := ResolvePolicy(&m, &r, &d); got.Legacy() != m.Legacy() {
		t.Errorf("membership: %q", got.Legacy())
	}
	if got := ResolvePolicy(nil, &r, &d); got.Legacy() != r.Legacy() {
		t.Errorf("role: %q", got.Legacy())
	}
	if got := ResolvePolicy(nil, nil, &d); got.Legacy() != d.Legacy() {
		t.Errorf("room: %q", got.Legacy())
	}
	if got := ResolvePolicy(nil, nil, nil); len(got.Rules) != 0 {
		t.Errorf("none: %q", got.Legacy())
	}
}

func TestPruneUses(t *testing.T) {
	now := time.Date(2026, 12, 14, 12, 0, 0, 0, time.UTC)
	got := PruneUses([]time.Time{now.Add(-25 * time.Hour), now.Add(-24 * time.Hour), now.Add(-time.Hour)}, now)
	if len(got) != 1 || !got[0].Equal(now.Add(-time.Hour)) {
		t.Errorf("PruneUses = %v", got)
	}
}
