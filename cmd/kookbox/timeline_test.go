package main

import (
	"context"
	"errors"
	"fmt"
	"path/filepath"
	"slices"
	"sync"
	"testing"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/source/spotify"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

const (
	streamSideName = "stream"
	deviceSideName = "device"
)

type audible struct {
	side, key string
	from, to  time.Time
}

type audibleLog struct {
	mu     sync.Mutex
	done   []audible
	open   map[string]audible
	pauses [][2]time.Time
}

func (l *audibleLog) start(side, key string) {
	l.mu.Lock()
	defer l.mu.Unlock()
	if l.open == nil {
		l.open = map[string]audible{}
	}
	if _, ok := l.open[side]; !ok {
		l.open[side] = audible{side: side, key: key, from: time.Now()}
	}
}

func (l *audibleLog) stop(side string, at time.Time) {
	l.mu.Lock()
	defer l.mu.Unlock()
	if a, ok := l.open[side]; ok {
		a.to = at
		l.done = append(l.done, a)
		delete(l.open, side)
	}
}

func (l *audibleLog) playing(side string) bool {
	l.mu.Lock()
	defer l.mu.Unlock()
	_, ok := l.open[side]
	return ok
}

func (l *audibleLog) snapshot() []audible {
	l.mu.Lock()
	defer l.mu.Unlock()
	out := slices.Clone(l.done)
	for _, a := range l.open {
		a.to = time.Now()
		out = append(out, a)
	}
	slices.SortFunc(out, func(a, b audible) int { return a.from.Compare(b.from) })
	return out
}

func (l *audibleLog) startsBetween(from, to time.Time) []audible {
	var out []audible
	for _, a := range l.snapshot() {
		if a.from.After(from) && a.from.Before(to) {
			out = append(out, a)
		}
	}
	return out
}

// simStream mirrors the mixer: one current item, the cue starts gaplessly when it ends.
type simStream struct {
	mu      sync.Mutex
	emit    func(room.PlayerEvent)
	log     *audibleLog
	cur     *room.Item
	next    *room.Item
	paused  bool
	left    time.Duration
	resumed time.Time
	gen     int
}

func (s *simStream) Cue(it *room.Item) {
	s.mu.Lock()
	if it != nil && s.cur != nil && it.EntryID == s.cur.EntryID {
		it = nil
	}
	s.next = it
	evs := s.advance()
	s.mu.Unlock()
	s.send(evs)
}

func (s *simStream) advance() []room.PlayerEvent {
	if s.cur != nil || s.next == nil || s.paused {
		return nil
	}
	s.cur, s.next = s.next, nil
	s.left = s.cur.Track.Duration
	s.run()
	return []room.PlayerEvent{{Kind: room.Started, EntryID: s.cur.EntryID, OnStream: true}}
}

func (s *simStream) run() {
	s.gen++
	gen, id := s.gen, s.cur.EntryID
	s.resumed = time.Now()
	s.log.start(streamSideName, id)
	time.AfterFunc(s.left, func() {
		s.mu.Lock()
		if s.gen != gen {
			s.mu.Unlock()
			return
		}
		evs := s.end(id)
		s.mu.Unlock()
		s.send(evs)
	})
}

func (s *simStream) end(id string) []room.PlayerEvent {
	if s.cur == nil || s.cur.EntryID != id {
		return nil
	}
	s.gen++
	s.log.stop(streamSideName, time.Now())
	s.cur = nil
	return append([]room.PlayerEvent{{Kind: room.Ended, EntryID: id, OnStream: true}}, s.advance()...)
}

func (s *simStream) send(evs []room.PlayerEvent) {
	for _, ev := range evs {
		s.emit(ev)
	}
}

func (s *simStream) Skip(id string) {
	s.mu.Lock()
	evs := s.end(id)
	s.mu.Unlock()
	s.send(evs)
}

func (s *simStream) Pause() {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.paused {
		return
	}
	s.paused = true
	if s.cur != nil {
		s.gen++
		s.left -= time.Since(s.resumed)
		s.log.stop(streamSideName, time.Now())
	}
}

func (s *simStream) Resume() {
	s.mu.Lock()
	if !s.paused {
		s.mu.Unlock()
		return
	}
	s.paused = false
	var evs []room.PlayerEvent
	if s.cur != nil {
		s.run()
	} else {
		evs = s.advance()
	}
	s.mu.Unlock()
	s.send(evs)
}

func (s *simStream) SetVolume(int) {}

func (s *simStream) stall(on bool) {
	s.mu.Lock()
	cur := s.cur
	s.mu.Unlock()
	if cur == nil {
		return
	}
	kind := room.Unstalled
	if on {
		kind = room.Stalled
	}
	s.emit(room.PlayerEvent{Kind: kind, EntryID: cur.EntryID, OnStream: true})
}

// simConnect is a Connect device behind the Web API: tracks end on their own, progress freezes just before the end.
type simConnect struct {
	mu        sync.Mutex
	log       *audibleLog
	durs      map[string]time.Duration
	uri       string
	playing   bool
	base      time.Duration
	since     time.Time
	gen       int
	plays     int
	ignore    map[string]bool
	playDelay map[string]time.Duration
	failState int
}

const simFreeze = 30 * time.Millisecond

func (d *simConnect) progress() time.Duration {
	if !d.playing {
		return d.base
	}
	return d.base + time.Since(d.since)
}

func (d *simConnect) State(context.Context) (*spotify.PlayerState, error) {
	d.mu.Lock()
	defer d.mu.Unlock()
	if d.failState > 0 {
		d.failState--
		return nil, errors.New("sim: connection reset")
	}
	if d.uri == "" {
		return nil, nil
	}
	dur := d.durs[d.uri]
	pr := min(d.progress(), dur-simFreeze)
	if !d.playing && d.base == 0 {
		pr = 0
	}
	st := &spotify.PlayerState{Device: spotify.Device{ID: "dev-1"}, IsPlaying: d.playing, ProgressMS: pr.Milliseconds()}
	st.Item = &struct {
		URI        string `json:"uri"`
		DurationMS int64  `json:"duration_ms"`
	}{URI: d.uri, DurationMS: dur.Milliseconds()}
	return st, nil
}

func (d *simConnect) Play(_ context.Context, _, uri string, _ time.Duration) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.plays++
	if d.ignore[uri] {
		return nil
	}
	if delay := d.playDelay[uri]; delay > 0 {
		time.AfterFunc(delay, func() {
			d.mu.Lock()
			defer d.mu.Unlock()
			d.begin(uri)
		})
		return nil
	}
	d.begin(uri)
	return nil
}

