package spotify

import (
	"context"
	"errors"
	"log/slog"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/room"
)

// Errors reported with player events.
var (
	ErrStartTimeout = errors.New("spotify: the device did not start the track")
	ErrInterrupted  = errors.New("spotify: playback was taken over on the Spotify account")
	ErrLost         = errors.New("spotify: lost contact with the player")
	errSkipped      = errors.New("spotify: skipped before it started")
)

// Remote is the part of the Web API the player drives.
type Remote interface {
	State(ctx context.Context) (*PlayerState, error)
	Play(ctx context.Context, deviceID, uri string) error
	Resume(ctx context.Context, deviceID string) error
	Pause(ctx context.Context, deviceID string) error
	RepeatOff(ctx context.Context, deviceID string) error
	SetVolume(ctx context.Context, deviceID string, volume int) error
}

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
	MaxFailures  int
}

func (t Timings) withDefaults() Timings {
	def := func(d *time.Duration, v time.Duration) {
		if *d <= 0 {
			*d = v
		}
	}
	def(&t.StartPoll, 150*time.Millisecond)
	def(&t.StartTimeout, 10*time.Second)
	def(&t.MidPoll, 10*time.Second)
	def(&t.NearPoll, 2*time.Second)
	def(&t.NearWindow, 20*time.Second)
	def(&t.FinalPoll, 500*time.Millisecond)
	def(&t.FinalWindow, 5*time.Second)
	def(&t.CallTimeout, 10*time.Second)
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
	Emit    func(room.PlayerEvent)
	Logger  *slog.Logger
	Timings Timings
}

type phase int

