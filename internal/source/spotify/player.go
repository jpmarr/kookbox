package spotify

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/room"
)

// Errors reported with player events.
var (
	ErrStartTimeout = errors.New("spotify: the device did not start the track")
	ErrInterrupted  = fmt.Errorf("spotify: %w", room.ErrTakenOver)
	ErrLost         = errors.New("spotify: lost contact with the player")
	ErrStopped      = errors.New("spotify: nothing is playing on the account")
	errSkipped      = errors.New("spotify: skipped before it started")
)

// Remote is the part of the Web API the player drives.
type Remote interface {
	State(ctx context.Context) (*PlayerState, error)
	Play(ctx context.Context, deviceID, uri string, from time.Duration) error
	Resume(ctx context.Context, deviceID string) error
	Pause(ctx context.Context, deviceID string) error
	RepeatOff(ctx context.Context, deviceID string) error
	SetVolume(ctx context.Context, deviceID string, volume int) error
}

// DefaultStartTimeout is how long a device gets to start a track.
const DefaultStartTimeout = 10 * time.Second

// Timings controls polling. The zero value uses the spike's figures.
type Timings struct {
	StartPoll    time.Duration
	StartTimeout time.Duration
	MidPoll      time.Duration
	NearPoll     time.Duration
	NearWindow   time.Duration
	FinalPoll    time.Duration
	FinalWindow  time.Duration
	CallTimeout  time.Duration
	PausedPoll   time.Duration
	// PausedSlowPoll replaces PausedPoll once a pause has lasted PausedBackoffAfter.
	PausedSlowPoll     time.Duration
	PausedBackoffAfter time.Duration
	// SeekTolerance is how far the device's progress may drift from the room's before it counts as a seek.
	SeekTolerance time.Duration
	// StopSettle is how long after Play a stopped device still counts as possibly about to start.
	StopSettle  time.Duration
	MaxFailures int
}

func (t Timings) withDefaults() Timings {
	def := func(d *time.Duration, v time.Duration) {
		if *d <= 0 {
			*d = v
		}
	}
	def(&t.StartPoll, 150*time.Millisecond)
	def(&t.StartTimeout, DefaultStartTimeout)
	def(&t.MidPoll, 3*time.Second)
	def(&t.NearPoll, 2*time.Second)
	def(&t.NearWindow, 20*time.Second)
	def(&t.FinalPoll, 500*time.Millisecond)
	def(&t.FinalWindow, 5*time.Second)
	def(&t.CallTimeout, 10*time.Second)
	def(&t.StopSettle, 2*time.Second)
	def(&t.PausedPoll, 3*time.Second)
	def(&t.PausedSlowPoll, 15*time.Second)
	def(&t.PausedBackoffAfter, 10*time.Minute)
	def(&t.SeekTolerance, 2*time.Second)
	if t.MaxFailures <= 0 {
		t.MaxFailures = 5
	}
	return t
}

// PlayerConfig configures a Connect player for one room.
type PlayerConfig struct {
	Remote   Remote
	DeviceID string
	// TrackID maps a library track to its Spotify track id.
	TrackID func(ctx context.Context, t room.Track) (string, error)
	// Allowed, if set, says whether the room may still use the device. It is checked before every start and
	// resume, and by Recheck.
	Allowed func(ctx context.Context) error
	Emit    func(room.PlayerEvent)
	Logger  *slog.Logger
	Timings Timings
}

type phase int

const (
	idle phase = iota
	starting
	playing
	// stopping waits for Spotify to confirm the device has stopped before the pending event is reported.
	stopping
)