func (d *simConnect) begin(uri string) {
	d.halt()
	d.uri, d.base = uri, 0
	d.resume()
}

func (d *simConnect) resume() {
	if d.playing || d.uri == "" {
		return
	}
	d.playing, d.since = true, time.Now()
	d.gen++
	gen, left := d.gen, d.durs[d.uri]-d.base
	d.log.start(deviceSideName, d.uri)
	time.AfterFunc(left, func() {
		d.mu.Lock()
		defer d.mu.Unlock()
		if d.gen == gen && d.playing {
			d.playing, d.base = false, 0
			d.gen++
			d.log.stop(deviceSideName, time.Now())
		}
	})
}

func (d *simConnect) halt() {
	if d.playing {
		d.base, d.playing = d.progress(), false
		d.gen++
		d.log.stop(deviceSideName, time.Now())
	}
}

func (d *simConnect) Resume(context.Context, string) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.resume()
	return nil
}

func (d *simConnect) Pause(context.Context, string) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.halt()
	return nil
}

func (d *simConnect) RepeatOff(context.Context, string) error       { return nil }
func (d *simConnect) SetVolume(context.Context, string, int) error  { return nil }
func (d *simConnect) hostPause()                                    { _ = d.Pause(context.Background(), "") }
func (d *simConnect) set(f func(d *simConnect))                     { d.mu.Lock(); f(d); d.mu.Unlock() }
func spotifySimID(trackID int64) string                             { return fmt.Sprintf("%022d", trackID) }
func (tl *timeline) principal() auth.Principal                      { return auth.Principal{UserID: "host"} }
func (tl *timeline) ctx() context.Context                           { return tl.t.Context() }
func (simRouterPerms) Allows(string, rules.Permission) bool         { return true }
func (simRouterPerms) Role(string) (rules.Role, bool)               { return rules.RoleOwner, true }
func (tl *timeline) failures() []room.PlayerEvent                   { return tl.kind(room.Failed) }
func (tl *timeline) ends() []room.PlayerEvent                       { return tl.kind(room.Ended) }
func (tl *timeline) waitStarted(side string) string                 { return tl.waitStartedAfter(side, 0) }
func (tl *timeline) lastStarted(side string) (string, int)          { return tl.lastOf(side, room.Started) }
func (r *simRouter) revoke(err error)                               { r.mu.Lock(); r.err = err; r.mu.Unlock() }
func (r *simRouter) current() *spotify.ConnectPlayer                { r.mu.Lock(); defer r.mu.Unlock(); return r.last }
func (tl *timeline) seen(id string, kind room.PlayerEventKind) bool { return tl.indexOf(id, kind) >= 0 }
func (tl *timeline) sideOf(id string) string                        { tl.mu.Lock(); defer tl.mu.Unlock(); return tl.sides[id] }

