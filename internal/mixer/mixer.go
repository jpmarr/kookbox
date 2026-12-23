package mixer

import (
	"context"
	"encoding/binary"
	"log/slog"
	"math"
	"sync"
	"sync/atomic"
	"time"
)

// EventKind identifies a mixer event.
type EventKind int

// Mixer events, delivered in order through Config.OnEvent.
const (
	Started EventKind = iota + 1
	Ended
	Failed
	Paused
	Resumed
	Stalled
	Unstalled
)

func (k EventKind) String() string {
	switch k {
	case Started:
		return "started"
	case Ended:
		return "ended"
	case Failed:
		return "failed"
	case Paused:
		return "paused"
	case Resumed:
		return "resumed"
	case Stalled:
		return "stalled"
	case Unstalled:
		return "unstalled"
	}
	return "unknown"
}

// EndReason says why an item ended.
type EndReason int

// End reasons.
const (
	Finished EndReason = iota + 1
	Skipped
)

// Event reports a change on the room stream. Failed means the item never started.
// Elapsed is how much of the item had been played at StreamPos; At is when the mixer emitted it.
type Event struct {
	Kind      EventKind
	ItemID    string
	StreamPos StreamPos
	Elapsed   StreamPos
	Reason    EndReason
	Err       error
	At        time.Time
}

// Config configures a Mixer.
type Config struct {
	Crossfade time.Duration
	OnEvent   func(Event)
	Encoder   EncoderFactory
	// FullEncoder encodes the stream before volume, served with level=full; nil leaves that stream unavailable.
	FullEncoder EncoderFactory
	Logger      *slog.Logger
}

type cmdKind int

const (
	cmdCue cmdKind = iota
	cmdSkip
	cmdPause
	cmdResume
	cmdInput
)

type command struct {
	kind  cmdKind
	deck  *deck
	input *input
	item  string
}

// Mixer plays a room's items as one paced stream: Cue the next item, Skip, Pause and Resume, and serve listeners over HTTP.
type Mixer struct {
	cfg    Config
	log    *slog.Logger
	ctx    context.Context
	cancel context.CancelFunc
	xf     int

	mu     sync.Mutex
	cmds   []command
	closed bool

	decks sync.WaitGroup
	slots chan struct{}

	pos      atomic.Int64
	target   atomic.Uint32
	gain     float32
	framePos StreamPos
	current  *deck
	cue      *deck
	fading   []*deck
	input    *input
	paused   bool

	events  *eventQueue
	out     *mp3Output
	full    *mp3Output
	tap     pcmTap
	anchors anchors
	stats   stats
}

type stats struct {
	underruns atomic.Int64
	lagged    atomic.Int64
	lateMax   atomic.Int64
}

// New creates a mixer. Run must be called for it to produce audio.
func New(cfg Config) *Mixer {
	if cfg.Logger == nil {
		cfg.Logger = slog.Default()
	}
	if cfg.OnEvent == nil {
		cfg.OnEvent = func(Event) {}
	}
	ctx, cancel := context.WithCancel(context.Background())
	m := &Mixer{
		cfg:    cfg,
		log:    cfg.Logger,
		ctx:    ctx,
		cancel: cancel,
		xf:     framesFor(min(max(cfg.Crossfade, 0), MaxCrossfade)),
		slots:  make(chan struct{}, maxDecoders),
		events: newEventQueue(),
		out:    newMP3Output(cfg.Encoder, cfg.Logger),
		full:   newMP3Output(cfg.FullEncoder, cfg.Logger.With("stream", "full")),
		gain:   1,
	}
	m.target.Store(math.Float32bits(1))
	return m
}

// Cue sets the item to start when the current one ends, replacing any earlier cue; nil clears it. Decoding starts at once.
func (m *Mixer) Cue(it *Item) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.closed {
		return
	}
	var d *deck
	if it != nil {
		d = startDeck(m.ctx, it, ringSeconds*SampleRate+m.xf, m.slots, &m.decks)
	}
	m.cmds = append(m.cmds, command{kind: cmdCue, deck: d})
}

// SetInput mixes a live source into the stream on top of any item, replacing an earlier one; nil stops it.
// Its Open is called again after a failure until the input is replaced.
func (m *Mixer) SetInput(it *Item) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.closed {
		return
	}
	var in *input
	if it != nil {
		in = startInput(m.ctx, it, &m.decks, m.log)
	}
	m.cmds = append(m.cmds, command{kind: cmdInput, input: in})
}

// Skip ends the current item with a short fade and starts the cue, if any.
func (m *Mixer) Skip() { m.post(cmdSkip) }

// SkipItem skips like Skip, but only if the item with this ID is still current when the command is applied.
func (m *Mixer) SkipItem(id string) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if !m.closed {
		m.cmds = append(m.cmds, command{kind: cmdSkip, item: id})
	}
}