// ConnectPlayer plays room items on a Spotify Connect device. Every Web API call runs on its own goroutine,
// so the room actor never waits on Spotify.
type ConnectPlayer struct {
	cfg PlayerConfig
	t   Timings
	log *slog.Logger

	mu     sync.Mutex
	cmds   []func()
	wake   chan struct{}
	cancel context.CancelFunc
	done   chan struct{}

	cue       *room.Item
	cur       *room.Item
	ph        phase
	uri       string
	paused    bool
	volume    int
	stalled   bool
	deadline  time.Time
	before    *PlayerState
	duration  time.Duration
	progress  time.Duration
	frozen    int
	failures  int
	endAt     time.Time
	resumeBy  time.Time
	pauseSure bool
	// mutePaused marks a pause standing in for a mute the device refused.
	mutePaused bool
	baseline   bool
	kickedAt   time.Time
	pend       *room.PlayerEvent
	stopTries  int
	waiters    []func()
	late       *abandonedStart
	abandoned  bool
	pausedAt   time.Time
	// anchor, anchorAt and anchorRunning model the progress the room is showing.
	anchor        time.Duration
	anchorAt      time.Time
	anchorRunning bool
	volumeSetAt   time.Time
	observed      *int
	quietUntil    time.Time
}

// abandonedStart is a start we gave up on. Spotify may still act on its Play, possibly with a relinked URI.
type abandonedStart struct {
	uri, before string
	dur         time.Duration
	kicked      time.Time
	until       time.Time
}

func (a *abandonedStart) matches(st *PlayerState, device string) bool {
	if st == nil || !st.IsPlaying || st.Item == nil || st.Device.ID != device {
		return false
	}
	if st.Item.URI == a.uri {
		return true
	}
	d := time.Duration(st.Item.DurationMS)*time.Millisecond - a.dur
	return st.Item.URI != a.before && a.dur > 0 && d.Abs() <= 2*time.Second &&
		time.Duration(st.ProgressMS)*time.Millisecond <= time.Since(a.kicked)
}

var _ room.Player = (*ConnectPlayer)(nil)

// NewConnectPlayer starts the player's worker. Stop releases it.
func NewConnectPlayer(cfg PlayerConfig) *ConnectPlayer {
	log := cfg.Logger
	if log == nil {
		log = slog.New(slog.DiscardHandler)
	}
	ctx, cancel := context.WithCancel(context.Background())
	p := &ConnectPlayer{cfg: cfg, t: cfg.Timings.withDefaults(), log: log, wake: make(chan struct{}, 1),
		cancel: cancel, done: make(chan struct{}), volume: -1}
	go p.run(ctx)
	return p
}

// Cue implements room.Player. Cueing anything other than an item still starting abandons that start silently.
func (p *ConnectPlayer) Cue(it *room.Item) {
	p.post(func() {
		if p.cur != nil && it != nil && it.EntryID == p.cur.EntryID {
			p.cue = nil
			return
		}
		p.cue = it
		if p.ph == starting {
			p.halt(nil)
		}
	})
}

// Withdraw drops the cue and abandons a start still in flight. done runs once nothing is starting.
func (p *ConnectPlayer) Withdraw(done func()) {
	p.post(func() {
		p.cue = nil
		if p.ph == starting {
			p.halt(nil)
		}
		p.whenSettled(done)
	})
}

// Recheck stops anything the room may no longer play. The channel closes once nothing disallowed is starting or
// playing.
func (p *ConnectPlayer) Recheck() <-chan struct{} {
	done := make(chan struct{})
	p.post(func() {
		err := p.allowed()
		if err == nil || p.paused && deviceAway(err) {
			close(done)
			return
		}
		p.late = nil
		if p.cue != nil {
			p.cfg.Emit(room.PlayerEvent{Kind: room.Failed, EntryID: p.cue.EntryID, Err: err})
			p.cue = nil
		}
		p.halt(p.event(err))
		p.whenSettled(func() { close(done) })
	})
	return done
}

// Skip implements room.Player.
func (p *ConnectPlayer) Skip(entryID string) {
	p.post(func() {
		if p.cur == nil || p.cur.EntryID != entryID || p.ph == stopping {
			return
		}
		if p.ph == starting {
			p.halt(&room.PlayerEvent{Kind: room.Failed, EntryID: entryID, Err: errSkipped})
			return
		}
		p.halt(&room.PlayerEvent{Kind: room.Ended, EntryID: entryID})
	})
}

