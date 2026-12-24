package room

import (
	"errors"
	"sync"
	"time"
)

// ErrTakenOver ends an item whose device was given something else to play outside kookbox.
var ErrTakenOver = errors.New("playback was taken over outside kookbox")

// Item is what the room asks a player to play.
type Item struct {
	EntryID string
	Track   Track
}

// Player plays a room's items, mirroring the mixer: one current item and one cue.
type Player interface {
	// Cue sets the item to start when the current one ends (at once if nothing is playing); nil clears it.
	Cue(*Item)
	// Skip ends the current item, but only if it is still the given entry.
	Skip(entryID string)
	// Pause holds the current item; a cue waits for Resume.
	Pause()
	Resume()
	// SetVolume sets the output level, 0 to 100.
	SetVolume(volume int)
}

// PlayerEventKind identifies a player event.
type PlayerEventKind int

// Player events.
const (
	Started PlayerEventKind = iota + 1
	Ended
	// Failed means the cued item never started.
	Failed
	Stalled
	Unstalled
	// Paused and Resumed confirm the transport on the stream; EntryID is empty when nothing is playing.
	Paused
	Resumed
	// HeldExternally and ReleasedExternally report a pause or play made on the device outside kookbox.
	HeldExternally
	ReleasedExternally
	// Seeked reports that the item's progress jumped to Elapsed.
	Seeked
	// VolumeReported reports a volume set on the device outside kookbox. With no EntryID it is the volume of the
	// speaker the room plays on, which the room always takes on.
	VolumeReported
)

// Follower is a Player that can take on transport and volume changes made on its device, without sending them back
// to that device.
type Follower interface {
	Follow(paused bool)
	FollowVolume(volume int)
}

// PlayerEvent reports a change in what a player is playing. Pos is only meaningful when OnStream is set; Elapsed is how much of the item had played.
type PlayerEvent struct {
	Kind     PlayerEventKind
	EntryID  string
	Pos      time.Duration
	Elapsed  time.Duration
	OnStream bool
	Err      error
	Volume   int
	// Via names where an external change was made, e.g. a source ID.
	Via string
	// At is when the player emitted the event; the room stamps it if unset.
	At time.Time
}

// PlayerFactory starts a room's player. emit must not block. stop releases the player.
type PlayerFactory func(slug string, emit func(PlayerEvent)) (p Player, stop func(), err error)

const unknownDuration = 3 * time.Minute

// TimerPlayer "plays" each item for its duration without producing audio.
type TimerPlayer struct {
	emit func(PlayerEvent)

	mu       sync.Mutex
	current  string
	cue      *Item
	timer    *time.Timer
	deadline time.Time
	left     time.Duration
	gen      int
	paused   bool
	stopped  bool
}

// NewTimerPlayer returns a player that reports Started and Ended on wall-clock timers.
func NewTimerPlayer(emit func(PlayerEvent)) *TimerPlayer { return &TimerPlayer{emit: emit} }

// TimerPlayers is a PlayerFactory for TimerPlayer.
func TimerPlayers(_ string, emit func(PlayerEvent)) (Player, func(), error) {
	p := NewTimerPlayer(emit)
	return p, p.Stop, nil
}

// Cue implements Player.
func (p *TimerPlayer) Cue(it *Item) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.cue = it
	if p.current == "" && !p.paused {
		p.startCue()
	}
}

// Skip implements Player.
func (p *TimerPlayer) Skip(entryID string) {
	p.mu.Lock()
	defer p.mu.Unlock()
	if p.current == entryID {
		p.end()
	}
}

// Pause implements Player.
func (p *TimerPlayer) Pause() {
	p.mu.Lock()
	defer p.mu.Unlock()
	if p.paused {
		return
	}
	p.paused = true
	p.emit(PlayerEvent{Kind: Paused, EntryID: p.current})
	if p.timer != nil {
		p.left = time.Until(p.deadline)
		p.disarm()
	}
}

// Resume implements Player.
func (p *TimerPlayer) Resume() {
	p.mu.Lock()
	defer p.mu.Unlock()
	if !p.paused {
		return
	}
	p.paused = false
	p.emit(PlayerEvent{Kind: Resumed, EntryID: p.current})
	if p.current == "" {
		p.startCue()
		return
	}
	p.arm(p.left)
}

// SetVolume implements Player.
func (p *TimerPlayer) SetVolume(int) {}

// Stop cancels any timer; no more events are emitted.
func (p *TimerPlayer) Stop() {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.stopped = true
	p.disarm()
}

func (p *TimerPlayer) end() {
	if p.stopped || p.current == "" {
		return
	}
	p.disarm()
	p.emit(PlayerEvent{Kind: Ended, EntryID: p.current})
	p.current = ""
	if !p.paused {
		p.startCue()
	}
}

func (p *TimerPlayer) startCue() {
	if p.stopped || p.cue == nil {
		return
	}
	it := p.cue
	p.cue = nil
	p.current = it.EntryID
	d := it.Track.Duration
	if d <= 0 {
		d = unknownDuration
	}
	p.emit(PlayerEvent{Kind: Started, EntryID: it.EntryID})
	p.arm(d)
}

func (p *TimerPlayer) arm(d time.Duration) {
	p.gen++
	gen := p.gen
	p.deadline = time.Now().Add(d)
	p.timer = time.AfterFunc(d, func() {
		p.mu.Lock()
		defer p.mu.Unlock()
		if p.gen == gen {
			p.end()
		}
	})
}

func (p *TimerPlayer) disarm() {
	p.gen++
	if p.timer != nil {
		p.timer.Stop()
		p.timer = nil
	}
}
