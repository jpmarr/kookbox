package room

import (
	"context"
	"fmt"
	"log/slog"
	"maps"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/rules"
)

type memStore struct {
	mu       sync.Mutex
	tracks   map[int64]Track
	removed  map[int64]bool
	cycle    int64
	bag      map[int64]int64
	drawn    map[int64]bool
	reserve  map[int64]int64
	queue    []*Entry
	albums   map[int64]int64
	onAlbum  func()
	nextID   int64
	panicOn  string
	onCommit func() error
	bans     map[BanTarget]Ban
	volume   int
	admitted []Admission
	logged   []string

	policies  PolicySet
	members   map[string]bool
	charges   []Charge
	chargeErr error

	themeSkin   string
	themeTokens []byte
	themeSet    bool
	themeErr    error
	themeSaves  int
	savedThemes []SavedTheme

	events     []StoredEvent
	eventErr   error
	packs      map[string]bool
	tags       map[int64][]string
	seasonal   map[string]bool
	filter     TagFilter
	known      map[string]bool
	setFilters int
}

func newMemStore(n int, dur time.Duration) *memStore {
	m := &memStore{tracks: map[int64]Track{}, removed: map[int64]bool{}, cycle: 1, bag: map[int64]int64{},
		drawn: map[int64]bool{}, reserve: map[int64]int64{}, albums: map[int64]int64{},
		bans: map[BanTarget]Ban{}, volume: 50, members: map[string]bool{}, tags: map[int64][]string{}, seasonal: map[string]bool{},
		policies: PolicySet{Room: map[rules.Permission]rules.Policy{}, Roles: map[rules.Role]map[rules.Permission]rules.Policy{},
			Members: map[string]map[rules.Permission]rules.Policy{}}}
	for _, p := range rules.QuotaPermissions {
		m.policies.Room[p] = rules.AllowAlways()
	}
	for i := range n {
		m.add(Track{ID: int64(i + 1), Source: "local", Title: fmt.Sprintf("T%d", i+1), Duration: dur})
	}
	return m
}

func (m *memStore) add(t Track) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.tracks[t.ID] = t
}

func (m *memStore) remove(id int64) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.removed[id] = true
}

func (m *memStore) fill() {
	for id := range m.tracks {
		if c, ok := m.bag[id]; !ok || (c != m.cycle && m.reserve[id] == 0) {
			m.bag[id] = m.cycle
			delete(m.drawn, id)
		}
	}
}

func (m *memStore) live(id int64) bool { _, ok := m.tracks[id]; return ok && !m.removed[id] }

func (m *memStore) banned(id int64, now time.Time) bool {
	b, ok := m.bans[BanTarget{TrackID: id}]
	return ok && b.Active(now)
}

func (m *memStore) Load(_ context.Context, _ int64) ([]*Entry, []int64, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.fill()
	var gone []int64
	out := make([]*Entry, len(m.queue))
	for i, e := range m.queue {
		c := *e
		out[i] = &c
		if !m.live(e.Track.ID) {
			gone = append(gone, e.ID)
		}
	}
	return out, gone, nil
}

func (m *memStore) Track(_ context.Context, id int64) (Track, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if !m.live(id) {
		return Track{}, ErrGone
	}
	return m.tracks[id], nil
}

func (m *memStore) TrackID(_ context.Context, source, ref string) (int64, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for id, t := range m.tracks {
		if t.Source == source && t.Ref() == ref {
			return id, nil
		}
	}
	return 0, ErrGone
}

func (m *memStore) queued(id int64) bool {
	song := itemOf(&Entry{Track: m.tracks[id]})
	return slices.ContainsFunc(m.queue, func(e *Entry) bool { return itemOf(e).SameSong(song) })
}

func (m *memStore) released(id int64, among []int64) bool {
	song := itemOf(&Entry{Track: m.tracks[id]})
	return slices.ContainsFunc(among, func(o int64) bool { return itemOf(&Entry{Track: m.tracks[o]}).SameSong(song) })
}