// Pause implements room.Player.
func (p *ConnectPlayer) Pause() {
	p.post(func() {
		if p.paused {
			return
		}
		p.paused, p.pauseSure, p.pausedAt = true, false, time.Now()
		if p.ph == playing {
			p.believe(p.believed(), false)
			p.resumeBy = time.Time{}
			p.pause(context.Background())
		}
	})
}

// Resume implements room.Player.
func (p *ConnectPlayer) Resume() {
	p.post(func() {
		if !p.paused {
			return
		}
		p.paused = false
		if p.ph != playing {
			return
		}
		p.believe(p.believed(), true)
		if !p.mutePaused {
			p.resume(true)
		}
	})
}

// resume restarts our paused track. If the host has put something else on the device meanwhile, a play pressed in
// kookbox moves on to the cue; otherwise the host keeps the device. Spotify unloads a track left paused for long, so
// it is played again from where it was.
func (p *ConnectPlayer) resume(pressed bool) {
	if err := p.allowed(); err != nil {
		if deviceAway(err) {
			p.hold(err)
		} else {
			p.halt(p.event(err))
		}
		return
	}
	var st *PlayerState
	err := p.callErr(func(ctx context.Context) (err error) {
		st, err = p.cfg.Remote.State(ctx)
		return err
	})
	replay := err == nil && (st == nil || st.Item == nil && !st.IsPlaying)
	if err == nil && !replay && !p.ours(st) {
		if pressed {
			p.finish(p.event(nil))
		} else {
			p.interrupted()
		}
		return
	}
	p.frozen = 0
	p.endAt = time.Now().Add(p.duration - p.progress)
	p.resumeBy = time.Now().Add(p.t.StartTimeout)
	err = p.callErr(func(ctx context.Context) error {
		if replay {
			p.log.Info("spotify unloaded the paused track; playing it again", "uri", p.uri, "from", p.progress)
			return p.cfg.Remote.Play(ctx, p.cfg.DeviceID, p.uri, p.progress)
		}
		return p.cfg.Remote.Resume(ctx, p.cfg.DeviceID)
	})
	p.kickedAt = time.Now()
	switch {
	case deviceAway(err):
		p.hold(err)
	case err != nil && !isTransient(err):
		p.halt(p.event(err))
	case err != nil:
		p.log.Warn("spotify resume failed", "err", err)
	case replay && p.volume >= 0:
		_ = p.applyVolume()
	}
}

func (p *ConnectPlayer) hold(err error) {
	p.paused, p.pauseSure, p.pausedAt, p.resumeBy = true, true, time.Now(), time.Time{}
	p.believe(p.progress, false)
	p.cfg.Emit(room.PlayerEvent{Kind: room.HeldExternally, EntryID: p.cur.EntryID, Elapsed: p.progress, Err: err})
}

// SetVolume implements room.Player.
func (p *ConnectPlayer) SetVolume(v int) {
	p.post(func() {
		p.volume = v
		if p.ph != starting && p.ph != playing {
			return
		}
		err := p.applyVolume()
		switch {
		case err != nil && v == 0 && !p.mutePaused && p.ph == playing:
			p.mutePaused, p.pauseSure, p.pausedAt = true, false, time.Now()
			p.pause(context.Background())
		case v > 0 && p.mutePaused:
			p.mutePaused = false
			if p.ph == playing && !p.paused {
				p.resume(false)
			}
		}
	})
}

// Stop pauses the device if it is playing our track and stops the worker. No events follow.
func (p *ConnectPlayer) Stop() {
	p.post(func() {
		if p.ph != idle {
			p.pause(context.Background())
		}
		p.ph, p.cur = idle, nil
		p.cancel()
	})
	<-p.done
}