type simRouterPerms struct{ rules.Listener }

type simRouter struct {
	mu     sync.Mutex
	dev    *simConnect
	err    error
	timing spotify.Timings
	last   *spotify.ConnectPlayer
	tap    func(side string, ev room.PlayerEvent)
}

func (r *simRouter) Owns(src string) bool { return src == spotify.ID }

func (r *simRouter) Device(context.Context, string) (string, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	return "dev-1", r.err
}

func (r *simRouter) allowed(context.Context) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	return r.err
}

func (r *simRouter) NewPlayer(_, deviceID string, emit func(room.PlayerEvent)) devicePlayer {
	p := spotify.NewConnectPlayer(spotify.PlayerConfig{
		Remote: r.dev, DeviceID: deviceID, Allowed: r.allowed, Timings: r.timing,
		TrackID: func(_ context.Context, t room.Track) (string, error) { return spotifySimID(t.ID), nil },
		Emit: func(ev room.PlayerEvent) {
			r.tap(deviceSideName, ev)
			emit(ev)
		},
	})
	r.mu.Lock()
	r.last = p
	r.mu.Unlock()
	return p
}

type sideEvent struct {
	side string
	ev   room.PlayerEvent
	at   time.Time
}

type timeline struct {
	t        *testing.T
	room     *room.Room
	stream   *simStream
	dev      *simConnect
	router   *simRouter
	log      *audibleLog
	seg      room.Player
	handover time.Duration
	// blip is the longest overlap tolerated, for a late Play that is paused as soon as it is seen.
	blip  time.Duration
	blips int

	mu    sync.Mutex
	evs   []sideEvent
	sides map[string]string
	cues  []*room.Item
}

type cueTap struct {
	*segmentPlayer
	tl *timeline
}

func (c cueTap) Cue(it *room.Item) {
	if it != nil {
		c.tl.mu.Lock()
		c.tl.cues = append(c.tl.cues, it)
		side := streamSideName
		if it.Track.Source == spotify.ID {
			side = deviceSideName
		}
		c.tl.sides[it.EntryID] = side
		c.tl.mu.Unlock()
	}
	c.segmentPlayer.Cue(it)
}

type timelineOpts struct {
	local, spot       int
	localDur, spotDur time.Duration
	handover          time.Duration
	// order draws L (local) and S (Spotify) tracks in this repeating pattern.
	order string
}

func patternDraws(order string, local, spot []int64) func() int64 {
	var i, li, si int
	return func() int64 {
		c := order[i%len(order)]
		i++
		if c == 'S' {
			si++
			return spot[si%len(spot)]
		}
		li++
		return local[li%len(local)]
	}
}

func fastConnectTimings() spotify.Timings {
	return spotify.Timings{StartPoll: 5 * time.Millisecond, StartTimeout: time.Second, MidPoll: 50 * time.Millisecond,
		NearPoll: 20 * time.Millisecond, NearWindow: 300 * time.Millisecond, FinalPoll: 10 * time.Millisecond,
		FinalWindow: 150 * time.Millisecond, StopSettle: 20 * time.Millisecond, CallTimeout: time.Second}
}

