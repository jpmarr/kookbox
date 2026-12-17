package main

import (
	"bytes"
	"cmp"
	"context"
	"encoding/binary"
	"encoding/json"
	"fmt"
	"io"
	"math/rand/v2"
	"net/http"
	"os"
	"path/filepath"
	"runtime"
	"slices"
	"sync"
	"testing"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/mixer"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/source/local"
	"github.com/jpmarr/kookbox/internal/source/spotify"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

const soakSlug = "spotify-soak"

type apiCall struct {
	At     time.Time     `json:"at"`
	Method string        `json:"method"`
	Path   string        `json:"path"`
	Status int           `json:"status"`
	Took   time.Duration `json:"took"`
	Err    string        `json:"err,omitempty"`
}

type stateSample struct {
	At       time.Time `json:"at"`
	Playing  bool      `json:"playing"`
	URI      string    `json:"uri,omitempty"`
	Progress int64     `json:"progress_ms"`
}

type soakEvent struct {
	At    time.Time `json:"at"`
	Side  string    `json:"side"`
	Kind  string    `json:"kind"`
	Entry string    `json:"entry"`
	Err   string    `json:"err,omitempty"`
}

type soakAsk struct {
	At    time.Time `json:"at"`
	What  string    `json:"what"`
	Entry string    `json:"entry"`
	Side  string    `json:"side"`
}

type soakRecorder struct {
	mu      sync.Mutex
	calls   []apiCall
	states  []stateSample
	evs     []soakEvent
	asks    []soakAsk
	loud    []audible
	since   time.Time
	quiet   time.Time
	sides   map[string]string
	durs    map[string]time.Duration
	pauses  [][2]time.Time
	stuck   []time.Time
	playing string
}

func (r *soakRecorder) RoundTrip(req *http.Request) (*http.Response, error) {
	start := time.Now()
	res, err := http.DefaultTransport.RoundTrip(req)
	call := apiCall{At: start, Method: req.Method, Path: req.URL.Path, Took: time.Since(start)}
	if err != nil {
		call.Err = err.Error()
	} else {
		call.Status = res.StatusCode
		if req.Method == http.MethodGet && req.URL.Path == "/v1/me/player" {
			body, _ := io.ReadAll(res.Body)
			_ = res.Body.Close()
			res.Body = io.NopCloser(bytes.NewReader(body))
			s := stateSample{At: time.Now()}
			var st spotify.PlayerState
			if res.StatusCode == http.StatusOK && json.Unmarshal(body, &st) == nil {
				s.Playing, s.Progress = st.IsPlaying, st.ProgressMS
				if st.Item != nil {
					s.URI = st.Item.URI
				}
			}
			r.mu.Lock()
			r.states = append(r.states, s)
			r.mu.Unlock()
		}
	}
	r.mu.Lock()
	r.calls = append(r.calls, call)
	r.mu.Unlock()
	return res, err
}

func (r *soakRecorder) event(side string, ev room.PlayerEvent) {
	r.mu.Lock()
	defer r.mu.Unlock()
	e := soakEvent{At: time.Now(), Side: side, Kind: eventName(ev.Kind), Entry: ev.EntryID}
	if ev.Err != nil {
		e.Err = ev.Err.Error()
	}
	if side == "room" {
		e.Side = r.sides[ev.EntryID]
		switch ev.Kind {
		case room.Started:
			r.playing = ev.EntryID
		case room.Ended, room.Failed:
			if r.playing == ev.EntryID {
				r.playing = ""
			}
		}
	}
	r.evs = append(r.evs, e)
}

func eventName(k room.PlayerEventKind) string {
	switch k {
	case room.Started:
		return "started"
	case room.Ended:
		return "ended"
	case room.Failed:
		return "failed"
	case room.Stalled:
		return "stalled"
	case room.Unstalled:
		return "unstalled"
	case room.Paused:
		return "paused"
	case room.Resumed:
		return "resumed"
	}
	return fmt.Sprint(int(k))
}

func (r *soakRecorder) cued(it *room.Item) {
	r.mu.Lock()
	defer r.mu.Unlock()
	side := streamSideName
	if it.Track.Source == spotify.ID {
		side = deviceSideName
	}
	r.sides[it.EntryID], r.durs[it.EntryID] = side, it.Track.Duration
}

// pcm tracks when the room stream carries sound. Dips shorter than 100 ms count as sound.
func (r *soakRecorder) pcm(loud bool, at time.Time) {
	r.mu.Lock()
	defer r.mu.Unlock()
	switch {
	case loud && r.since.IsZero():
		r.since, r.quiet = at, time.Time{}
	case loud:
		r.quiet = time.Time{}
	case !r.since.IsZero() && r.quiet.IsZero():
		r.quiet = at
	case !r.since.IsZero() && at.Sub(r.quiet) >= 100*time.Millisecond:
		r.loud = append(r.loud, audible{side: streamSideName, from: r.since, to: r.quiet})
		r.since, r.quiet = time.Time{}, time.Time{}
	}
}

func loudBlock(b []byte) bool {
	for i := 0; i+1 < len(b); i += 2 {
		v := int16(binary.LittleEndian.Uint16(b[i:]))
		if v > 16 || v < -16 {
			return true
		}
	}
	return false
}

func (r *soakRecorder) current() (string, string, time.Time) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.playing == "" {
		return "", "", time.Time{}
	}
	for i := len(r.evs) - 1; i >= 0; i-- {
		if e := r.evs[i]; e.Kind == "started" && e.Entry == r.playing && e.Side != "" && e.Side != "room" {
			return r.playing, r.sides[r.playing], e.At
		}
	}
	return r.playing, r.sides[r.playing], time.Now()
}