func (p *ConnectPlayer) post(cmd func()) {
	p.mu.Lock()
	p.cmds = append(p.cmds, cmd)
	p.mu.Unlock()
	select {
	case p.wake <- struct{}{}:
	default:
	}
}

func (p *ConnectPlayer) take() []func() {
	p.mu.Lock()
	defer p.mu.Unlock()
	cmds := p.cmds
	p.cmds = nil
	return cmds
}

func (p *ConnectPlayer) run(ctx context.Context) {
	defer close(p.done)
	timer := time.NewTimer(time.Hour)
	defer timer.Stop()
	for {
		for _, cmd := range p.take() {
			cmd()
			if ctx.Err() != nil {
				return
			}
		}
		if p.ph == idle && p.cue != nil && !p.paused {
			p.start(ctx)
		}
		wait, polling := p.nextPoll()
		if polling {
			timer.Reset(wait)
		}
		select {
		case <-ctx.Done():
			return
		case <-p.wake:
			if polling && !timer.Stop() {
				select {
				case <-timer.C:
				default:
				}
			}
		case <-timer.C:
			if polling {
				p.poll(ctx)
			}
		}
	}
}

func (p *ConnectPlayer) nextPoll() (time.Duration, bool) {
	wait, polling := p.cadence()
	return max(wait, time.Until(p.quietUntil)), polling
}

func (p *ConnectPlayer) cadence() (time.Duration, bool) {
	switch {
	case p.ph == starting:
		return p.t.StartPoll, true
	case p.ph == idle && p.late != nil:
		return p.t.StartPoll, true
	case p.ph == stopping:
		return min(p.t.NearPoll, p.t.StartPoll<<min(p.stopTries, 8)), true
	case p.ph == playing && (p.paused || p.mutePaused) && !p.pauseSure:
		return p.t.NearPoll, true
	case p.ph == playing && (p.paused || p.mutePaused) && time.Since(p.pausedAt) >= p.t.PausedBackoffAfter:
		return p.t.PausedSlowPoll, true
	case p.ph == playing && (p.paused || p.mutePaused):
		return p.t.PausedPoll, true
	case p.ph != playing:
		return 0, false
	case !p.resumeBy.IsZero():
		return p.t.FinalPoll, true
	}
	left := time.Until(p.endAt)
	switch {
	case left > p.t.NearWindow:
		return max(p.t.FinalPoll, min(p.t.MidPoll, left-p.t.NearWindow)), true
	case left > p.t.FinalWindow:
		return min(p.t.NearPoll, max(p.t.FinalPoll, left-p.t.FinalWindow)), true
	}
	return p.t.FinalPoll, true
}

func (p *ConnectPlayer) start(ctx context.Context) {
	it := p.cue
	p.cue = nil
	p.cur, p.stalled, p.frozen, p.failures, p.resumeBy, p.observed = it, false, 0, 0, time.Time{}, nil
	p.ph, p.endAt, p.kickedAt, p.mutePaused, p.pauseSure = starting, time.Time{}, time.Time{}, false, false
	id, err := p.cfg.TrackID(ctx, it.Track)
	if err == nil && !ValidTrackID(id) {
		err = errors.New("spotify: library row has no Spotify track id")
	}
	if err != nil {
		p.finish(p.event(err))
		return
	}
	p.before = nil
	err = p.callErr(func(ctx context.Context) (err error) {
		p.before, err = p.cfg.Remote.State(ctx)
		return err
	})
	if err != nil && !isTransient(err) {
		p.finish(p.event(err))
		return
	}
	p.baseline = err == nil
	if err := p.callErr(func(ctx context.Context) error { return p.cfg.Remote.RepeatOff(ctx, p.cfg.DeviceID) }); err != nil {
		p.log.Debug("spotify repeat off failed", "err", err)
	}
	if p.volume >= 0 {
		_ = p.applyVolume()
	}
	if err := p.allowed(); err != nil {
		p.finish(p.event(err))
		return
	}
	p.uri = URI(id)
	p.deadline = time.Now().Add(p.t.StartTimeout)
	// Until Spotify reports otherwise, assume the track may play out in full.
	p.endAt = time.Now().Add(it.Track.Duration)
	err = p.callErr(func(ctx context.Context) error { return p.cfg.Remote.Play(ctx, p.cfg.DeviceID, p.uri, 0) })
	p.kickedAt = time.Now()
	if err != nil {
		if isTransient(err) {
			p.halt(p.event(err))
			return
		}
		p.finish(p.event(err))
	}
}