func newTimeline(t *testing.T, o timelineOpts) *timeline {
	t.Helper()
	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	rm, err := st.EnsureRoom(t.Context(), "main", "Main")
	if err != nil {
		t.Fatal(err)
	}
	log := &audibleLog{}
	dev := &simConnect{log: log, durs: map[string]time.Duration{}, ignore: map[string]bool{}, playDelay: map[string]time.Duration{}}
	add := func(src, ref string, d time.Duration) int64 {
		id, err := st.UpsertTrack(t.Context(), db.UpsertTrackParams{Source: src, SourceRef: ref, Title: ref, DurationMs: d.Milliseconds(), Now: 1})
		if err != nil {
			t.Fatal(err)
		}
		return id
	}
	var localIDs, spotIDs []int64
	for i := range o.local {
		localIDs = append(localIDs, add("local", fmt.Sprintf("/m/%d.mp3", i), o.localDur))
	}
	for i := range o.spot {
		id := add(spotify.ID, fmt.Sprintf("sp%d", i), o.spotDur)
		spotIDs = append(spotIDs, id)
		dev.durs[spotify.URI(spotifySimID(id))] = o.spotDur
	}
	tl := &timeline{t: t, dev: dev, log: log, handover: o.handover, sides: map[string]string{}}
	tl.stream = &simStream{log: log}
	tl.router = &simRouter{dev: dev, timing: fastConnectTimings(), tap: tl.record}
	stream := func(_ string, emit func(room.PlayerEvent)) (room.Player, func(), error) {
		tl.stream.emit = func(ev room.PlayerEvent) {
			tl.record(streamSideName, ev)
			emit(ev)
		}
		return tl.stream, func() {}, nil
	}
	segs := segmentPlayers(stream, tl.router, o.handover)
	players := func(slug string, emit func(room.PlayerEvent)) (room.Player, func(), error) {
		p, stop, err := segs(slug, func(ev room.PlayerEvent) {
			tl.record("room", ev)
			emit(ev)
		})
		if err != nil {
			return nil, nil, err
		}
		tl.seg = p
		return cueTap{segmentPlayer: p.(*segmentPlayer), tl: tl}, stop, nil
	}
	tl.room = room.New(room.Config{ID: rm.ID, Slug: "main", Store: &soakStore{SQLStore: room.NewSQLStore(st), next: patternDraws(o.order, localIDs, spotIDs)}, Players: players,
		Permissions: simRouterPerms{}, Logger: discard(), Upcoming: 3, PollDuration: 150 * time.Millisecond,
		CueGrace: o.handover + time.Second})
	ctx, cancel := context.WithCancel(context.Background())
	go func() { _ = tl.room.Run(ctx) }()
	t.Cleanup(func() {
		cancel()
		<-tl.room.Done()
	})
	return tl
}

func (tl *timeline) record(side string, ev room.PlayerEvent) {
	tl.mu.Lock()
	tl.evs = append(tl.evs, sideEvent{side: side, ev: ev, at: time.Now()})
	tl.mu.Unlock()
}

func (tl *timeline) roomEvents() []sideEvent {
	tl.mu.Lock()
	defer tl.mu.Unlock()
	var out []sideEvent
	for _, e := range tl.evs {
		if e.side == "room" {
			out = append(out, e)
		}
	}
	return out
}

func (tl *timeline) kind(k room.PlayerEventKind) []room.PlayerEvent {
	var out []room.PlayerEvent
	for _, e := range tl.roomEvents() {
		if e.ev.Kind == k {
			out = append(out, e.ev)
		}
	}
	return out
}

func (tl *timeline) lastOf(side string, k room.PlayerEventKind) (string, int) {
	tl.mu.Lock()
	defer tl.mu.Unlock()
	n := 0
	id := ""
	for _, e := range tl.evs {
		if e.side == side && e.ev.Kind == k {
			n++
			id = e.ev.EntryID
		}
	}
	return id, n
}