func (m *memStore) setArtist(artist int64, ids ...int64) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, id := range ids {
		t := m.tracks[id]
		t.ArtistID = artist
		m.tracks[id] = t
	}
}

func (m *memStore) setISRC(isrc string, ids ...int64) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, id := range ids {
		t := m.tracks[id]
		t.ISRC = isrc
		m.tracks[id] = t
	}
}

func (m *memStore) setAlbum(album int64, ids ...int64) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, id := range ids {
		m.albums[id] = album
		t := m.tracks[id]
		t.Album = fmt.Sprint("album ", album)
		m.tracks[id] = t
	}
}

func (m *memStore) AlbumTracks(_ context.Context, source string, albumID int64) ([]Track, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	var out []Track
	for id, a := range m.albums {
		if a == albumID && m.live(id) && m.tracks[id].Source == source {
			out = append(out, m.tracks[id])
		}
	}
	slices.SortFunc(out, func(a, b Track) int { return int(a.ID - b.ID) })
	if m.onAlbum != nil {
		m.onAlbum()
	}
	return out, nil
}

func (m *memStore) inSeason(id int64, s Season) bool {
	held := false
	for _, t := range m.tags[id] {
		if m.seasonal[t] {
			if slices.Contains(s.Tags, t) || slices.Contains(s.Filter.Only, t) {
				return true
			}
			held = true
		}
	}
	return !held
}

func (m *memStore) tagged(id int64, tags []string) bool {
	return slices.ContainsFunc(m.tags[id], func(t string) bool { return slices.Contains(tags, t) })
}

func (m *memStore) candidate(opts DrawOpts, now time.Time) (int64, bool) {
	if opts.Season.Boost && len(opts.Season.Tags) > 0 {
		if id, ok := m.pick(opts, now, opts.Season.Tags); ok {
			return id, true
		}
	}
	return m.pick(opts, now, nil)
}

func (m *memStore) pick(opts DrawOpts, now time.Time, only []string) (int64, bool) {
	var ids []int64
	for id, c := range m.bag {
		if c == m.cycle && !m.drawn[id] && m.reserve[id] == 0 && m.live(id) && !m.queued(id) && !m.banned(id, now) &&
			(opts.ExcludeArtist == 0 || m.tracks[id].ArtistID != opts.ExcludeArtist) && !m.released(id, opts.ExcludeTracks) && !m.released(id, opts.Avoid) &&
			!slices.Contains(opts.SkipSources, m.tracks[id].Source) &&
			m.inSeason(id, opts.Season) && m.passes(id, opts.Season) && (only == nil || m.tagged(id, only)) {
			ids = append(ids, id)
		}
	}
	slices.Sort(ids)
	for _, id := range ids {
		if opts.Eligible != nil && !opts.Eligible(id, now) {
			m.drawn[id] = true
			continue
		}
		return id, true
	}
	return 0, false
}

func (m *memStore) Draw(_ context.Context, _ int64, opts DrawOpts, now time.Time) (Track, bool, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.fill()
	if id, ok := m.candidate(opts, now); ok {
		return m.tracks[id], true, nil
	}
	if opts.ExcludeArtist != 0 || len(opts.ExcludeTracks) > 0 {
		return Track{}, false, nil
	}
	live := false
	for id, c := range m.bag {
		if c == m.cycle && m.live(id) && !m.banned(id, now) && m.inSeason(id, opts.Season) && m.passes(id, opts.Season) &&
			!slices.Contains(opts.SkipSources, m.tracks[id].Source) {
			if m.reserve[id] != 0 || m.queued(id) {
				continue
			}
			if !m.drawn[id] {
				return Track{}, false, nil
			}
			live = true
		}
	}
	if !live {
		return Track{}, false, nil
	}
	bag, drawn := maps.Clone(m.bag), maps.Clone(m.drawn)
	m.cycle++
	m.fill()
	if id, ok := m.candidate(opts, now); ok {
		return m.tracks[id], true, nil
	}
	m.cycle, m.bag, m.drawn = m.cycle-1, bag, drawn
	return Track{}, false, nil
}