// Pause outputs silence and holds every deck where it is.
func (m *Mixer) Pause() { m.post(cmdPause) }

// Resume continues after Pause.
func (m *Mixer) Resume() { m.post(cmdResume) }

// SetVolume sets the output level from 0 to 100 on a square-law curve; the default is full level.
func (m *Mixer) SetVolume(volume int) {
	v := float32(min(max(volume, 0), 100)) / 100
	m.target.Store(math.Float32bits(v * v))
}

// Position is the stream clock: frames produced since Run started.
func (m *Mixer) Position() StreamPos { return StreamPos(m.pos.Load()) }

func (m *Mixer) post(k cmdKind) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if !m.closed {
		m.cmds = append(m.cmds, command{kind: k})
	}
}

// Run produces the stream until ctx ends, then stops every decoder and the encoder before returning.
func (m *Mixer) Run(ctx context.Context) error {
	defer m.cancel()
	var wg sync.WaitGroup
	wg.Go(func() { m.events.deliver(ctx, m.cfg.OnEvent) })
	wg.Go(func() { m.out.supervise(ctx) })
	wg.Go(func() { m.full.supervise(ctx) })
	m.loop(ctx)

	m.mu.Lock()
	m.closed = true
	for _, c := range m.cmds {
		if c.deck != nil {
			c.deck.retire()
		}
		if c.input != nil {
			c.input.retire()
		}
	}
	m.cmds = nil
	m.mu.Unlock()
	m.cancel()
	m.decks.Wait()
	m.tap.close()
	m.closeStreams()
	wg.Wait()
	return nil
}

func (m *Mixer) loop(ctx context.Context) {
	start := time.Now()
	var produced int64
	timer := time.NewTimer(0)
	defer timer.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-timer.C:
		}
		due := framesSince(time.Since(start))
		if late := due - produced - blockFrames; late > 5*blockFrames {
			m.stats.lateMax.Store(max(m.stats.lateMax.Load(), late))
			m.log.Warn("mixer: pacing fell behind; catching up", "behind", StreamPos(late).Duration())
		}
		for produced+blockFrames <= due {
			m.applyCommands()
			block, full := make([]byte, blockFrames*frameBytes), make([]byte, blockFrames*frameBytes)
			pos := m.framePos
			m.mixBlock(block, full)
			b := PCMBlock{Pos: pos, Data: block}
			if n := m.tap.publish(b); n > 0 {
				m.stats.lagged.Add(int64(n))
			}
			m.out.send(b)
			m.full.send(PCMBlock{Pos: pos, Data: full})
			produced += blockFrames
		}
		timer.Reset(time.Until(start.Add(framesDuration(produced + blockFrames))))
	}
}

func framesSince(d time.Duration) int64 {
	return int64(d/time.Second)*SampleRate + int64(d%time.Second)*SampleRate/int64(time.Second)
}

func framesDuration(frames int64) time.Duration {
	return time.Duration(frames/SampleRate)*time.Second + time.Duration(frames%SampleRate)*time.Second/SampleRate
}

func (m *Mixer) applyCommands() {
	m.mu.Lock()
	cmds := m.cmds
	m.cmds = nil
	m.mu.Unlock()
	for _, c := range cmds {
		switch c.kind {
		case cmdCue:
			if m.cue != nil {
				m.cue.retire()
			}
			m.cue = c.deck
		case cmdSkip:
			if c.item == "" || m.current != nil && m.current.item.ID == c.item {
				m.skip()
			}
		case cmdPause:
			if !m.paused {
				m.paused = true
				m.emit(m.currentEvent(Paused))
			}
		case cmdResume:
			if m.paused {
				m.paused = false
				m.emit(m.currentEvent(Resumed))
			}
		case cmdInput:
			if m.input != nil {
				m.input.retire()
			}
			m.input = c.input
		}
	}
}

func (m *Mixer) currentEvent(k EventKind) Event {
	e := Event{Kind: k, StreamPos: m.framePos}
	if m.current != nil {
		e.ItemID, e.Elapsed = m.current.item.ID, m.current.played
	}
	return e
}

func (m *Mixer) skip() {
	if m.paused {
		for _, d := range m.fading {
			d.retire()
		}
		clear(m.fading)
		m.fading = m.fading[:0]
		if m.current != nil {
			m.endCurrent(Skipped, nil, fadeNone, 0)
		}
		return
	}
	for _, d := range m.fading {
		d.startFade(fadeCut, skipFade)
	}
	if m.current != nil {
		m.endCurrent(Skipped, nil, fadeCut, skipFade)
	}
}