func (tl *timeline) indexOf(id string, k room.PlayerEventKind) int {
	for i, e := range tl.roomEvents() {
		if e.ev.EntryID == id && e.ev.Kind == k {
			return i
		}
	}
	return -1
}

func (tl *timeline) waitFor(within time.Duration, what string, cond func() bool) {
	tl.t.Helper()
	deadline := time.Now().Add(within)
	for !cond() {
		if time.Now().After(deadline) {
			tl.t.Fatalf("timed out waiting for %s", what)
		}
		time.Sleep(2 * time.Millisecond)
	}
}

func (tl *timeline) waitStartedAfter(side string, n int) string {
	tl.t.Helper()
	var id string
	tl.waitFor(10*time.Second, side+" start", func() bool {
		var c int
		id, c = tl.lastStarted(side)
		return c > n
	})
	return id
}

func (tl *timeline) skip() {
	tl.t.Helper()
	if err := tl.room.Next(tl.ctx(), "host"); err != nil {
		tl.t.Fatal(err)
	}
}

func (tl *timeline) skipEntry(entry string) {
	_, _ = tl.room.Skip(tl.ctx(), tl.principal(), &kookboxv1.Skip{EntryId: entry})
}

func (tl *timeline) voteOff(entry string) {
	tl.t.Helper()
	if _, e := tl.room.Vote(tl.ctx(), tl.principal(), &kookboxv1.Vote{EntryId: entry, Choice: kookboxv1.VoteChoice_VOTE_CHOICE_SKIP}); e != nil {
		tl.t.Fatalf("vote: %v", e)
	}
}

func (tl *timeline) transport(paused bool) {
	tl.t.Helper()
	if _, e := tl.room.SetTransport(tl.ctx(), tl.principal(), &kookboxv1.SetTransport{Paused: paused}); e != nil {
		tl.t.Fatalf("transport: %v", e)
	}
}

func (tl *timeline) resumeAfterPausedSkip(cur string, asked time.Time) {
	tl.t.Helper()
	tl.waitFor(2*time.Second, "end of "+cur, func() bool { return tl.seen(cur, room.Ended) })
	time.Sleep(150 * time.Millisecond)
	resumed := time.Now()
	if starts := tl.log.startsBetween(asked, resumed); len(starts) > 0 {
		tl.t.Fatalf("%s started while the room was paused", starts[0].key)
	}
	tl.pauseWindow(asked, resumed)
	tl.transport(false)
}

func (tl *timeline) pauseWindow(from, to time.Time) {
	tl.log.mu.Lock()
	tl.log.pauses = append(tl.log.pauses, [2]time.Time{from, to})
	tl.log.mu.Unlock()
}

func (tl *timeline) checkAudible(toDevice, toStream time.Duration) (int, int) {
	tl.t.Helper()
	ivs := tl.log.snapshot()
	tl.log.mu.Lock()
	pauses := slices.Clone(tl.log.pauses)
	tl.log.mu.Unlock()
	inPause := func(a, b time.Time) bool {
		for _, p := range pauses {
			if a.Before(p[1]) && b.After(p[0]) {
				return true
			}
		}
		return false
	}
	var nDev, nStream int
	if len(ivs) == 0 {
		return 0, 0
	}
	prev := ivs[0]
	for _, cur := range ivs[1:] {
		if cur.from.Before(prev.to) && tl.blip > 0 && cur.to.Sub(cur.from) <= tl.blip && !cur.to.After(prev.to) {
			tl.blips++
			continue
		}
		if cur.from.Before(prev.to) {
			tl.t.Fatalf("overlap: %s %s until %v, %s %s from %v", prev.side, prev.key,
				prev.to.Format("15:04:05.000"), cur.side, cur.key, cur.from.Format("15:04:05.000"))
		}
		if prev.side == cur.side || inPause(prev.to, cur.from) {
			prev = cur
			continue
		}
		gap, bound := cur.from.Sub(prev.to), toStream
		if cur.side == deviceSideName {
			bound = toDevice
			nDev++
		} else {
			nStream++
		}
		if gap > bound {
			tl.dump()
			tl.t.Errorf("%s → %s gap %v, want ≤ %v", prev.side, cur.side, gap, bound)
		}
		prev = cur
	}
	return nDev, nStream
}