func (m *memStore) Commit(_ context.Context, _ int64, c Change, _ time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.panicOn == "commit" {
		m.panicOn = ""
		panic("injected")
	}
	if m.onCommit != nil {
		if err := m.onCommit(); err != nil {
			return err
		}
	}
	for _, e := range slices.Concat(c.Order, c.Requested) {
		if (e.ID == 0 || slices.Contains(c.Requested, e)) && !m.live(e.Track.ID) {
			return ErrGone
		}
	}
	for _, e := range slices.Concat(c.Removed, c.Requested) {
		for t, id := range m.reserve {
			if id == e.ID {
				delete(m.reserve, t)
			}
		}
	}
	m.queue = m.queue[:0]
	for _, e := range c.Order {
		if e.ID == 0 {
			m.nextID++
			e.ID = m.nextID
			if e.Kind == Filler {
				m.reserve[e.Track.ID] = e.ID
			}
		}
		c := *e
		m.queue = append(m.queue, &c)
	}
	for _, id := range c.Drawn {
		m.drawn[id] = true
		delete(m.reserve, id)
	}
	for _, t := range c.Unbans {
		delete(m.bans, t)
	}
	for _, b := range c.Bans {
		if b.Target.TrackID != 0 {
			b.TrackSource = m.tracks[b.Target.TrackID].Source
		}
		m.bans[b.Target] = b
	}
	m.charges = append(m.charges, c.Charges...)
	for _, ev := range c.Events {
		m.logged = append(m.logged, logLine(ev))
	}
	for _, a := range c.Admitted {
		t := m.tracks[a.TrackID]
		if t.Pending {
			t.Pending = false
			m.tracks[a.TrackID] = t
			m.admitted = append(m.admitted, a)
		}
	}
	return nil
}

func logLine(ev PlayEvent) string {
	track, entry := ev.TrackID, int64(0)
	if ev.Entry != nil {
		track, entry = ev.Entry.Track.ID, ev.Entry.ID
	}
	dash := func(s string) string {
		if s == "" {
			return "-"
		}
		return s
	}
	return fmt.Sprintf("%s %d %d %s %s", ev.Kind, track, entry, dash(ev.UserID), dash(ev.Subject))
}

func (m *memStore) log(kind EventKind) []string {
	m.mu.Lock()
	defer m.mu.Unlock()
	var out []string
	for _, l := range m.logged {
		if strings.HasPrefix(l, string(kind)+" ") {
			out = append(out, l)
		}
	}
	return out
}

func clonePolicies[K comparable](in map[K]map[rules.Permission]rules.Policy) map[K]map[rules.Permission]rules.Policy {
	out := map[K]map[rules.Permission]rules.Policy{}
	for k, v := range in {
		out[k] = maps.Clone(v)
	}
	return out
}

func (m *memStore) Policies(_ context.Context, _ int64) (PolicySet, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	return PolicySet{TimeZone: m.policies.TimeZone, Room: maps.Clone(m.policies.Room),
		Roles: clonePolicies(m.policies.Roles), Members: clonePolicies(m.policies.Members)}, nil
}

func (m *memStore) MemberPolicies(_ context.Context, _ int64, user string) (map[rules.Permission]rules.Policy, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	return maps.Clone(m.policies.Members[user]), nil
}

func (m *memStore) setPolicy(scope PolicyScope, perm rules.Permission, p *rules.Policy) {
	switch {
	case scope.UserID != "":
		setPolicyIn(m.policies.Members, scope.UserID, perm, p)
	case scope.Role != 0:
		setPolicyIn(m.policies.Roles, scope.Role, perm, p)
	case p == nil:
		delete(m.policies.Room, perm)
	default:
		m.policies.Room[perm] = *p
	}
}

func (m *memStore) SetPolicy(_ context.Context, _ int64, scope PolicyScope, perm rules.Permission, p *rules.Policy) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if scope.UserID != "" && !m.members[scope.UserID] {
		return ErrNotMember
	}
	m.setPolicy(scope, perm, p)
	return nil
}