func (p *ConnectPlayer) poll(ctx context.Context) {
	var st *PlayerState
	err := p.callErr(func(ctx context.Context) (err error) {
		st, err = p.cfg.Remote.State(ctx)
		return err
	})
	switch p.ph {
	case idle:
		p.guardLate(st, err)
		return
	case starting:
		p.pollStart(ctx, st, err)
		return
	case stopping:
		p.pollStop(ctx, st, err)
		return
	}
	if p.paused || p.mutePaused {
		p.pollHeld(ctx, st, err)
		return
	}
	if p.failed(err) {
		return
	}
	ours := p.ours(st)
	progress, known := time.Duration(0), st != nil
	if st != nil {
		progress, known = st.Progress()
	}
	near := p.duration-p.progress <= p.t.FinalWindow || time.Until(p.endAt) <= p.t.FinalWindow
	switch {
	case (st == nil || st.Item == nil) && time.Now().Before(p.resumeBy):
		return
	case !ours && near:
		p.halt(p.event(nil))
		return
	case st == nil || st.Item == nil:
		p.finish(p.event(ErrStopped))
		return
	case !ours:
		p.interrupted()
		return
	case !known && !st.IsPlaying && near:
		p.halt(p.event(nil))
		return
	case !known:
		return
	case !st.IsPlaying && time.Now().Before(p.resumeBy):
		return
	case !st.IsPlaying && (progress == 0 || p.duration-progress <= p.t.FinalWindow):
		p.halt(p.event(nil))
		return
	case !st.IsPlaying:
		p.resumeBy = time.Time{}
		p.paused, p.pauseSure, p.pausedAt = true, true, time.Now()
		p.rebase(progress)
		p.report(room.HeldExternally, progress, false)
		return
	}
	p.resumeBy = time.Time{}
	switch {
	case progress < p.progress && p.duration-p.progress <= p.t.NearWindow && p.wrapped(progress):
		// Repeat is still on: the track wrapped around.
		p.halt(p.event(nil))
		return
	case progress == p.progress && near:
		p.frozen++
		if p.frozen >= 2 {
			p.halt(p.event(nil))
			return
		}
	default:
		p.frozen = 0
	}
	p.checkSeek(progress)
	p.rebase(progress)
	p.noteVolume(st)
}

// pollHeld watches a paused device: before the pause is confirmed it keeps pausing; after, a play of our track
// was made in Spotify.
func (p *ConnectPlayer) pollHeld(ctx context.Context, st *PlayerState, err error) {
	if p.failed(err) {
		return
	}
	ours := p.ours(st)
	progress, known := time.Duration(0), false
	if ours {
		progress, known = st.Progress()
	}
	switch {
	case ours && st.IsPlaying && !p.pauseSure:
		p.pause(ctx)
	case ours && st.IsPlaying && known:
		p.release(ctx, st, progress)
	case ours && st.IsPlaying:
	case p.pauseSure && st != nil && st.IsPlaying:
		p.interrupted()
	default:
		if !p.pauseSure {
			p.pauseSure, p.pausedAt = true, time.Now()
		}
		if ours && p.paused {
			if known {
				p.checkSeek(progress)
				p.rebase(progress)
			}
			p.noteVolume(st)
		}
	}
}