func (tl *timeline) checkOrder() {
	tl.t.Helper()
	playing := ""
	for _, e := range tl.roomEvents() {
		switch e.ev.Kind {
		case room.Started:
			if playing != "" {
				tl.t.Fatalf("%s started while %s still playing", e.ev.EntryID, playing)
			}
			playing = e.ev.EntryID
		case room.Ended:
			if e.ev.EntryID != playing {
				tl.t.Fatalf("%s ended, but %q was playing", e.ev.EntryID, playing)
			}
			playing = ""
		}
	}
}

func TestTimelineAlternatesWithoutOverlap(t *testing.T) {
	tl := newTimeline(t, timelineOpts{local: 10, spot: 10, localDur: 250 * time.Millisecond, spotDur: 400 * time.Millisecond,
		handover: 80 * time.Millisecond, order: "LSLSSLLS"})
	tl.waitFor(30*time.Second, "20 tracks", func() bool { return len(tl.ends()) >= 20 })
	if f := tl.failures(); len(f) > 0 {
		t.Fatalf("failures: %+v", f)
	}
	for _, e := range tl.ends() {
		if e.Err != nil {
			t.Fatalf("errored end: %+v", e)
		}
	}
	tl.checkOrder()
	nDev, nStream := tl.checkAudible(tl.handover+400*time.Millisecond, 400*time.Millisecond)
	if nDev < 2 || nStream < 2 {
		t.Fatalf("only %d crossings to the device and %d to the stream", nDev, nStream)
	}
}

func TestTimelineSkipPaths(t *testing.T) {
	tl := newTimeline(t, timelineOpts{local: 6, spot: 6, localDur: 20 * time.Second, spotDur: 20 * time.Second,
		handover: 80 * time.Millisecond, order: "LLS"})
	covered := map[[2]string]bool{}
	actions := []string{"skip", "vote", "stalled", "paused"}
	for i := 0; len(covered) < 2*len(actions); i++ {
		if i > 80 {
			t.Fatalf("covered only %v", covered)
		}
		var cur, side string
		tl.waitFor(10*time.Second, "something playing", func() bool {
			cur = ""
			for _, s := range []string{streamSideName, deviceSideName} {
				if tl.log.playing(s) {
					id, _ := tl.lastStarted(s)
					cur, side = id, s
				}
			}
			return cur != "" && !tl.seen(cur, room.Ended)
		})
		time.Sleep(30 * time.Millisecond)
		asked := time.Now()
		action := actions[i%len(actions)]
		covered[[2]string{side, action}] = true
		switch i % 4 {
		case 0:
			tl.skip()
		case 1:
			tl.voteOff(cur)
		case 2:
			held := room.Stalled
			if side == deviceSideName {
				tl.dev.hostPause()
				held = room.HeldExternally
			} else {
				tl.stream.stall(true)
			}
			tl.waitFor(2*time.Second, "hold of "+cur, func() bool { return tl.seen(cur, held) })
			tl.skip()
			if held == room.HeldExternally {
				tl.resumeAfterPausedSkip(cur, asked)
			}
		case 3:
			tl.transport(true)
			tl.skip()
			tl.resumeAfterPausedSkip(cur, asked)
		}
		tl.waitFor(2*time.Second, "end of "+cur, func() bool { return tl.seen(cur, room.Ended) })
		if i%4 != 1 && i%4 != 3 {
			if d := time.Since(asked); d > time.Second {
				t.Errorf("%s skip of %s took %v", side, cur, d)
			}
		}
	}
	if f := tl.failures(); len(f) > 0 {
		t.Fatalf("failures: %+v", f)
	}
	tl.checkOrder()
	nDev, nStream := tl.checkAudible(tl.handover+400*time.Millisecond, 400*time.Millisecond)
	if nDev < 1 || nStream < 1 {
		t.Fatalf("only %d crossings to the device and %d to the stream", nDev, nStream)
	}
}

func (tl *timeline) lastCue() *room.Item {
	tl.mu.Lock()
	defer tl.mu.Unlock()
	if len(tl.cues) == 0 {
		return nil
	}
	return tl.cues[len(tl.cues)-1]
}