func (m *memStore) SetTimeZone(_ context.Context, _ int64, zone string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.policies.TimeZone = zone
	return nil
}

func (m *memStore) Theme(context.Context, int64) (string, []byte, bool, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.themeSkin, m.themeTokens, m.themeSet, nil
}

func (m *memStore) SetTheme(_ context.Context, _ int64, skin string, tokens []byte, _ string, _ time.Time, packs []StoredEvent) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.themeErr != nil {
		return m.themeErr
	}
	m.themeSkin, m.themeTokens, m.themeSet = skin, tokens, true
	m.themeSaves++
	m.putPackEvents(packs)
	return nil
}

func (m *memStore) savedTheme(name string) int {
	return slices.IndexFunc(m.savedThemes, func(t SavedTheme) bool { return strings.EqualFold(t.Name, name) })
}

func (m *memStore) SavedThemes(context.Context) ([]SavedTheme, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	return slices.Clone(m.savedThemes), m.themeErr
}

func (m *memStore) SaveTheme(_ context.Context, t SavedTheme) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if i := m.savedTheme(t.Name); i >= 0 {
		m.savedThemes[i] = t
	} else {
		m.savedThemes = append(m.savedThemes, t)
	}
	return m.themeErr
}

func (m *memStore) RenameSavedTheme(_ context.Context, from, to string) (bool, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	i, j := m.savedTheme(from), m.savedTheme(to)
	if i < 0 {
		return false, nil
	}
	if j >= 0 && j != i {
		return false, ErrThemeNameTaken
	}
	m.savedThemes[i].Name = to
	return true, nil
}

func (m *memStore) DeleteSavedTheme(_ context.Context, name string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if i := m.savedTheme(name); i >= 0 {
		m.savedThemes = slices.Delete(m.savedThemes, i, i+1)
	}
	return nil
}

func (m *memStore) putPackEvents(events []StoredEvent) {
	for _, e := range events {
		if i := slices.IndexFunc(m.events, func(x StoredEvent) bool { return x.ID == e.ID }); i >= 0 {
			m.events[i] = e
		}
	}
}

func (m *memStore) FollowPacks(_ context.Context, _ int64, events []StoredEvent, _ time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.eventErr != nil {
		return m.eventErr
	}
	m.putPackEvents(events)
	return nil
}

func (m *memStore) QuotaUses(_ context.Context, _ int64, since time.Time) ([]Charge, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	var out []Charge
	for _, c := range m.charges {
		if c.At.After(since) {
			out = append(out, c)
		}
	}
	return out, nil
}

func (m *memStore) Charge(_ context.Context, _ int64, c Charge) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.chargeErr != nil {
		return m.chargeErr
	}
	m.charges = append(m.charges, c)
	return nil
}

func (m *memStore) PruneQuotaUses(_ context.Context, _ int64, before time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.charges = slices.DeleteFunc(m.charges, func(c Charge) bool { return !c.At.After(before) })
	return nil
}

func (m *memStore) Bans(_ context.Context, _ int64) ([]Ban, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	out := make([]Ban, 0, len(m.bans))
	for _, b := range m.bans {
		out = append(out, b)
	}
	return out, nil
}

func (m *memStore) Volume(_ context.Context, _ int64) (int, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.volume, nil
}

func (m *memStore) SetVolume(_ context.Context, _ int64, v int) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.volume = v
	return nil
}

func (m *memStore) ClearDedication(_ context.Context, _ int64, id int64) (bool, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, e := range m.queue {
		if e.ID == id {
			e.Dedication, e.DedicatedTo = "", ""
			return true, nil
		}
	}
	return false, nil
}

func (m *memStore) Refresh(_ context.Context, _ int64) ([]int64, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.fill()
	var gone []int64
	for _, e := range m.queue {
		if !m.live(e.Track.ID) {
			gone = append(gone, e.ID)
		}
	}
	return gone, nil
}