const (
	idle phase = iota
	starting
	playing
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

	cue      *room.Item
	cur      *room.Item
	ph       phase
	uri      string
	paused   bool
	volume   int
	stalled  bool
	deadline time.Time
	before   *PlayerState
	duration time.Duration
	progress time.Duration
	frozen   int
	failures int
	endAt    time.Time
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

// Cue implements room.Player.
func (p *ConnectPlayer) Cue(it *room.Item) { p.post(func() { p.cue = it }) }

// Skip implements room.Player.
func (p *ConnectPlayer) Skip(entryID string) {
	p.post(func() {
		if p.cur == nil || p.cur.EntryID != entryID {
			return
		}
		ctx := context.Background()
		if p.ph == starting {
			p.pause(ctx)
			p.finish(room.Failed, errSkipped)
			return
		}
		p.endWithPause(ctx, nil)
	})
}

// Pause implements room.Player.
func (p *ConnectPlayer) Pause() {
	p.post(func() {
		if p.paused {
			return
		}
		p.paused = true
		if p.ph == playing {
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
		if p.ph == playing {
			p.frozen = 0
			if err := p.callErr(func(ctx context.Context) error { return p.cfg.Remote.Resume(ctx, p.cfg.DeviceID) }); err != nil {
				p.log.Warn("spotify resume failed", "err", err)
			}
		}
	})
}

// SetVolume implements room.Player.
func (p *ConnectPlayer) SetVolume(v int) {
	p.post(func() {
		p.volume = v
		if p.ph != idle {
			p.applyVolume()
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
	switch {
	case p.ph == starting:
		return p.t.StartPoll, true
	case p.ph != playing || p.paused:
		return 0, false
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
	p.cur, p.stalled, p.frozen, p.failures = it, false, 0, 0
	id, err := p.cfg.TrackID(ctx, it.Track)
	if err == nil && !ValidTrackID(id) {
		err = errors.New("spotify: library row has no Spotify track id")
	}
	if err != nil {
		p.ph = starting
		p.finish(room.Failed, err)
		return
	}
	p.before = nil
	if err := p.callErr(func(ctx context.Context) (err error) {
		p.before, err = p.cfg.Remote.State(ctx)
		return err
	}); err != nil && !isTransient(err) {
		p.ph = starting
		p.finish(room.Failed, err)
		return
	}
	if err := p.callErr(func(ctx context.Context) error { return p.cfg.Remote.RepeatOff(ctx, p.cfg.DeviceID) }); err != nil {
		p.log.Debug("spotify repeat off failed", "err", err)
	}
	p.uri = URI(id)
	p.ph = starting
	p.deadline = time.Now().Add(p.t.StartTimeout)
	if err := p.callErr(func(ctx context.Context) error { return p.cfg.Remote.Play(ctx, p.cfg.DeviceID, p.uri) }); err != nil {
		if isTransient(err) {
			p.pause(ctx)
		}
		p.finish(room.Failed, err)
	}
}

func (p *ConnectPlayer) poll(ctx context.Context) {
	var st *PlayerState
	err := p.callErr(func(ctx context.Context) (err error) {
		st, err = p.cfg.Remote.State(ctx)
		return err
	})
	if p.ph == starting {
		p.pollStart(ctx, st, err)
		return
	}
	if err != nil {
		p.failures++
		if !isTransient(err) || p.failures >= p.t.MaxFailures {
			p.finish(room.Ended, errors.Join(ErrLost, err))
		}
		return
	}
	p.failures = 0
	ours := st != nil && st.Device.ID == p.cfg.DeviceID && st.Item != nil && st.Item.URI == p.uri
	progress := time.Duration(0)
	if st != nil {
		progress = time.Duration(st.ProgressMS) * time.Millisecond
	}
	near := p.duration-p.progress <= p.t.FinalWindow || time.Until(p.endAt) <= p.t.FinalWindow
	switch {
	case !ours && near:
		p.endWithPause(ctx, nil)
		return
	case !ours:
		p.finish(room.Ended, ErrInterrupted)
		return
	case !st.IsPlaying && progress == 0:
		p.endWithPause(ctx, nil)
		return
	case !st.IsPlaying && near:
		p.endWithPause(ctx, nil)
		return
	case !st.IsPlaying:
		if !p.stalled {
			p.stalled = true
			p.emit(room.Stalled, nil)
		}
		p.progress = progress
		p.endAt = time.Now().Add(p.duration - progress)
		return
	}
	if p.stalled {
		p.stalled = false
		p.emit(room.Unstalled, nil)
	}
	if progress == p.progress && near {
		p.frozen++
		if p.frozen >= 2 {
			p.endWithPause(ctx, nil)
			return
		}
	} else {
		p.frozen = 0
	}
	p.progress = progress
	p.endAt = time.Now().Add(p.duration - progress)
}

func (p *ConnectPlayer) pollStart(ctx context.Context, st *PlayerState, err error) {
	switch {
	case err != nil && !isTransient(err):
		p.pause(ctx)
		p.finish(room.Failed, err)
		return
	case err == nil && p.fresh(st):
		p.uri = st.Item.URI
		p.ph = playing
		p.duration = time.Duration(st.Item.DurationMS) * time.Millisecond
		p.progress = time.Duration(st.ProgressMS) * time.Millisecond
		p.endAt = time.Now().Add(p.duration - p.progress)
		p.emit(room.Started, nil)
		if p.volume >= 0 {
			p.applyVolume()
		}
		if p.paused {
			p.pause(ctx)
		}
		return
	}
	if time.Now().After(p.deadline) {
		p.pause(ctx)
		p.finish(room.Failed, ErrStartTimeout)
	}
}

// fresh reports whether the device is now playing a track started by our play call. The URI may be a
// relinked one, so it is not compared with what we asked for.
func (p *ConnectPlayer) fresh(st *PlayerState) bool {
	if st == nil || !st.IsPlaying || st.Item == nil || st.Device.ID != p.cfg.DeviceID {
		return false
	}
	b := p.before
	if b == nil || b.Item == nil || !b.IsPlaying {
		return true
	}
	return st.Item.URI != b.Item.URI || st.ProgressMS < b.ProgressMS || st.Item.URI == p.uri && st.ProgressMS < 3000
}

func (p *ConnectPlayer) endWithPause(ctx context.Context, err error) {
	p.pause(ctx)
	p.finish(room.Ended, err)
}

func (p *ConnectPlayer) finish(kind room.PlayerEventKind, err error) {
	if p.cur == nil {
		return
	}
	p.emit(kind, err)
	p.cur, p.ph, p.uri, p.before, p.stalled = nil, idle, "", nil, false
}

func (p *ConnectPlayer) emit(kind room.PlayerEventKind, err error) {
	p.cfg.Emit(room.PlayerEvent{Kind: kind, EntryID: p.cur.EntryID, Err: err})
}

func (p *ConnectPlayer) pause(context.Context) {
	if err := p.callErr(func(ctx context.Context) error { return p.cfg.Remote.Pause(ctx, p.cfg.DeviceID) }); err != nil {
		p.log.Debug("spotify pause failed", "err", err)
	}
}

func (p *ConnectPlayer) applyVolume() {
	v := p.volume
	if err := p.callErr(func(ctx context.Context) error { return p.cfg.Remote.SetVolume(ctx, p.cfg.DeviceID, v) }); err != nil {
		p.log.Debug("spotify volume failed", "err", err)
	}
}

func (p *ConnectPlayer) callErr(f func(ctx context.Context) error) error {
	ctx, cancel := context.WithTimeout(context.Background(), p.t.CallTimeout)
	defer cancel()
	return f(ctx)
}

// isTransient reports errors after which the device may or may not have acted.
func isTransient(err error) bool {
	if err == nil {
		return false
	}
	for _, e := range []error{ErrNotLinked, ErrRelink, ErrQuota, ErrPremiumRequired, ErrNoActiveDevice, ErrScope} {
		if errors.Is(err, e) {
			return false
		}
	}
	var ae *APIError
	return !errors.As(err, &ae) || ae.Status >= 500 || ae.Status == 429
}