// failed counts a failed state check, stopping once the device is lost.
func (p *ConnectPlayer) failed(err error) bool {
	if err == nil {
		p.failures = 0
		return false
	}
	p.failures++
	if !isTransient(err) || p.failures >= p.t.MaxFailures {
		p.halt(p.event(errors.Join(ErrLost, err)))
	}
	return true
}

func (p *ConnectPlayer) release(ctx context.Context, st *PlayerState, progress time.Duration) {
	if p.mutePaused && st.Device.Volume == nil {
		// Pausing is the only mute this device has.
		p.pause(ctx)
		return
	}
	if err := p.allowed(); err != nil && !deviceAway(err) {
		p.halt(p.event(err))
		return
	}
	wasPaused, wasMuted := p.paused, p.mutePaused
	p.paused, p.mutePaused, p.pauseSure, p.frozen, p.resumeBy = false, false, false, 0, time.Time{}
	p.rebase(progress)
	if wasPaused {
		p.report(room.ReleasedExternally, progress, true)
	}
	if wasMuted {
		p.reportVolume(*st.Device.Volume)
		return
	}
	p.noteVolume(st)
}

// wrapped reports whether progress is where a repeat would have restarted the track, rather than a seek back.
func (p *ConnectPlayer) wrapped(progress time.Duration) bool {
	over := p.believed() - p.duration
	return over >= -p.t.SeekTolerance && progress <= max(0, over)+p.t.SeekTolerance
}

func (p *ConnectPlayer) ours(st *PlayerState) bool {
	return st != nil && st.Device.ID == p.cfg.DeviceID && st.Item != nil && st.Item.URI == p.uri
}

func deviceAway(err error) bool {
	var ue *room.UnavailableError
	return errors.Is(err, ErrNoActiveDevice) || errors.As(err, &ue) && ue.Offline
}

func (p *ConnectPlayer) rebase(progress time.Duration) {
	p.progress = progress
	p.endAt = time.Now().Add(p.duration - progress)
}

func (p *ConnectPlayer) believe(progress time.Duration, running bool) {
	p.anchor, p.anchorAt, p.anchorRunning = progress, time.Now(), running
}

func (p *ConnectPlayer) believed() time.Duration {
	if p.anchorRunning {
		return p.anchor + time.Since(p.anchorAt)
	}
	return p.anchor
}

func (p *ConnectPlayer) report(kind room.PlayerEventKind, progress time.Duration, running bool) {
	p.believe(progress, running)
	p.cfg.Emit(room.PlayerEvent{Kind: kind, EntryID: p.cur.EntryID, Elapsed: progress, Via: ID})
}

func (p *ConnectPlayer) checkSeek(progress time.Duration) {
	if d := progress - p.believed(); d > p.t.SeekTolerance || d < -p.t.SeekTolerance {
		p.report(room.Seeked, progress, p.anchorRunning)
	}
}

// noteVolume reports a change in the device's volume made outside kookbox. Devices round, so small differences are
// ignored.
func (p *ConnectPlayer) noteVolume(st *PlayerState) {
	if st.Device.Volume == nil {
		return
	}
	v, prev := *st.Device.Volume, p.observed
	p.observed = &v
	switch {
	case prev == nil || p.volume < 0 || p.mutePaused || time.Since(p.volumeSetAt) < p.t.StopSettle:
	case !volumeMoved(*prev, v) || !volumeMoved(p.volume, v):
	default:
		p.reportVolume(v)
	}
}

func volumeMoved(a, b int) bool {
	return a-b > 2 || b-a > 2 || (a == 0) != (b == 0)
}

func (p *ConnectPlayer) reportVolume(v int) {
	p.volume = v
	p.cfg.Emit(room.PlayerEvent{Kind: room.VolumeReported, EntryID: p.cur.EntryID, Volume: v, Via: ID})
}