// scriptedPlayer records commands; tests emit events by hand. Like the mixer, Started or Failed consumes the cue.
type scriptedPlayer struct {
	mu      sync.Mutex
	cues    []string
	cue     string
	skips   int
	skipped []string
	paused  bool
	volume  int
	emit    func(PlayerEvent)
	calls   []string
}

func (p *scriptedPlayer) Pause() {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.paused = true
	p.calls = append(p.calls, "pause")
}

func (p *scriptedPlayer) Resume() {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.paused = false
	p.calls = append(p.calls, "resume")
}

func (p *scriptedPlayer) SetVolume(v int) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.volume = v
	p.calls = append(p.calls, fmt.Sprintf("volume %d", v))
}

func (p *scriptedPlayer) Follow(paused bool) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.calls = append(p.calls, fmt.Sprintf("follow %v", paused))
}

func (p *scriptedPlayer) FollowVolume(v int) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.calls = append(p.calls, fmt.Sprintf("follow volume %d", v))
}

func (p *scriptedPlayer) takeCalls() []string {
	p.mu.Lock()
	defer p.mu.Unlock()
	c := p.calls
	p.calls = nil
	return c
}

func (p *scriptedPlayer) state() (paused bool, volume int) {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.paused, p.volume
}

func (p *scriptedPlayer) Cue(it *Item) {
	p.mu.Lock()
	defer p.mu.Unlock()
	id := ""
	if it != nil {
		id = it.EntryID
	}
	p.cues = append(p.cues, id)
	p.cue = id
}

func (p *scriptedPlayer) Skip(entryID string) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.skips++
	p.skipped = append(p.skipped, entryID)
}

func (p *scriptedPlayer) lastCue() string {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.cue
}

func (p *scriptedPlayer) cueLog() []string {
	p.mu.Lock()
	defer p.mu.Unlock()
	return slices.Clone(p.cues)
}

func (p *scriptedPlayer) factory() PlayerFactory {
	return func(_ string, emit func(PlayerEvent)) (Player, func(), error) {
		p.mu.Lock()
		p.emit = emit
		p.mu.Unlock()
		return p, func() {}, nil
	}
}

func (p *scriptedPlayer) send(ev PlayerEvent) {
	p.mu.Lock()
	emit := p.emit
	if (ev.Kind == Started || ev.Kind == Failed) && ev.EntryID == p.cue {
		p.cue = ""
	}
	p.mu.Unlock()
	emit(ev)
}

type subscriber struct {
	mu            sync.Mutex
	budget        int
	refuse        bool
	dead          bool
	result        *kookboxv1.JoinRoomResult
	err           *kookboxv1.Error
	events        []*kookboxv1.Event
	nowID         string
	queue         []string
	lastSeq       uint64
	modelErr      error
	policy        bool
	progress      bool
	windows       []*kookboxv1.PolicyWindow
	eventsChanged int
	noRoomEvents  bool
	music         bool
	musicAdded    []*kookboxv1.MusicAdded
	tagsChanged   int
	theme         *kookboxv1.ResolvedTheme
	user          string
	display       int64
	present       map[string]*kookboxv1.PresentUser
	members       []string
	myRatings     []*kookboxv1.MyRating
}

func (s *subscriber) Principal() auth.Principal {
	if s.user == "" {
		return auth.Principal{UserID: "dev:test", Display: s.display}
	}
	return auth.Principal{UserID: s.user, Display: s.display}
}

func (s *subscriber) ReplayBudget() int   { return s.budget }
func (s *subscriber) PolicyWindows() bool { return s.policy }
func (s *subscriber) Progress() bool      { return s.progress }
func (s *subscriber) RoomEvents() bool    { return !s.noRoomEvents }
func (s *subscriber) MusicAdded() bool    { return s.music }
func (s *subscriber) Tags() bool          { return true }

func (s *subscriber) Joined(ok *kookboxv1.JoinRoomResult, err *kookboxv1.Error) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.result, s.err = ok, err
	return ok != nil && !s.refuse
}