func TestTimelineRemovesADeviceCueDuringTheDrain(t *testing.T) {
	tl := newTimeline(t, timelineOpts{local: 2, spot: 4, localDur: 200 * time.Millisecond, spotDur: 20 * time.Second,
		handover: 400 * time.Millisecond, order: "LSS"})
	var cue *room.Item
	tl.waitFor(30*time.Second, "a device cue after the stream", func() bool {
		_, n := tl.lastOf(streamSideName, room.Ended)
		cue = tl.lastCue()
		if n == 0 && tl.log.playing(deviceSideName) {
			tl.skip()
			time.Sleep(100 * time.Millisecond)
			return false
		}
		return n > 0 && cue != nil && cue.Track.Source == spotify.ID && !tl.seen(cue.EntryID, room.Started)
	})
	_, devStarts := tl.lastStarted(deviceSideName)
	if _, e := tl.room.Skip(tl.ctx(), tl.principal(), &kookboxv1.Skip{EntryId: cue.EntryID}); e != nil {
		t.Fatalf("skip upcoming: %v", e)
	}
	next := tl.waitStartedAfter(deviceSideName, devStarts)
	if next == cue.EntryID {
		t.Fatalf("removed entry %s played", cue.EntryID)
	}
	tl.checkOrder()
	tl.checkAudible(tl.handover+400*time.Millisecond, 400*time.Millisecond)
}

func TestTimelineIgnoresDuplicateAndStaleSkips(t *testing.T) {
	tl := newTimeline(t, timelineOpts{local: 3, spot: 3, localDur: 20 * time.Second, spotDur: 20 * time.Second,
		handover: 80 * time.Millisecond, order: "SLSL"})
	for _, side := range []string{deviceSideName, streamSideName} {
		var cur string
		tl.waitFor(20*time.Second, side+" playing", func() bool {
			if tl.log.playing(side) {
				cur, _ = tl.lastStarted(side)
			}
			if cur == "" || tl.seen(cur, room.Ended) {
				cur = ""
				if !tl.log.playing(deviceSideName) && !tl.log.playing(streamSideName) {
					return false
				}
				tl.skip()
				time.Sleep(50 * time.Millisecond)
				return false
			}
			return true
		})
		tl.skipEntry(cur)
		tl.skipEntry(cur)
		tl.seg.Skip(cur)
		tl.waitFor(2*time.Second, "end of "+cur, func() bool { return tl.seen(cur, room.Ended) })
		var next string
		tl.waitFor(3*time.Second, "the replacement", func() bool {
			for _, e := range tl.roomEvents() {
				if e.ev.Kind == room.Started && tl.indexOf(e.ev.EntryID, room.Started) > tl.indexOf(cur, room.Ended) {
					next = e.ev.EntryID
				}
			}
			return next != ""
		})
		tl.seg.Skip(cur)
		time.Sleep(300 * time.Millisecond)
		if tl.seen(next, room.Ended) {
			t.Fatalf("a stale skip of %s ended the replacement %s", cur, next)
		}
		ends := 0
		for _, e := range tl.ends() {
			if e.EntryID == cur {
				ends++
			}
		}
		if ends != 1 {
			t.Fatalf("%s ended %d times", cur, ends)
		}
	}
	tl.checkOrder()
	tl.checkAudible(tl.handover+400*time.Millisecond, 400*time.Millisecond)
}