func (p *ConnectPlayer) noteQuota(err error) {
	var ae *APIError
	if errors.As(err, &ae) && ae.Status == http.StatusTooManyRequests && ae.RetryAfter > 0 {
		p.quietUntil = time.Now().Add(ae.RetryAfter)
	}
}

func (p *ConnectPlayer) pollStart(ctx context.Context, st *PlayerState, err error) {
	switch {
	case err != nil && !isTransient(err):
		p.halt(p.event(err))
		return
	case err == nil && p.fresh(st):
		p.uri = st.Item.URI
		p.ph = playing
		p.duration = time.Duration(st.Item.DurationMS) * time.Millisecond
		progress, _ := st.Progress()
		p.rebase(progress)
		p.believe(progress, !p.paused)
		p.cfg.Emit(room.PlayerEvent{Kind: room.Started, EntryID: p.cur.EntryID, Elapsed: progress})
		p.mutePaused = p.volume == 0 && p.applyVolume() != nil
		if p.volume > 0 {
			_ = p.applyVolume()
		}
		if p.paused || p.mutePaused {
			p.pause(ctx)
		}
		p.settled()
		return
	}
	if time.Now().After(p.deadline) {
		p.halt(p.event(ErrStartTimeout))
	}
}

// pollStop reports the pending event once the device is no longer playing for us. While Spotify can't say, the
// handover stays blocked; if Spotify refuses to answer at all, until the track would have ended.
func (p *ConnectPlayer) pollStop(ctx context.Context, st *PlayerState, err error) {
	stopped := err == nil && (st == nil || !st.IsPlaying || st.Device.ID != p.cfg.DeviceID)
	switch {
	case stopped && time.Since(p.kickedAt) >= p.t.StopSettle:
		p.finish(p.pend)
	case stopped:
	case err != nil && !isTransient(err) && !time.Now().Before(p.endAt.Add(p.t.FinalWindow)):
		if p.pend != nil {
			p.pend.Err = errors.Join(p.pend.Err, ErrLost, err)
		}
		p.finish(p.pend)
	case err != nil && !isTransient(err):
		p.stopTries++
	case err == nil && p.stopTries > 0 && p.pend != nil && p.pend.Kind == room.Ended && st.Item != nil && st.Item.URI != p.uri:
		// Something else started after our pause: the host has taken the device over.
		p.finish(p.pend)
	default:
		p.stopTries++
		if p.stopTries == p.t.MaxFailures && p.pend != nil && p.pend.Kind == room.Ended && !p.stalled {
			p.stalled = true
			p.emit(room.Stalled, nil)
		}
		p.pause(ctx)
	}
}

func (p *ConnectPlayer) guardLate(st *PlayerState, err error) {
	if !time.Now().Before(p.late.until) {
		p.late = nil
		return
	}
	if err == nil && p.late.matches(st, p.cfg.DeviceID) {
		p.log.Warn("spotify started a track after it was abandoned; pausing it", "uri", st.Item.URI)
		p.pause(context.Background())
	}
}

// fresh reports whether the device is now playing a track started by our play call. The URI may be a
// relinked one, so it is not compared with what we asked for.
func (p *ConnectPlayer) fresh(st *PlayerState) bool {
	if st == nil || !st.IsPlaying || st.Item == nil || st.Device.ID != p.cfg.DeviceID {
		return false
	}
	if p.late != nil && p.late.uri != p.uri && st.Item.URI == p.late.uri && time.Now().Before(p.late.until) {
		return false
	}
	if !p.baseline {
		return st.Item.URI == p.uri || st.ProgressMS < 3000
	}
	b := p.before
	if b == nil || b.Item == nil || !b.IsPlaying {
		return true
	}
	return st.Item.URI != b.Item.URI || st.ProgressMS < b.ProgressMS || st.Item.URI == p.uri && st.ProgressMS < 3000
}