func (s *subscriber) Deliver(ev *kookboxv1.Event) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.dead {
		return false
	}
	if pw := ev.GetPolicyWindow(); pw != nil {
		if ev.GetSeq() != 0 {
			s.fail("policy window with seq %d", ev.GetSeq())
		}
		s.windows = append(s.windows, pw)
		return true
	}
	if mc := ev.GetMemberChanged(); mc != nil {
		if ev.GetSeq() != 0 {
			s.fail("member changed with seq %d", ev.GetSeq())
		}
		s.members = append(s.members, mc.GetUserId())
		return true
	}
	if mr := ev.GetMyRating(); mr != nil {
		if ev.GetSeq() != 0 || s.display != 0 {
			s.fail("my rating with seq %d to display %d", ev.GetSeq(), s.display)
		}
		s.myRatings = append(s.myRatings, mr)
		return true
	}
	if ma := ev.GetMusicAdded(); ma != nil {
		if ev.GetSeq() != 0 || !s.music {
			s.fail("music added with seq %d to a subscriber that wants it: %v", ev.GetSeq(), s.music)
		}
		s.musicAdded = append(s.musicAdded, ma)
		return true
	}
	if ev.GetTagsChanged() != nil {
		if ev.GetSeq() != 0 {
			s.fail("tags changed with seq %d", ev.GetSeq())
		}
		s.tagsChanged++
		return true
	}
	if ev.GetRoomEventsChanged() != nil {
		if ev.GetSeq() != 0 || s.noRoomEvents {
			s.fail("room events changed with seq %d to a subscriber that wants it: %v", ev.GetSeq(), !s.noRoomEvents)
		}
		s.eventsChanged++
		return true
	}
	if ev.GetProgressChanged() != nil {
		if ev.GetSeq() != 0 || !s.progress {
			s.fail("progress with seq %d to a subscriber that wants it: %v", ev.GetSeq(), s.progress)
		}
		s.events = append(s.events, ev)
		return true
	}
	s.events = append(s.events, ev)
	s.apply(ev)
	return true
}

func (s *subscriber) fail(format string, args ...any) {
	if s.modelErr == nil {
		s.modelErr = fmt.Errorf(format, args...)
	}
}

func (s *subscriber) apply(ev *kookboxv1.Event) {
	if snap := ev.GetSnapshot(); snap != nil {
		s.lastSeq = ev.GetSeq()
		s.nowID = snap.GetNowPlaying().GetId()
		s.theme = snap.GetTheme()
		s.present = map[string]*kookboxv1.PresentUser{}
		for _, p := range snap.GetPresent() {
			s.present[p.GetUserId()] = p
		}
		s.queue = s.queue[:0]
		for _, e := range snap.GetQueue() {
			s.queue = append(s.queue, e.GetId())
		}
		return
	}
	if ev.GetSeq() != s.lastSeq+1 {
		s.fail("seq %d after %d", ev.GetSeq(), s.lastSeq)
	}
	s.lastSeq = ev.GetSeq()
	if tc := ev.GetTrackChanged(); tc != nil {
		s.nowID = tc.GetEntry().GetId()
	}
	if th := ev.GetThemeChanged(); th != nil {
		s.theme = th.GetTheme()
	}
	if pc := ev.GetPresenceChanged(); pc != nil {
		if pc.GetOnline() {
			s.present[pc.GetUser().GetUserId()] = pc.GetUser()
		} else {
			delete(s.present, pc.GetUser().GetUserId())
		}
	}
	for _, op := range ev.GetQueueChanged().GetOps() {
		switch {
		case op.GetInsert() != nil:
			i := int(op.GetInsert().GetIndex())
			if i > len(s.queue) {
				s.fail("insert at %d into %d", i, len(s.queue))
				return
			}
			s.queue = slices.Insert(s.queue, i, op.GetInsert().GetEntry().GetId())
		case op.GetRemove() != nil:
			i := slices.Index(s.queue, op.GetRemove().GetEntryId())
			if i < 0 {
				s.fail("remove unknown %s", op.GetRemove().GetEntryId())
				return
			}
			s.queue = slices.Delete(s.queue, i, i+1)
		case op.GetMove() != nil:
			i := slices.Index(s.queue, op.GetMove().GetEntryId())
			to := int(op.GetMove().GetToIndex())
			if i < 0 || to >= len(s.queue) {
				s.fail("move %s to %d in %d", op.GetMove().GetEntryId(), to, len(s.queue))
				return
			}
			id := s.queue[i]
			s.queue = slices.Insert(slices.Delete(s.queue, i, i+1), to, id)
		}
	}
}