func (r *soakRecorder) lastTerminal() time.Time {
	r.mu.Lock()
	defer r.mu.Unlock()
	for i := len(r.evs) - 1; i >= 0; i-- {
		if e := r.evs[i]; e.Kind == "ended" || e.Kind == "failed" {
			return e.At
		}
	}
	return time.Time{}
}

func (r *soakRecorder) ended(entry string) bool {
	r.mu.Lock()
	defer r.mu.Unlock()
	for _, e := range r.evs {
		if e.Entry == entry && (e.Kind == "ended" || e.Kind == "failed") {
			return true
		}
	}
	return false
}

func (r *soakRecorder) ask(what, entry, side string) {
	r.mu.Lock()
	r.asks = append(r.asks, soakAsk{At: time.Now(), What: what, Entry: entry, Side: side})
	r.mu.Unlock()
}

// soakStore draws filler from a fixed schedule, so Spotify tracks requested earlier (never autoplay) get played.
type soakStore struct {
	*room.SQLStore
	mu   sync.Mutex
	next func() int64
}

func (s *soakStore) Draw(ctx context.Context, _ int64, _ room.DrawOpts, _ time.Time) (room.Track, bool, error) {
	s.mu.Lock()
	id := s.next()
	s.mu.Unlock()
	t, err := s.Track(ctx, id)
	return t, err == nil, err
}

func soakSchedule(rng *rand.Rand, localIDs, spotIDs []int64) func() int64 {
	var li, si int
	spot := false
	return func() int64 {
		if rng.IntN(6) != 0 {
			spot = !spot
		}
		if spot {
			si++
			return spotIDs[si%len(spotIDs)]
		}
		li++
		return localIDs[li%len(localIDs)]
	}
}

func trackIDs(t *testing.T, st *store.Store, src string, limit int) []int64 {
	t.Helper()
	rows, err := st.DB.QueryContext(t.Context(), `SELECT id FROM tracks WHERE source = ? AND removed_at IS NULL AND admitted = 1
		AND duration_ms BETWEEN 30000 AND 600000 ORDER BY random() LIMIT ?`, src, limit)
	if err != nil {
		t.Fatal(err)
	}
	defer rows.Close()
	var ids []int64
	for rows.Next() {
		var id int64
		if err := rows.Scan(&id); err != nil {
			t.Fatal(err)
		}
		ids = append(ids, id)
	}
	return ids
}

