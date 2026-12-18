package main

import (
	"bytes"
	"cmp"
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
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
	mu            sync.Mutex
	calls         []apiCall
	states        []stateSample
	evs           []soakEvent
	asks          []soakAsk
	loud          []audible
	since         time.Time
	quiet         time.Time
	sides         map[string]string
	durs          map[string]time.Duration
	pauses        [][2]time.Time
	stuck         []time.Time
	playing       string
	streamSamples int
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
			body, rerr := io.ReadAll(res.Body)
			_ = res.Body.Close()
			if rerr != nil {
				call.Err = rerr.Error()
				r.mu.Lock()
				r.calls = append(r.calls, call)
				r.mu.Unlock()
				return nil, rerr
			}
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

// Dips shorter than 100 ms count as sound.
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

// Requested Spotify tracks are never autoplay filler, so draws follow a schedule.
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
		if rng.IntN(10) != 0 {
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

type soakRecovery struct {
	RoomID int64            `json:"room_id"`
	Slug   string           `json:"slug"`
	Saved  []db.RoomSpotify `json:"saved"`
}

func recoverSoak(st *store.Store, path string) error {
	b, err := os.ReadFile(path)
	if errors.Is(err, fs.ErrNotExist) {
		return nil
	}
	if err != nil {
		return err
	}
	var r soakRecovery
	if err := json.Unmarshal(b, &r); err != nil {
		return err
	}
	if err := restoreSoak(st, r); err != nil {
		return err
	}
	return os.Remove(path)
}

func restoreSoak(st *store.Store, r soakRecovery) error {
	ctx := context.Background()
	if _, err := st.DB.ExecContext(ctx, `DELETE FROM play_events WHERE room_id = (SELECT id FROM rooms WHERE id = ? AND slug = ?)`,
		r.RoomID, r.Slug); err != nil {
		return err
	}
	if _, err := st.DB.ExecContext(ctx, `DELETE FROM rooms WHERE id = ? AND slug = ?`, r.RoomID, r.Slug); err != nil {
		return err
	}
	for _, rs := range r.Saved {
		if err := st.UpsertRoomSpotify(ctx, db.UpsertRoomSpotifyParams(rs)); err != nil {
			return err
		}
	}
	return nil
}

// An interrupted run leaves its recovery file behind; the next run restores from it first.
func claimSoakRoom(ctx context.Context, st *store.Store, recovery string) (soakRecovery, error) {
	if err := recoverSoak(st, recovery); err != nil {
		return soakRecovery{}, fmt.Errorf("undo an interrupted soak from %s: %w", recovery, err)
	}
	saved, err := st.ListRoomSpotify(ctx)
	if err != nil {
		return soakRecovery{}, err
	}
	device, name := os.Getenv("KOOKBOX_SPOTIFY_SOAK_DEVICE"), ""
	for _, rs := range saved {
		if rs.Enabled != 0 && device == "" {
			device, name = rs.DeviceID, rs.DeviceName
		}
	}
	if device == "" {
		return soakRecovery{}, errors.New("no room has a Spotify device; choose one in a room's Spotify settings or set KOOKBOX_SPOTIFY_SOAK_DEVICE")
	}
	slug := fmt.Sprintf("spotify-soak-%d", time.Now().UnixNano())
	rm, err := st.CreateRoom(ctx, db.CreateRoomParams{Slug: slug, Name: "Spotify soak", CreatedAt: time.Now().UnixMilli()})
	if err != nil {
		return soakRecovery{}, err
	}
	rcv := soakRecovery{RoomID: rm.ID, Slug: slug, Saved: saved}
	b, _ := json.Marshal(rcv)
	if err := os.WriteFile(recovery, b, 0o600); err != nil {
		return soakRecovery{}, errors.Join(err, restoreSoak(st, rcv))
	}
	if err := st.DisableOtherRoomSpotify(ctx, rm.ID); err != nil {
		return rcv, err
	}
	return rcv, st.UpsertRoomSpotify(ctx, db.UpsertRoomSpotifyParams{RoomID: rm.ID, DeviceID: device, DeviceName: name, Enabled: 1})
}

func soakRoom(t *testing.T, st *store.Store, recovery string) (int64, string) {
	t.Helper()
	rcv, err := claimSoakRoom(t.Context(), st, recovery)
	if rcv.RoomID != 0 {
		t.Cleanup(func() {
			if err := restoreSoak(st, rcv); err != nil {
				t.Errorf("restore Spotify settings (recovery kept at %s): %v", recovery, err)
				return
			}
			_ = os.Remove(recovery)
		})
	}
	if err != nil {
		t.Fatal(err)
	}
	return rcv.RoomID, rcv.Slug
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
	dataDir := cmp.Or(os.Getenv("KOOKBOX_DATA"), "data")
	st, err := store.Open(t.Context(), filepath.Join(dataDir, "kookbox.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	roomID, slug := soakRoom(t, st, filepath.Join(dataDir, "spotify-soak-recovery.json"))
	svc, err := newSpotifyService(t.Context(), cfg, st, headerAuth{rooms: map[string]int64{slug: roomID}}, nil, discard(), nil)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := svc.Device(t.Context(), slug); err != nil {
		t.Fatalf("the Spotify device isn't usable: %v", err)
	}
	localIDs, spotIDs := trackIDs(t, st, "local", 200), trackIDs(t, st, spotify.ID, 200)
	if len(localIDs) < 4 || len(spotIDs) < 4 {
		t.Fatalf("need at least 4 local and 4 admitted Spotify tracks between 30 s and 10 min, have %d and %d", len(localIDs), len(spotIDs))
	}
	seed := uint64(time.Now().UnixNano())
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
	sched := &soakStore{SQLStore: room.NewSQLStore(st), next: soakSchedule(rand.New(rand.NewPCG(seed, 1)), localIDs, spotIDs)}
	rm := room.New(room.Config{ID: roomID, Slug: slug, Store: sched, Players: players, Permissions: simRouterPerms{},
		Logger: discard(), Upcoming: 2, PollDuration: 5 * time.Second, CueGrace: cfg.handover + spotify.DefaultStartTimeout})
	go func() { _ = rm.Run(ctx) }()
	go sampleDuringStream(ctx, svc.acct, rec)

	d := &soakDriver{t: t, rm: rm, rec: rec, rng: rand.New(rand.NewPCG(seed, 2)), total: total, start: time.Now()}
	d.nextPause = d.start.Add(15 * time.Minute)
	d.run(ctx)
	elapsed := time.Since(d.start)
	cancel()
	<-rm.Done()
	time.Sleep(time.Second)
	endG, endHeap := goroutinesAndHeap()
	sum := analyseSoak(rec, cfg.handover)
	sum.Elapsed, sum.Seed = elapsed, seed
	sum.Goroutines, sum.HeapMiB = [2]int{d.baseG, endG}, [2]float64{mib(d.baseHeap), mib(endHeap)}
	out := cmp.Or(os.Getenv("KOOKBOX_SPOTIFY_SOAK_OUT"), filepath.Join(os.TempDir(), "kookbox-spotify-soak-"+d.start.Format("20060102-150405")+".jsonl"))
	if err := writeSoak(out, rec, sum); err != nil {
		t.Error(err)
	}
	t.Logf("results: %s", out)
	sum.report(t, total)
}

// The Connect player is idle while streamed audio plays, so nothing else would notice Spotify playing then.
func sampleDuringStream(ctx context.Context, acct spotify.Remote, rec *soakRecorder) {
	tick := time.NewTicker(3 * time.Second)
	defer tick.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-tick.C:
		}
		rec.mu.Lock()
		streaming := !rec.since.IsZero() && rec.playing != "" && rec.sides[rec.playing] == streamSideName
		rec.mu.Unlock()
		if !streaming {
			continue
		}
		if _, err := acct.State(ctx); err == nil {
			rec.mu.Lock()
			rec.streamSamples++
			rec.mu.Unlock()
		}
	}
}

type soakDriver struct {
	t         *testing.T
	rm        *room.Room
	rec       *soakRecorder
	rng       *rand.Rand
	total     time.Duration
	start     time.Time
	nextPause time.Time
	skips     int
	baseG     int
	baseHeap  uint64
}

func (d *soakDriver) over() bool { return time.Since(d.start) >= d.total }

func (d *soakDriver) run(ctx context.Context) {
	d.baseG = -1
	for !d.over() {
		if d.baseG < 0 && time.Since(d.start) > min(2*time.Minute, d.total/4) {
			d.baseG, d.baseHeap = goroutinesAndHeap()
		}
		cur, side, began := d.rec.current()
		if cur == "" {
			d.watchStuck()
			time.Sleep(200 * time.Millisecond)
			continue
		}
		d.track(ctx, cur, side, began)
	}
}

func (d *soakDriver) watchStuck() {
	last := d.rec.lastTerminal()
	if last.IsZero() || time.Since(last) <= 15*time.Second {
		return
	}
	d.rec.mu.Lock()
	defer d.rec.mu.Unlock()
	if len(d.rec.stuck) == 0 || d.rec.stuck[len(d.rec.stuck)-1].Before(last) {
		d.rec.stuck = append(d.rec.stuck, time.Now())
		d.t.Errorf("nothing started within 15 s of %v", last.Format(time.TimeOnly))
	}
}

func (d *soakDriver) track(ctx context.Context, cur, side string, began time.Time) {
	d.rec.mu.Lock()
	dur := d.rec.durs[cur]
	d.rec.mu.Unlock()
	natural := dur <= min(4*time.Minute, d.total/10) && d.rng.IntN(8) == 0
	at := began.Add(10*time.Second + time.Duration(d.rng.Int64N(int64(20*time.Second))))
	if natural {
		at = began.Add(dur + 30*time.Second)
	}
	for !d.rec.ended(cur) && time.Now().Before(at) && !d.over() {
		time.Sleep(100 * time.Millisecond)
	}
	if d.rec.ended(cur) || d.over() {
		return
	}
	if natural {
		d.t.Errorf("%s %s (%v) did not end on its own", side, cur, dur)
	}
	if time.Now().After(d.nextPause) {
		d.pause(ctx, cur, side)
	}
	d.skip(ctx, cur, side)
}

func (d *soakDriver) pause(ctx context.Context, cur, side string) {
	who := auth.Principal{UserID: "soak"}
	d.rec.ask("pause", cur, side)
	from := time.Now()
	if _, e := d.rm.SetTransport(ctx, who, &kookboxv1.SetTransport{Paused: true}); e != nil {
		d.t.Errorf("pause: %v", e)
	}
	time.Sleep(5 * time.Second)
	if _, e := d.rm.SetTransport(ctx, who, &kookboxv1.SetTransport{Paused: false}); e != nil {
		d.t.Errorf("resume: %v", e)
	}
	d.rec.mu.Lock()
	d.rec.pauses = append(d.rec.pauses, [2]time.Time{from, time.Now().Add(3 * time.Second)})
	d.rec.mu.Unlock()
	d.nextPause = time.Now().Add(15 * time.Minute)
	time.Sleep(3 * time.Second)
}

func (d *soakDriver) skip(ctx context.Context, cur, side string) {
	d.skips++
	if d.skips%5 == 0 {
		d.rec.ask("vote", cur, side)
		if _, e := d.rm.Vote(ctx, auth.Principal{UserID: "soak"}, &kookboxv1.Vote{EntryId: cur, Choice: kookboxv1.VoteChoice_VOTE_CHOICE_SKIP}); e != nil {
			d.t.Errorf("vote: %v", e)
		}
	} else {
		d.rec.ask("skip", cur, side)
		if err := d.rm.Next(ctx, "soak"); err != nil {
			d.t.Errorf("skip: %v", err)
		}
	}
	deadline := time.Now().Add(15 * time.Second)
	for !d.rec.ended(cur) && time.Now().Before(deadline) {
		time.Sleep(50 * time.Millisecond)
	}
	if !d.rec.ended(cur) {
		d.t.Errorf("%s %s did not end within 15 s of being skipped", side, cur)
	}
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
	Elapsed       time.Duration       `json:"elapsed"`
	Seed          uint64              `json:"seed"`
	Handover      time.Duration       `json:"handover"`
	Tracks        int                 `json:"tracks"`
	Boundaries    map[string]int      `json:"boundaries"`
	A             map[string]durStats `json:"a_skip_to_stop"`
	B             map[string]durStats `json:"b_end_to_start"`
	C             map[string]durStats `json:"c_sound_to_sound"`
	Overlaps      int                 `json:"overlaps"`
	StreamSamples int                 `json:"stream_samples"`
	Stuck         int                 `json:"stuck"`
	Failed        []soakEvent         `json:"failed,omitempty"`
	ErrEnds       []soakEvent         `json:"errored_ends,omitempty"`
	Status        map[int]int         `json:"api_status"`
	Goroutines    [2]int              `json:"goroutines"`
	HeapMiB       [2]float64          `json:"heap_mib"`
}

func analyseSoak(rec *soakRecorder, handover time.Duration) *soakSummary {
	rec.mu.Lock()
	defer rec.mu.Unlock()
	if !rec.since.IsZero() {
		rec.loud = append(rec.loud, audible{side: streamSideName, from: rec.since, to: time.Now()})
	}
	s := &soakSummary{Handover: handover, Boundaries: map[string]int{}, A: map[string]durStats{}, B: map[string]durStats{},
		C: map[string]durStats{}, Status: map[int]int{}, Stuck: len(rec.stuck), StreamSamples: rec.streamSamples,
		Overlaps: countOverlaps(rec.states, rec.loud)}
	for _, c := range rec.calls {
		s.Status[c.Status]++
	}
	b, c, ended := walkBoundaries(rec, s)
	a := map[string][]time.Duration{}
	for _, k := range rec.asks {
		if at, ok := ended[k.Entry]; ok && k.What != "pause" {
			a[k.Side+":"+k.What] = append(a[k.Side+":"+k.What], at.Sub(k.At))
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

func (r *soakRecorder) inPause(t time.Time) bool {
	for _, p := range r.pauses {
		if !t.Before(p[0]) && !t.After(p[1]) {
			return true
		}
	}
	return false
}

// walkBoundaries returns end→start (b) and sound→sound (c) gaps by direction, and when each entry finished.
func walkBoundaries(rec *soakRecorder, s *soakSummary) (b, c map[string][]time.Duration, ended map[string]time.Time) {
	b, c, ended = map[string][]time.Duration{}, map[string][]time.Duration{}, map[string]time.Time{}
	evs := slices.DeleteFunc(slices.Clone(rec.evs), func(e soakEvent) bool {
		return e.Side != streamSideName && e.Side != deviceSideName
	})
	var prev *soakEvent
	seen := map[string]bool{}
	for i := range evs {
		e := evs[i]
		if seen[e.Entry+e.Kind] {
			continue
		}
		seen[e.Entry+e.Kind] = true
		switch e.Kind {
		case "failed", "ended":
			if e.Kind == "failed" {
				s.Failed = append(s.Failed, e)
			} else if e.Err != "" {
				s.ErrEnds = append(s.ErrEnds, e)
			}
			ended[e.Entry], prev = e.At, &evs[i]
		case "started":
			s.Tracks++
			if prev == nil || rec.inPause(prev.At) {
				continue
			}
			dir := prev.Side + "→" + e.Side
			if prev.Side == e.Side {
				dir = "same:" + e.Side
			}
			s.Boundaries[dir]++
			b[dir] = append(b[dir], e.At.Sub(prev.At))
			if gap, ok := soundGap(rec, dir, prev.At, e.At); ok {
				c[dir] = append(c[dir], gap)
			}
		}
	}
	return b, c, ended
}

func soundGap(rec *soakRecorder, dir string, ended, started time.Time) (time.Duration, bool) {
	var from, to time.Time
	switch dir {
	case streamSideName + "→" + deviceSideName:
		from, to = lastLoudBefore(rec.loud, started), firstState(rec.states, ended, true)
	case deviceSideName + "→" + streamSideName:
		from, to = lastState(rec.states, ended, true), firstLoudAfter(rec.loud, ended)
	}
	if from.IsZero() || to.IsZero() {
		return 0, false
	}
	return to.Sub(from), true
}

func countOverlaps(states []stateSample, loud []audible) int {
	n := 0
	for _, st := range states {
		if !st.Playing {
			continue
		}
		for _, l := range loud {
			if st.At.After(l.from.Add(40*time.Millisecond)) && st.At.Before(l.to.Add(-40*time.Millisecond)) {
				n++
				break
			}
		}
	}
	return n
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
	if s.StreamSamples == 0 && s.Boundaries[deviceSideName+"→"+streamSideName] > 0 {
		t.Error("Spotify was never sampled while streamed audio played, so overlap went unobserved")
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

func TestSoakRoomRestoresSpotifySettings(t *testing.T) {
	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	mainRoom, err := st.EnsureRoom(t.Context(), "main", "Main")
	if err != nil {
		t.Fatal(err)
	}
	clash, err := st.CreateRoom(t.Context(), db.CreateRoomParams{Slug: "spotify-soak", Name: "Someone's room", CreatedAt: 1})
	if err != nil {
		t.Fatal(err)
	}
	want := db.UpsertRoomSpotifyParams{RoomID: mainRoom.ID, DeviceID: "dev-1", DeviceName: "Speaker", Enabled: 1}
	if err := st.UpsertRoomSpotify(t.Context(), want); err != nil {
		t.Fatal(err)
	}
	recovery := filepath.Join(t.TempDir(), "recovery.json")
	check := func() {
		t.Helper()
		got, err := st.ListRoomSpotify(t.Context())
		if err != nil || len(got) != 1 || db.UpsertRoomSpotifyParams(got[0]) != want {
			t.Fatalf("room Spotify %+v, %v", got, err)
		}
		var rooms int
		_ = st.DB.QueryRow(`SELECT count(*) FROM rooms`).Scan(&rooms)
		if rooms != 2 {
			t.Fatalf("%d rooms, want main and the existing %s", rooms, clash.Slug)
		}
		if _, err := os.Stat(recovery); !errors.Is(err, fs.ErrNotExist) {
			t.Fatalf("recovery file left behind: %v", err)
		}
	}

	t.Run("cleanup", func(t *testing.T) {
		id, _ := soakRoom(t, st, recovery)
		if dev, _ := st.GetRoomSpotify(t.Context(), id); dev.Enabled != 1 || dev.DeviceID != "dev-1" {
			t.Fatalf("soak room Spotify %+v", dev)
		}
	})
	check()

	if _, err := claimSoakRoom(t.Context(), st, recovery); err != nil {
		t.Fatal(err)
	}
	if err := recoverSoak(st, recovery); err != nil {
		t.Fatal(err)
	}
	check()
}