func TestTimelineStartFailuresHandBackCleanly(t *testing.T) {
	for _, tc := range []struct {
		name    string
		setup   func(d *simConnect, uri string)
		latency time.Duration
		blips   int
	}{
		{"never starts", func(d *simConnect, uri string) { d.ignore[uri] = true }, 0, 0},
		{"starts after the timeout", func(d *simConnect, uri string) { d.playDelay[uri] = 1500 * time.Millisecond }, 0, 1},
		{"starts just inside the timeout", func(d *simConnect, uri string) { d.playDelay[uri] = 900 * time.Millisecond }, 900 * time.Millisecond, 0},
	} {
		t.Run(tc.name, func(t *testing.T) {
			tl := newTimeline(t, timelineOpts{local: 8, spot: 1, localDur: 300 * time.Millisecond, spotDur: 600 * time.Millisecond,
				handover: 80 * time.Millisecond, order: "LLSLLLLLLLLL"})
			for uri := range tl.dev.durs {
				tl.dev.set(func(d *simConnect) { tc.setup(d, uri) })
			}
			tl.blip = 100 * time.Millisecond
			tl.waitFor(10*time.Second, "the spotify item to start or fail", func() bool {
				for _, e := range tl.roomEvents() {
					if tl.sideOf(e.ev.EntryID) == deviceSideName && (e.ev.Kind == room.Failed || e.ev.Kind == room.Ended) {
						return true
					}
				}
				return false
			})
			tl.dev.set(func(d *simConnect) { clear(d.ignore); clear(d.playDelay) })
			n := len(tl.ends())
			tl.waitFor(10*time.Second, "three more tracks", func() bool { return len(tl.ends()) >= n+3 })
			time.Sleep(time.Second)
			tl.checkOrder()
			tl.checkAudible(tl.handover+max(tc.latency, fastConnectTimings().StartTimeout)+400*time.Millisecond, 400*time.Millisecond)
			if tl.blips != tc.blips {
				t.Fatalf("%d late blips, want %d", tl.blips, tc.blips)
			}
		})
	}
}

func TestTimelineRevokedDeviceFallsBackToTheStream(t *testing.T) {
	tl := newTimeline(t, timelineOpts{local: 6, spot: 1, localDur: 300 * time.Millisecond, spotDur: 20 * time.Second,
		handover: 80 * time.Millisecond, order: "SLLL"})
	cur := tl.waitStarted(deviceSideName)
	time.Sleep(100 * time.Millisecond)
	revoked := &room.UnavailableError{Reason: "Spotify was turned off"}
	tl.router.revoke(revoked)
	<-tl.router.current().Recheck()
	tl.waitFor(2*time.Second, "end of "+cur, func() bool { return tl.seen(cur, room.Ended) })
	if tl.log.playing(deviceSideName) {
		t.Fatal("the device still plays after revocation")
	}
	after := time.Now()
	n := len(tl.ends())
	tl.waitFor(10*time.Second, "four more tracks", func() bool { return len(tl.ends()) >= n+4 })
	for _, a := range tl.log.startsBetween(after, time.Now()) {
		if a.side == deviceSideName {
			t.Fatalf("device started %s after revocation", a.key)
		}
	}
	for _, f := range tl.failures() {
		if !errors.As(f.Err, new(*room.UnavailableError)) {
			t.Fatalf("failure %+v, want the revocation", f)
		}
	}
	tl.checkOrder()
	tl.checkAudible(tl.handover+400*time.Millisecond, 400*time.Millisecond)
}

func TestTimelineSpotifyOutageHoldsTheStreamBack(t *testing.T) {
	tl := newTimeline(t, timelineOpts{local: 5, spot: 1, localDur: 300 * time.Millisecond, spotDur: 20 * time.Second,
		handover: 80 * time.Millisecond, order: "SLLL"})
	cur := tl.waitStarted(deviceSideName)
	time.Sleep(100 * time.Millisecond)
	tl.dev.set(func(d *simConnect) { d.failState = 6 })
	tl.skip()
	_, streamStarts := tl.lastStarted(streamSideName)
	tl.waitFor(5*time.Second, "end of "+cur, func() bool { return tl.seen(cur, room.Ended) })
	tl.waitStartedAfter(streamSideName, streamStarts)
	tl.checkOrder()
	tl.checkAudible(tl.handover+400*time.Millisecond, 3*time.Second)
}

func (tl *timeline) dump() {
	tl.mu.Lock()
	defer tl.mu.Unlock()
	for _, e := range tl.evs {
		tl.t.Logf("%s %-6s %d %s %v", e.at.Format("05.000"), e.side, e.ev.Kind, e.ev.EntryID, e.ev.Err)
	}
	for _, a := range tl.log.snapshot() {
		tl.t.Logf("audible %s %s %s-%s", a.side, a.key, a.from.Format("05.000"), a.to.Format("05.000"))
	}
}