func (s *subscriber) trackChanges() []*kookboxv1.Event {
	s.mu.Lock()
	defer s.mu.Unlock()
	var out []*kookboxv1.Event
	for _, ev := range s.events {
		if ev.GetTrackChanged() != nil {
			out = append(out, ev)
		}
	}
	return out
}

func (s *subscriber) snapshotCount() int {
	s.mu.Lock()
	defer s.mu.Unlock()
	n := 0
	for _, ev := range s.events {
		if ev.GetSnapshot() != nil {
			n++
		}
	}
	return n
}

func (s *subscriber) firstSnapshot() *kookboxv1.Snapshot {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.events[0].GetSnapshot()
}

type roomState struct {
	head     string
	upcoming []string
	kinds    []Kind
	seq      uint64
	epoch    string
	subs     int
	theme    *kookboxv1.ResolvedTheme
}

func stateOf(t *testing.T, r *Room) roomState {
	t.Helper()
	var s roomState
	if !r.do(func() {
		if r.head != nil {
			s.head = r.head.key()
		}
		for _, e := range r.upcoming {
			s.upcoming = append(s.upcoming, e.key())
			s.kinds = append(s.kinds, e.Kind)
		}
		s.seq, s.epoch, s.subs, s.theme = r.seq, r.epoch, len(r.subs), r.theme.out
	}) {
		t.Fatal("room closed")
	}
	return s
}

func checkModel(t *testing.T, r *Room, sub *subscriber) {
	t.Helper()
	st := stateOf(t, r)
	sub.mu.Lock()
	defer sub.mu.Unlock()
	if sub.modelErr != nil {
		t.Fatal(sub.modelErr)
	}
	if !proto.Equal(sub.theme, st.theme) {
		t.Fatalf("client theme %v; room theme %v", sub.theme, st.theme)
	}
	if sub.nowID != st.head || !slices.Equal(sub.queue, st.upcoming) || sub.lastSeq != st.seq {
		t.Fatalf("client model now=%s queue=%v seq=%d; room now=%s queue=%v seq=%d",
			sub.nowID, sub.queue, sub.lastSeq, st.head, st.upcoming, st.seq)
	}
}

func startRoom(t *testing.T, cfg Config) (*Room, context.CancelFunc) {
	t.Helper()
	if cfg.Slug == "" {
		cfg.Slug = "test"
	}
	if cfg.Logger == nil {
		cfg.Logger = slog.New(slog.DiscardHandler)
	}
	r := New(cfg)
	ctx, cancel := context.WithCancel(context.Background())
	go func() { _ = r.Run(ctx) }()
	t.Cleanup(func() {
		cancel()
		<-r.Done()
	})
	return r, cancel
}

func join(t *testing.T, r *Room, sub *subscriber, epoch string, lastSeq uint64) {
	t.Helper()
	r.Join(sub, epoch, lastSeq)
	stateOf(t, r)
}

func request(t *testing.T, r *Room, trackID int64) string {
	t.Helper()
	res, e := r.Request(context.Background(), auth.Principal{UserID: "dev:amy"},
		&kookboxv1.Request{Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: fmt.Sprint(trackID)}}})
	if e != nil {
		t.Fatalf("request %d: %v", trackID, e)
	}
	stateOf(t, r)
	return res.GetEntryIds()[0]
}