func (m *Mixer) mixBlock(out, full []byte) {
	from, to := m.gain, math.Float32frombits(m.target.Load())
	if m.current == nil && len(m.fading) == 0 && m.input == nil {
		from = to
	}
	if m.input != nil {
		m.input.trim()
	}
	for f := range blockFrames {
		var l, r float32
		if !m.paused {
			l, r = m.mixFrame()
		}
		if m.input != nil {
			il, ir := m.input.next()
			if !m.paused {
				l, r = l+il, r+ir
			}
		}
		g := from + (to-from)*float32(f+1)/blockFrames
		putFrame(full[f*frameBytes:], l, r)
		putFrame(out[f*frameBytes:], l*g, r*g)
		m.framePos++
	}
	m.gain = to
	m.pos.Store(int64(m.framePos))
	for _, d := range m.fading {
		d.ring.signal()
	}
	if m.current != nil {
		m.current.ring.signal()
	}
	if m.input != nil {
		m.input.ring.signal()
	}
}

func putFrame(b []byte, l, r float32) {
	binary.LittleEndian.PutUint16(b, uint16(clamp(l)))
	binary.LittleEndian.PutUint16(b[2:], uint16(clamp(r)))
}

func clamp(v float32) int16 {
	switch {
	case v > 32767:
		return 32767
	case v < -32768:
		return -32768
	}
	return int16(v)
}

func (m *Mixer) mixFrame() (l, r float32) {
	m.transition()
	kept := m.fading[:0]
	for _, d := range m.fading {
		fl, fr, ok, done := d.next()
		l, r = l+fl, r+fr
		if ok && !done {
			kept = append(kept, d)
			continue
		}
		d.retire()
	}
	clear(m.fading[len(kept):])
	m.fading = kept

	for range 2 {
		d := m.current
		if d == nil {
			return l, r
		}
		fl, fr, ok, _ := d.next()
		if ok {
			if d.stalled {
				d.stalled = false
				m.emit(Event{Kind: Unstalled, ItemID: d.item.ID, StreamPos: m.framePos, Elapsed: d.played - 1})
			}
			return l + fl, r + fr
		}
		if !d.ring.drained() {
			if !d.stalled {
				d.stalled = true
				m.stats.underruns.Add(1)
				m.emit(Event{Kind: Stalled, ItemID: d.item.ID, StreamPos: m.framePos, Elapsed: d.played})
			}
			return l, r
		}
		m.endCurrent(Finished, d.failure(), fadeNone, 0)
		m.transition()
	}
	return l, r
}

func (m *Mixer) transition() {
	c := m.cue
	if c == nil {
		return
	}
	if c.failedBeforeStart() {
		m.emit(Event{Kind: Failed, ItemID: c.item.ID, StreamPos: m.framePos, Err: c.failure()})
		c.retire()
		m.cue = nil
		return
	}
	if !c.ready() {
		return
	}
	cur := m.current
	if cur == nil {
		m.promote(fadeNone, 0)
		return
	}
	if m.xf == 0 || cur.fade == fadeIn || !cur.ring.eof.Load() {
		return
	}
	n := cur.ring.len()
	if n == 0 || n > m.xf || n > c.ring.len() {
		return
	}
	m.endCurrent(Finished, cur.failure(), fadeOut, n)
	m.promote(fadeIn, n)
}

func (m *Mixer) promote(kind fadeKind, frames int) {
	d := m.cue
	m.cue = nil
	if kind != fadeNone {
		d.startFade(kind, frames)
	}
	m.current = d
	m.emit(Event{Kind: Started, ItemID: d.item.ID, StreamPos: m.framePos})
}

func (m *Mixer) endCurrent(reason EndReason, err error, kind fadeKind, frames int) {
	d := m.current
	m.current = nil
	m.emit(Event{Kind: Ended, ItemID: d.item.ID, StreamPos: m.framePos, Elapsed: d.played, Reason: reason, Err: err})
	if kind == fadeNone || d.ring.len() == 0 {
		d.retire()
		return
	}
	if kind == fadeCut {
		d.retire()
	}
	d.startFade(kind, frames)
	m.fading = append(m.fading, d)
}

func (m *Mixer) emit(e Event) {
	e.At = time.Now()
	m.events.push(e)
}

type eventQueue struct {
	mu   sync.Mutex
	q    []Event
	wake chan struct{}
}

func newEventQueue() *eventQueue { return &eventQueue{wake: make(chan struct{}, 1)} }

func (e *eventQueue) push(ev Event) {
	e.mu.Lock()
	e.q = append(e.q, ev)
	e.mu.Unlock()
	select {
	case e.wake <- struct{}{}:
	default:
	}
}

func (e *eventQueue) deliver(ctx context.Context, fn func(Event)) {
	for {
		e.mu.Lock()
		q := e.q
		e.q = nil
		e.mu.Unlock()
		for _, ev := range q {
			fn(ev)
		}
		if len(q) > 0 {
			continue
		}
		select {
		case <-ctx.Done():
			return
		case <-e.wake:
		}
	}
}