// soakRoom gives the Connect device to a throwaway room and puts every room's Spotify setting back afterwards.
func soakRoom(t *testing.T, st *store.Store) (int64, string) {
	t.Helper()
	ctx := t.Context()
	saved, err := st.ListRoomSpotify(ctx)
	if err != nil {
		t.Fatal(err)
	}
	device, name := os.Getenv("KOOKBOX_SPOTIFY_SOAK_DEVICE"), ""
	for _, rs := range saved {
		if rs.Enabled != 0 && device == "" {
			device, name = rs.DeviceID, rs.DeviceName
		}
	}
	if device == "" {
		t.Fatal("no room has a Spotify device; choose one in a room's Spotify settings or set KOOKBOX_SPOTIFY_SOAK_DEVICE")
	}
	var stale int64
	if err := st.DB.QueryRowContext(ctx, `SELECT id FROM rooms WHERE slug = ?`, soakSlug).Scan(&stale); err == nil {
		dropSoakRoom(t, st, stale)
	}
	rm, err := st.CreateRoom(ctx, db.CreateRoomParams{Slug: soakSlug, Name: "Spotify soak", CreatedAt: time.Now().UnixMilli()})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		ctx := context.Background()
		if _, err := st.DB.ExecContext(ctx, `UPDATE room_spotify SET enabled = 0 WHERE room_id = ?`, rm.ID); err != nil {
			t.Errorf("restore: %v", err)
		}
		for _, rs := range saved {
			if err := st.UpsertRoomSpotify(ctx, db.UpsertRoomSpotifyParams(rs)); err != nil {
				t.Errorf("restore room %d Spotify: %v", rs.RoomID, err)
			}
		}
		dropSoakRoom(t, st, rm.ID)
	})
	if err := st.DisableOtherRoomSpotify(ctx, rm.ID); err != nil {
		t.Fatal(err)
	}
	if err := st.UpsertRoomSpotify(ctx, db.UpsertRoomSpotifyParams{RoomID: rm.ID, DeviceID: device, DeviceName: name, Enabled: 1}); err != nil {
		t.Fatal(err)
	}
	return rm.ID, device
}

func dropSoakRoom(t *testing.T, st *store.Store, id int64) {
	ctx := context.Background()
	for _, q := range []string{`DELETE FROM play_events WHERE room_id = ?`, `DELETE FROM rooms WHERE id = ? AND slug = '` + soakSlug + `'`} {
		if _, err := st.DB.ExecContext(ctx, q, id); err != nil {
			t.Errorf("drop soak room: %v", err)
		}
	}
}

func soakStreams(ctx context.Context, ffmpeg string, open openFunc, crossfade time.Duration, rec *soakRecorder) room.PlayerFactory {
	return func(_ string, emit func(room.PlayerEvent)) (room.Player, func(), error) {
		m := mixer.New(mixer.Config{Crossfade: crossfade, Encoder: mixer.FFmpegEncoder(ffmpeg), Logger: discard(),
			OnEvent: func(e mixer.Event) { forwardMixerEvent(e, emit) }})
		ctx, cancel := context.WithCancel(ctx)
		done := make(chan struct{})
		go func() {
			defer close(done)
			_ = m.Run(ctx)
		}()
		blocks, stopTap := m.SubscribePCM()
		go func() {
			for b := range blocks {
				rec.pcm(loudBlock(b.Data), time.Now())
			}
		}()
		return &mixerPlayer{m: m, open: open}, func() {
			stopTap()
			cancel()
			<-done
		}, nil
	}
}

type soakCueTap struct {
	room.Player
	rec *soakRecorder
}

func (c soakCueTap) Cue(it *room.Item) {
	if it != nil {
		c.rec.cued(it)
	}
	c.Player.Cue(it)
}