// event builds the report for the current item: Failed before it started, Ended after.
func (p *ConnectPlayer) event(err error) *room.PlayerEvent {
	if p.cur == nil {
		return nil
	}
	kind := room.Ended
	if p.ph == starting {
		kind = room.Failed
	}
	return &room.PlayerEvent{Kind: kind, EntryID: p.cur.EntryID, Err: err}
}

// interrupted ends the current item because the host put something else on the account. The device is left alone
// and the cue waits for Resume.
func (p *ConnectPlayer) interrupted() {
	if !p.paused {
		p.paused, p.pauseSure, p.pausedAt = true, true, time.Now()
	}
	ev := p.event(ErrInterrupted)
	if ev != nil {
		ev.Via = ID
	}
	p.finish(ev)
}

// halt pauses the device and reports ev (nil for nothing) once Spotify confirms it has stopped.
func (p *ConnectPlayer) halt(ev *room.PlayerEvent) {
	if p.cur == nil || p.ph == stopping {
		return
	}
	p.abandoned = p.ph == starting && p.uri != ""
	p.ph, p.pend, p.stopTries, p.resumeBy = stopping, ev, 0, time.Time{}
	p.pause(context.Background())
}

func (p *ConnectPlayer) finish(ev *room.PlayerEvent) {
	if ev != nil {
		p.cfg.Emit(*ev)
	}
	if p.abandoned {
		p.late = &abandonedStart{uri: p.uri, dur: p.cur.Track.Duration, kicked: p.kickedAt, until: time.Now().Add(p.t.StartTimeout)}
		if p.before != nil && p.before.Item != nil {
			p.late.before = p.before.Item.URI
		}
	}
	p.cur, p.ph, p.uri, p.before, p.stalled, p.pend, p.resumeBy, p.abandoned = nil, idle, "", nil, false, nil, time.Time{}, false
	p.settled()
}

func (p *ConnectPlayer) whenSettled(f func()) {
	p.waiters = append(p.waiters, f)
	p.settled()
}

func (p *ConnectPlayer) settled() {
	if p.ph == starting || p.ph == stopping {
		return
	}
	ws := p.waiters
	p.waiters = nil
	for _, f := range ws {
		f()
	}
}

func (p *ConnectPlayer) allowed() error {
	if p.cfg.Allowed == nil {
		return nil
	}
	return p.callErr(p.cfg.Allowed)
}

func (p *ConnectPlayer) emit(kind room.PlayerEventKind, err error) {
	p.cfg.Emit(room.PlayerEvent{Kind: kind, EntryID: p.cur.EntryID, Err: err})
}

func (p *ConnectPlayer) pause(context.Context) {
	if err := p.callErr(func(ctx context.Context) error { return p.cfg.Remote.Pause(ctx, p.cfg.DeviceID) }); err != nil {
		p.log.Debug("spotify pause failed", "err", err)
	}
}

func (p *ConnectPlayer) applyVolume() error {
	v := p.volume
	p.volumeSetAt = time.Now()
	err := p.callErr(func(ctx context.Context) error { return p.cfg.Remote.SetVolume(ctx, p.cfg.DeviceID, v) })
	if err != nil {
		p.log.Debug("spotify volume failed", "err", err)
	}
	return err
}

func (p *ConnectPlayer) callErr(f func(ctx context.Context) error) error {
	ctx, cancel := context.WithTimeout(context.Background(), p.t.CallTimeout)
	defer cancel()
	err := f(ctx)
	p.noteQuota(err)
	return err
}

// isTransient reports errors after which the device may or may not have acted.
func isTransient(err error) bool {
	if err == nil {
		return false
	}
	for _, e := range []error{ErrNotLinked, ErrRelink, ErrQuota, ErrPremiumRequired, ErrNoActiveDevice, ErrScope, ErrNotConfigured} {
		if errors.Is(err, e) {
			return false
		}
	}
	var ae *APIError
	return !errors.As(err, &ae) || ae.Status >= 500 || ae.Status == 429
}