func notPlaying(t *testing.T, r *Room, a, b int64) int64 {
	t.Helper()
	var head int64
	if !r.do(func() {
		if r.head != nil {
			head = r.head.Track.ID
		}
	}) {
		t.Fatal("room closed")
	}
	if head == a {
		return b
	}
	return a
}

func (m *memStore) Events(context.Context, int64) ([]StoredEvent, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	return slices.Clone(m.events), m.eventErr
}

func (m *memStore) PutEvent(_ context.Context, _ int64, e StoredEvent, _ string, _ time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.eventErr != nil {
		return m.eventErr
	}
	for _, t := range slices.Concat(e.Limit.Filter.Only, e.Limit.Filter.Never) {
		if m.known != nil && !m.known[t] {
			return ErrUnknownTag{Tag: t}
		}
	}
	e.Managed = false
	m.events = slices.DeleteFunc(m.events, func(x StoredEvent) bool { return x.ID == e.ID })
	m.events = append(m.events, e)
	return nil
}

func (m *memStore) InstallPack(_ context.Context, _ int64, e StoredEvent, _ time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.eventErr != nil {
		return m.eventErr
	}
	if m.packs[e.ID] {
		return nil
	}
	if m.packs == nil {
		m.packs = map[string]bool{}
	}
	m.packs[e.ID] = true
	if !slices.ContainsFunc(m.events, func(x StoredEvent) bool { return x.ID == e.ID }) {
		e.Managed = true
		m.events = append(m.events, e)
	}
	return nil
}

func (m *memStore) DeleteEvent(_ context.Context, _ int64, id string) (bool, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	n := len(m.events)
	m.events = slices.DeleteFunc(m.events, func(x StoredEvent) bool { return x.ID == id })
	return len(m.events) < n, m.eventErr
}

func (m *memStore) Unfit(_ context.Context, _ int64, ids []int64, s Season) (out, filtered []int64, _ error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, id := range ids {
		if !m.inSeason(id, s) {
			out = append(out, id)
		}
		if !m.passes(id, s) {
			filtered = append(filtered, id)
		}
	}
	return out, filtered, nil
}

func (m *memStore) passes(id int64, s Season) bool {
	f := m.filter
	if len(s.Filter.Only) > 0 {
		f.Only = s.Filter.Only
	}
	return m.fits(id, f) && !m.tagged(id, s.Filter.Never)
}

func (m *memStore) fits(id int64, f TagFilter) bool {
	return (len(f.Only) == 0 || m.tagged(id, f.Only)) && !m.tagged(id, f.Never)
}

func (m *memStore) Outside(_ context.Context, ids []int64, f TagFilter) ([]int64, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	return slices.DeleteFunc(slices.Clone(ids), func(id int64) bool { return m.fits(id, f) }), nil
}

func (m *memStore) TagFilter(context.Context, int64) (TagFilter, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	return TagFilter{Only: slices.Clone(m.filter.Only), Never: slices.Clone(m.filter.Never)}, nil
}

func (m *memStore) SetTagFilter(ctx context.Context, roomID int64, f TagFilter, s Season, skip []string, now time.Time) (TagFilter, int, error) {
	m.mu.Lock()
	if m.known != nil {
		for _, t := range slices.Concat(f.Only, f.Never) {
			if !m.known[t] {
				m.mu.Unlock()
				return TagFilter{}, 0, ErrUnknownTag{Tag: t}
			}
		}
	}
	old := m.filter
	m.filter = f
	m.setFilters++
	m.mu.Unlock()
	n, err := m.FilterMatches(ctx, roomID, s, skip, now)
	return old, n, err
}

func (m *memStore) FilterMatches(_ context.Context, _ int64, s Season, skip []string, now time.Time) (int, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	n := 0
	for id, t := range m.tracks {
		if m.live(id) && !m.banned(id, now) && m.inSeason(id, s) && m.passes(id, s) && !slices.Contains(skip, t.Source) {
			n++
		}
	}
	return n, nil
}