// TestSpotifySoak plays an alternating local/Spotify queue on the real Connect device. It needs the server stopped,
// the linked account and the chosen device to itself, and is run by make soak-spotify.
func TestSpotifySoak(t *testing.T) {
	v := os.Getenv("KOOKBOX_SPOTIFY_SOAK")
	if v == "" {
		t.Skip("set KOOKBOX_SPOTIFY_SOAK to a duration (make soak-spotify)")
	}
	total, err := time.ParseDuration(v)
	if err != nil || total <= 0 {
		t.Fatalf("KOOKBOX_SPOTIFY_SOAK: %q", v)
	}
	ffmpeg := lookBinary(discard(), "KOOKBOX_FFMPEG", "ffmpeg")
	if ffmpeg == "" {
		t.Fatal("ffmpeg is required")
	}
	cfg, err := spotifyFromEnv(osEnv, ":8080")
	if err != nil || cfg == nil {
		t.Fatalf("Spotify env (KOOKBOX_SPOTIFY_CLIENT_ID, KOOKBOX_SECRET_KEY): %v", err)
	}
	crossfade, err := crossfadeFromEnv()
	if err != nil {
		t.Fatal(err)
	}
	rec := &soakRecorder{sides: map[string]string{}, durs: map[string]time.Duration{}}
	cfg.transport = rec
	st, err := store.Open(t.Context(), filepath.Join(cmp.Or(os.Getenv("KOOKBOX_DATA"), "data"), "kookbox.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer st.Close()
	roomID, _ := soakRoom(t, st)
	svc := newSpotifyService(cfg, st, headerAuth{rooms: map[string]int64{soakSlug: roomID}}, nil, discard())
	if _, err := svc.Device(t.Context(), soakSlug); err != nil {
		t.Fatalf("the Spotify device isn't usable: %v", err)
	}
	localIDs, spotIDs := trackIDs(t, st, "local", 200), trackIDs(t, st, spotify.ID, 200)
	if len(localIDs) < 4 || len(spotIDs) < 4 {
		t.Fatalf("need at least 4 local and 4 admitted Spotify tracks between 30 s and 10 min, have %d and %d", len(localIDs), len(spotIDs))
	}
	seed := uint64(time.Now().UnixNano())
	rng := rand.New(rand.NewPCG(seed, seed))
	t.Logf("seed %d, %d local and %d Spotify tracks, handover %v, crossfade %v", seed, len(localIDs), len(spotIDs), cfg.handover, crossfade)

	ctx, cancel := context.WithCancel(context.Background())
	set := newSourceSet(st, local.New(st, ffmpeg))
	segs := segmentPlayers(soakStreams(ctx, ffmpeg, set.open, crossfade, rec), svc, cfg.handover)
	players := func(slug string, emit func(room.PlayerEvent)) (room.Player, func(), error) {
		p, stop, err := segs(slug, func(ev room.PlayerEvent) {
			rec.event("room", ev)
			emit(ev)
		})
		if err != nil {
			return nil, nil, err
		}
		return soakCueTap{Player: p, rec: rec}, stop, nil
	}
	sched := &soakStore{SQLStore: room.NewSQLStore(st), next: soakSchedule(rng, localIDs, spotIDs)}
	rm := room.New(room.Config{ID: roomID, Slug: soakSlug, Store: sched, Players: players, Permissions: simRouterPerms{},
		Logger: discard(), Upcoming: 2, PollDuration: 5 * time.Second, CueGrace: cfg.handover + spotify.DefaultStartTimeout})
	go func() { _ = rm.Run(ctx) }()

	start := time.Now()
	baseG := -1
	var baseHeap uint64
	who := auth.Principal{UserID: "soak"}
	nextPause, skips := start.Add(15*time.Minute), 0
	for time.Since(start) < total {
		if baseG < 0 && time.Since(start) > min(2*time.Minute, total/4) {
			baseG, baseHeap = goroutinesAndHeap()
		}
		cur, side, began := rec.current()
		if cur == "" {
			if last := rec.lastTerminal(); !last.IsZero() && time.Since(last) > 15*time.Second {
				rec.mu.Lock()
				if len(rec.stuck) == 0 || rec.stuck[len(rec.stuck)-1].Before(last) {
					rec.stuck = append(rec.stuck, time.Now())
					t.Errorf("nothing started within 15 s of %v", last.Format(time.TimeOnly))
				}
				rec.mu.Unlock()
			}
			time.Sleep(200 * time.Millisecond)
			continue
		}
		rec.mu.Lock()
		dur := rec.durs[cur]
		rec.mu.Unlock()
		natural := dur <= 4*time.Minute && rng.IntN(4) == 0
		at := began.Add(15*time.Second + rand.N(25*time.Second))
		if natural {
			at = began.Add(dur + 30*time.Second)
		}
		for !rec.ended(cur) && time.Now().Before(at) && time.Since(start) < total {
			time.Sleep(100 * time.Millisecond)
		}
		if rec.ended(cur) || time.Since(start) >= total {
			continue
		}
		if natural {
			t.Errorf("%s %s (%v) did not end on its own", side, cur, dur)
		}
		if time.Now().After(nextPause) {
			rec.ask("pause", cur, side)
			from := time.Now()
			if _, e := rm.SetTransport(ctx, who, &kookboxv1.SetTransport{Paused: true}); e != nil {
				t.Errorf("pause: %v", e)
			}
			time.Sleep(5 * time.Second)
			if _, e := rm.SetTransport(ctx, who, &kookboxv1.SetTransport{Paused: false}); e != nil {
				t.Errorf("resume: %v", e)
			}
			rec.mu.Lock()
			rec.pauses = append(rec.pauses, [2]time.Time{from, time.Now().Add(3 * time.Second)})
			rec.mu.Unlock()
			nextPause = time.Now().Add(15 * time.Minute)
			time.Sleep(3 * time.Second)
		}
		skips++
		if skips%5 == 0 {
			rec.ask("vote", cur, side)
			if _, e := rm.Vote(ctx, who, &kookboxv1.Vote{EntryId: cur, Choice: kookboxv1.VoteChoice_VOTE_CHOICE_SKIP}); e != nil {
				t.Errorf("vote: %v", e)
			}
		} else {
			rec.ask("skip", cur, side)
			if err := rm.Next(ctx, "soak"); err != nil {
				t.Errorf("skip: %v", err)
			}
		}
		deadline := time.Now().Add(15 * time.Second)
		for !rec.ended(cur) && time.Now().Before(deadline) {
			time.Sleep(50 * time.Millisecond)
		}
		if !rec.ended(cur) {
			t.Errorf("%s %s did not end within 15 s of being skipped", side, cur)
		}
	}
	elapsed := time.Since(start)
	cancel()
	<-rm.Done()
	time.Sleep(time.Second)
	endG, endHeap := goroutinesAndHeap()
	sum := analyseSoak(rec, cfg.handover)
	sum.Elapsed, sum.Seed = elapsed, seed
	sum.Goroutines, sum.HeapMiB = [2]int{baseG, endG}, [2]float64{mib(baseHeap), mib(endHeap)}
	out := cmp.Or(os.Getenv("KOOKBOX_SPOTIFY_SOAK_OUT"), filepath.Join(os.TempDir(), "kookbox-spotify-soak-"+start.Format("20060102-150405")+".jsonl"))
	if err := writeSoak(out, rec, sum); err != nil {
		t.Error(err)
	}
	t.Logf("results: %s", out)
	sum.report(t, total)
}

func goroutinesAndHeap() (int, uint64) {
	runtime.GC()
	var ms runtime.MemStats
	runtime.ReadMemStats(&ms)
	return runtime.NumGoroutine(), ms.HeapAlloc
}

func mib(b uint64) float64 { return float64(b) / (1 << 20) }

type durStats struct {
	N   int           `json:"n"`
	P50 time.Duration `json:"p50"`
	P95 time.Duration `json:"p95"`
	Max time.Duration `json:"max"`
}

func statsOf(ds []time.Duration) durStats {
	if len(ds) == 0 {
		return durStats{}
	}
	ds = slices.Clone(ds)
	slices.Sort(ds)
	at := func(q float64) time.Duration { return ds[min(len(ds)-1, int(q*float64(len(ds))))] }
	return durStats{N: len(ds), P50: at(0.5), P95: at(0.95), Max: ds[len(ds)-1]}
}

type soakSummary struct {
	Elapsed    time.Duration       `json:"elapsed"`
	Seed       uint64              `json:"seed"`
	Handover   time.Duration       `json:"handover"`
	Tracks     int                 `json:"tracks"`
	Boundaries map[string]int      `json:"boundaries"`
	A          map[string]durStats `json:"a_skip_to_stop"`
	B          map[string]durStats `json:"b_end_to_start"`
	C          map[string]durStats `json:"c_sound_to_sound"`
	Overlaps   int                 `json:"overlaps"`
	Stuck      int                 `json:"stuck"`
	Failed     []soakEvent         `json:"failed,omitempty"`
	ErrEnds    []soakEvent         `json:"errored_ends,omitempty"`
	Status     map[int]int         `json:"api_status"`
	Goroutines [2]int              `json:"goroutines"`
	HeapMiB    [2]float64          `json:"heap_mib"`
}

func analyseSoak(rec *soakRecorder, handover time.Duration) *soakSummary {
	rec.mu.Lock()
	defer rec.mu.Unlock()
	if !rec.since.IsZero() {
		rec.loud = append(rec.loud, audible{side: streamSideName, from: rec.since, to: time.Now()})
	}
	s := &soakSummary{Handover: handover, Boundaries: map[string]int{}, A: map[string]durStats{}, B: map[string]durStats{},
		C: map[string]durStats{}, Status: map[int]int{}, Stuck: len(rec.stuck)}
	for _, c := range rec.calls {
		s.Status[c.Status]++
	}
	inPause := func(t time.Time) bool {
		for _, p := range rec.pauses {
			if !t.Before(p[0]) && !t.After(p[1]) {
				return true
			}
		}
		return false
	}
	ended := map[string]time.Time{}
	room := slices.DeleteFunc(slices.Clone(rec.evs), func(e soakEvent) bool {
		return e.Side != streamSideName && e.Side != deviceSideName
	})
	a, b, c := map[string][]time.Duration{}, map[string][]time.Duration{}, map[string][]time.Duration{}
	var prev *soakEvent
	seen := map[string]bool{}
	for i := range room {
		e := room[i]
		if seen[e.Entry+e.Kind] {
			continue
		}
		seen[e.Entry+e.Kind] = true
		switch e.Kind {
		case "failed":
			s.Failed = append(s.Failed, e)
			ended[e.Entry] = e.At
			prev = &room[i]
		case "ended":
			if e.Err != "" {
				s.ErrEnds = append(s.ErrEnds, e)
			}
			ended[e.Entry] = e.At
			prev = &room[i]
		case "started":
			s.Tracks++
			if prev == nil || inPause(prev.At) {
				continue
			}
			dir := prev.Side + "→" + e.Side
			if prev.Side == e.Side {
				dir = "same:" + e.Side
			}
			s.Boundaries[dir]++
			b[dir] = append(b[dir], e.At.Sub(prev.At))
			switch dir {
			case streamSideName + "→" + deviceSideName:
				if l := lastLoudBefore(rec.loud, e.At); !l.IsZero() {
					if p := firstState(rec.states, prev.At, true); !p.IsZero() {
						c[dir] = append(c[dir], p.Sub(l))
					}
				}
			case deviceSideName + "→" + streamSideName:
				if l := lastState(rec.states, prev.At, true); !l.IsZero() {
					if f := firstLoudAfter(rec.loud, prev.At); !f.IsZero() {
						c[dir] = append(c[dir], f.Sub(l))
					}
				}
			}
		}
	}
	for _, k := range rec.asks {
		if k.What == "pause" {
			continue
		}
		if at, ok := ended[k.Entry]; ok {
			a[k.Side+":"+k.What] = append(a[k.Side+":"+k.What], at.Sub(k.At))
		}
	}
	for _, st := range rec.states {
		if !st.Playing {
			continue
		}
		for _, l := range rec.loud {
			if st.At.After(l.from.Add(40*time.Millisecond)) && st.At.Before(l.to.Add(-40*time.Millisecond)) {
				s.Overlaps++
				break
			}
		}
	}
	for k, v := range a {
		s.A[k] = statsOf(v)
	}
	for k, v := range b {
		s.B[k] = statsOf(v)
	}
	for k, v := range c {
		s.C[k] = statsOf(v)
	}
	return s
}

func lastLoudBefore(ls []audible, t time.Time) time.Time {
	var out time.Time
	for _, l := range ls {
		if l.to.Before(t) {
			out = l.to
		}
	}
	return out
}

func firstLoudAfter(ls []audible, t time.Time) time.Time {
	for _, l := range ls {
		if l.from.After(t) {
			return l.from
		}
	}
	return time.Time{}
}

func firstState(ss []stateSample, after time.Time, playing bool) time.Time {
	for _, s := range ss {
		if s.At.After(after) && s.Playing == playing {
			return s.At
		}
	}
	return time.Time{}
}

func lastState(ss []stateSample, before time.Time, playing bool) time.Time {
	var out time.Time
	for _, s := range ss {
		if s.At.Before(before) && s.Playing == playing {
			out = s.At
		}
	}
	return out
}

func writeSoak(path string, rec *soakRecorder, sum *soakSummary) error {
	f, err := os.Create(path)
	if err != nil {
		return err
	}
	enc := json.NewEncoder(f)
	rec.mu.Lock()
	for _, e := range rec.evs {
		_ = enc.Encode(map[string]any{"event": e})
	}
	for _, a := range rec.asks {
		_ = enc.Encode(map[string]any{"ask": a})
	}
	for _, s := range rec.states {
		_ = enc.Encode(map[string]any{"state": s})
	}
	for _, c := range rec.calls {
		_ = enc.Encode(map[string]any{"call": c})
	}
	for _, l := range rec.loud {
		_ = enc.Encode(map[string]any{"sound": [2]time.Time{l.from, l.to}})
	}
	rec.mu.Unlock()
	_ = enc.Encode(map[string]any{"summary": sum})
	return f.Close()
}

func (s *soakSummary) report(t *testing.T, total time.Duration) {
	t.Helper()
	b, _ := json.MarshalIndent(s, "", "  ")
	t.Logf("summary:\n%s", b)
	minB := max(1, int(30*total/time.Hour))
	for _, dir := range []string{streamSideName + "→" + deviceSideName, deviceSideName + "→" + streamSideName} {
		if s.Boundaries[dir] < minB {
			t.Errorf("%d %s boundaries, want ≥ %d", s.Boundaries[dir], dir, minB)
		}
	}
	if s.Elapsed < total {
		t.Errorf("ran %v, want ≥ %v", s.Elapsed, total)
	}
	if s.Overlaps > 0 {
		t.Errorf("%d Spotify playing samples inside streamed sound", s.Overlaps)
	}
	if s.Stuck > 0 {
		t.Errorf("%d stuck transitions", s.Stuck)
	}
	if len(s.Failed) > 0 || len(s.ErrEnds) > 0 {
		t.Errorf("%d failed starts and %d errored ends", len(s.Failed), len(s.ErrEnds))
	}
	if s.Goroutines[0] >= 0 && s.Goroutines[1] > s.Goroutines[0]+5 {
		t.Errorf("goroutines %d after shutdown, %d after warm-up", s.Goroutines[1], s.Goroutines[0])
	}
	target := func(name string, got durStats, want time.Duration) {
		if got.N > 0 && (got.P95 > want || got.Max > 2*want) {
			t.Logf("TARGET MISSED: %s p95 %v max %v, target p95 ≤ %v, max ≤ %v", name, got.P95, got.Max, want, 2*want)
		}
	}
	target("A device skip → confirmed stop", s.A[deviceSideName+":skip"], 1500*time.Millisecond)
	target("B device → stream", s.B[deviceSideName+"→"+streamSideName], 500*time.Millisecond)
	target("C stream → device", s.C[streamSideName+"→"+deviceSideName], s.Handover+1500*time.Millisecond)
}

func TestAnalyseSoak(t *testing.T) {
	t0 := time.Now()
	at := func(ms int) time.Time { return t0.Add(time.Duration(ms) * time.Millisecond) }
	rec := &soakRecorder{
		sides: map[string]string{"s1": streamSideName, "d1": deviceSideName, "s2": streamSideName},
		evs: []soakEvent{
			{At: at(0), Side: streamSideName, Kind: "started", Entry: "s1"},
			{At: at(1000), Side: streamSideName, Kind: "ended", Entry: "s1"},
			{At: at(2500), Side: deviceSideName, Kind: "started", Entry: "d1"},
			{At: at(5000), Side: deviceSideName, Kind: "ended", Entry: "d1"},
			{At: at(5100), Side: streamSideName, Kind: "started", Entry: "s2"},
		},
		asks: []soakAsk{{At: at(4800), What: "skip", Entry: "d1", Side: deviceSideName}},
		states: []stateSample{
			{At: at(2400), Playing: true}, {At: at(4900), Playing: true}, {At: at(5000), Playing: false},
		},
		loud: []audible{{from: at(0), to: at(1000)}, {from: at(5150), to: at(9000)}},
	}
	s := analyseSoak(rec, time.Second)
	sd, ds := streamSideName+"→"+deviceSideName, deviceSideName+"→"+streamSideName
	if s.Tracks != 3 || s.Boundaries[sd] != 1 || s.Boundaries[ds] != 1 || s.Overlaps != 0 {
		t.Fatalf("summary %+v", s)
	}
	for name, got := range map[string][2]time.Duration{
		"B " + sd:       {s.B[sd].Max, 1500 * time.Millisecond},
		"B " + ds:       {s.B[ds].Max, 100 * time.Millisecond},
		"C " + sd:       {s.C[sd].Max, 1400 * time.Millisecond},
		"C " + ds:       {s.C[ds].Max, 250 * time.Millisecond},
		"A device skip": {s.A[deviceSideName+":skip"].Max, 200 * time.Millisecond},
	} {
		if got[0] != got[1] {
			t.Errorf("%s = %v, want %v", name, got[0], got[1])
		}
	}
	rec.states = append(rec.states, stateSample{At: at(500), Playing: true})
	rec.loud = rec.loud[:2]
	if s := analyseSoak(rec, time.Second); s.Overlaps != 1 {
		t.Fatalf("overlaps %d, want 1", s.Overlaps)
	}
}

func TestSoakPCMEdges(t *testing.T) {
	rec := &soakRecorder{}
	t0 := time.Now()
	at := func(ms int) time.Time { return t0.Add(time.Duration(ms) * time.Millisecond) }
	for _, step := range []struct {
		ms   int
		loud bool
	}{{0, false}, {20, true}, {40, true}, {60, false}, {80, true}, {100, false}, {120, false}, {200, false}, {220, false}} {
		rec.pcm(step.loud, at(step.ms))
	}
	if len(rec.loud) != 1 || !rec.loud[0].from.Equal(at(20)) || !rec.loud[0].to.Equal(at(100)) {
		t.Fatalf("sound %+v", rec.loud)
	}
	if loudBlock(make([]byte, 64)) || !loudBlock([]byte{0, 0, 0x00, 0x10}) {
		t.Fatal("loudBlock")
	}
}
