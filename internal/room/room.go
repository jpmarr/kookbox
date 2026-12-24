package room

import (
	"context"
	"crypto/rand"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"strconv"
	"strings"
	"sync/atomic"
	"time"
	"unicode/utf8"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/library"
	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/theme"
)

// Defaults for Config.
const (
	DefaultUpcoming       = 20
	DefaultReplayRing     = 256
	DefaultEndGrace       = 2 * time.Second
	DefaultFailureBackoff = 30 * time.Second
	DefaultMaxFailures    = 5
	DefaultPollDuration   = 30 * time.Second
	DefaultExternalSettle = 2 * time.Second
	maxDedication         = 280
	defaultDedication     = "This one's for you…"
	maxPanics             = 5
	staleCue              = "?"
	panicWindow           = time.Minute
)

// ErrClosed means the room has stopped.
var ErrClosed = errors.New("room: closed")

// ErrPanicLoop means a room closed after its handlers kept panicking.
var ErrPanicLoop = errors.New("room: handlers keep panicking")

// Config configures one room.
type Config struct {
	ID                      int64
	Slug                    string
	Store                   Store
	Players                 PlayerFactory
	Eligible                Eligible
	Logger                  *slog.Logger
	Permissions             rules.Permissions
	Names                   func(userID string) string
	Avatars                 func(userID string) string
	AllowConsecutiveArtists bool
	// UserBanned, if set, runs on its own goroutine after a user ban is committed.
	UserBanned func(roomID int64, userID string)
	// LibraryChanged, if set, runs on its own goroutine after a request adds autoplay tracks to the library.
	LibraryChanged func()
	// MissingArt, if set, is called when queued tracks from remote sources still have no artwork stored.
	MissingArt func()
	// Remote, if set, admits tracks from live-searched sources and says whether their sources can play.
	Remote RemoteTracks
	// Themes defaults to the skins built into the client.
	Themes *theme.Catalog
	// Packs are installed once into the room on load; none when nil.
	Packs         []theme.Pack
	NoAudioStream bool
	OutputLatency time.Duration

	Upcoming   int
	ReplayRing int
	EndGrace   time.Duration
	// CueGrace extends EndGrace while the next item is cued but has not started yet.
	CueGrace       time.Duration
	FailureBackoff time.Duration
	MaxFailures    int
	PollDuration   time.Duration
	PresenceGrace  time.Duration
	// ExternalSettle is how long after its own transport or volume command the room ignores the device's reports.
	ExternalSettle time.Duration
}

func (c *Config) defaults() {
	if c.Logger == nil {
		c.Logger = slog.Default()
	}
	if c.Permissions == nil {
		c.Permissions = rules.Listener{}
	}
	if c.Names == nil {
		c.Names = func(string) string { return "" }
	}
	if c.Avatars == nil {
		c.Avatars = func(string) string { return "" }
	}
	if c.Players == nil {
		c.Players = TimerPlayers
	}
	if c.Upcoming <= 0 {
		c.Upcoming = DefaultUpcoming
	}
	if c.ReplayRing <= 0 {
		c.ReplayRing = DefaultReplayRing
	}
	if c.EndGrace <= 0 {
		c.EndGrace = DefaultEndGrace
	}
	if c.FailureBackoff <= 0 {
		c.FailureBackoff = DefaultFailureBackoff
	}
	if c.MaxFailures <= 0 {
		c.MaxFailures = DefaultMaxFailures
	}
	if c.PollDuration <= 0 {
		c.PollDuration = DefaultPollDuration
	}
	if c.PresenceGrace <= 0 {
		c.PresenceGrace = DefaultPresenceGrace
	}
	if c.ExternalSettle <= 0 {
		c.ExternalSettle = DefaultExternalSettle
	}
	if c.Themes == nil {
		c.Themes = theme.Builtin()
	}
}

// Room is one room's actor. All state is owned by the Run goroutine.
type Room struct {
	cfg  Config
	log  *slog.Logger
	mb   *mailbox
	done chan struct{}
	// limit is written by the actor before clients hear of it.
	limit atomic.Pointer[theme.ActiveLimit]

	player  Player
	epoch   string
	seq     uint64
	ring    []*kookboxv1.Event
	subs    map[gateway.Subscription]struct{}
	present map[string]*presence

	head        *Entry
	headStarted bool
	headPos     *uint64
	upcoming    []*Entry
	announced   string

	playing         string
	playingPos      *uint64
	progress        *kookboxv1.Progress
	progressOf      string
	endedPos        *uint64
	checkpoints     []checkpoint
	checkpointsLost uint64
	idle            *kookboxv1.IdleBoundary
	// streamPaused is the player's confirmed transport; paused is the requested one.
	streamPaused bool
	unsaved      int64
	avoid        []int64
	lastHead     *Entry
	lastStarted  *Entry
	pendingGaps  []gap
	loadGone     []int64
	endedEntry   string
	endedElapsed *uint32
	endedErr     bool
	lastPos      *uint64
	cued         string
	graceGen     int
	graceUntil   time.Time
	failures     int
	backoff      bool
	backoffTimer *time.Timer
	// held is why heldEntry, playing or next to play, waits for its player, or "".
	held       string
	heldEntry  string
	skipping   bool
	skipBy     string
	skipEntry  string
	skipReason kookboxv1.QueueChangeReason
	panics     []time.Time

	polls   map[string]*poll
	pollSeq uint64

	paused      bool
	transportAt time.Time
	volume      int
	volumeAt    time.Time
	stalled     bool
	bans        map[BanTarget]Ban
	banTimer    *time.Timer
	banGen      int

	q quotas

	theme roomTheme
	ov    overlays
}

var _ gateway.Room = (*Room)(nil)

type (
	msgJoin struct {
		sub     gateway.Subscription
		epoch   string
		lastSeq uint64
	}
	msgLeave   struct{ sub gateway.Subscription }
	msgRequest struct {
		ctx     context.Context
		entries []*Entry
		album   bool
		reply   chan requestReply
	}
	msgNext struct {
		ctx   context.Context
		by    string
		reply chan error
	}
	msgPlayer  struct{ ev PlayerEvent }
	msgLibrary struct{}
	msgLatency struct{ d time.Duration }
	msgArt     struct{}
	msgMusic   struct{ added *kookboxv1.MusicAdded }
	msgGrace   struct{ gen int }
	msgBackoff struct{}
	msgFunc    struct {
		fn    func()
		reply chan struct{}
	}
)

type msg any

type requestReply struct {
	ids []int64
	err *kookboxv1.Error
}

// New creates a room; Run starts it.
func New(cfg Config) *Room {
	cfg.defaults()
	return &Room{
		cfg:     cfg,
		log:     cfg.Logger.With("room", cfg.Slug),
		mb:      newMailbox(),
		done:    make(chan struct{}),
		subs:    map[gateway.Subscription]struct{}{},
		present: map[string]*presence{},
		polls:   map[string]*poll{},
		bans:    map[BanTarget]Ban{},
		q:       quotas{sent: map[gateway.Subscription]*kookboxv1.PolicyWindow{}, due: map[gateway.Subscription]time.Time{}},
	}
}

// Done is closed when Run has returned.
func (r *Room) Done() <-chan struct{} { return r.done }

// Run loads the queue, starts the player and handles messages until ctx ends.
func (r *Room) Run(ctx context.Context) (err error) {
	defer close(r.done)
	defer func() { r.reject(r.mb.close()) }()
	player, stop, err := r.cfg.Players(r.cfg.Slug, func(ev PlayerEvent) {
		if ev.At.IsZero() {
			ev.At = time.Now()
		}
		r.mb.post(msgPlayer{ev})
	})
	if err != nil {
		return fmt.Errorf("room %s: player: %w", r.cfg.Slug, err)
	}
	defer stop()
	defer r.stopPolls()
	defer r.stopBanTimer()
	defer r.stopPolicyTimer()
	defer r.stopEventTimer()
	defer r.stopPresence()
	r.player = player
	r.epoch = newEpoch()
	if err := guard(func() error { return r.load(ctx) }); err != nil {
		return fmt.Errorf("room %s: load: %w", r.cfg.Slug, err)
	}
	for {
		select {
		case <-ctx.Done():
			return nil
		case <-r.mb.wake:
		}
		batch := r.mb.drain()
		for i, m := range batch {
			if err := r.safeHandle(ctx, m); err != nil {
				r.reject(batch[i+1:])
				return err
			}
		}
	}
}

func (r *Room) reject(msgs []msg) {
	unavailable := rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room closed")
	for _, m := range msgs {
		switch m := m.(type) {
		case msgJoin:
			m.sub.Joined(nil, unavailable)
		case msgRequest:
			m.reply <- requestReply{err: unavailable}
		case msgNext:
			m.reply <- ErrClosed
		case msgSkip:
			m.reply <- unavailable
		case msgVote:
			m.reply <- voteReply{err: unavailable}
		case errReplier:
			m.errReply() <- unavailable
		case msgFunc:
			close(m.reply)
		}
	}
}

// Join implements gateway.Room.
func (r *Room) Join(sub gateway.Subscription, epoch string, lastSeq uint64) {
	if !r.mb.post(msgJoin{sub, epoch, lastSeq}) {
		sub.Joined(nil, &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, Detail: "room closed"})
	}
}

// Leave implements gateway.Room.
func (r *Room) Leave(sub gateway.Subscription) { r.mb.post(msgLeave{sub}) }

// Request implements gateway.Room.
func (r *Room) Request(ctx context.Context, p auth.Principal, req *kookboxv1.Request) (*kookboxv1.RequestResult, *kookboxv1.Error) {
	if p.UserID == "" {
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "sign in to request")
	}
	dedication, to := strings.TrimSpace(req.GetDedication()), req.GetDedicatedToUserId()
	if utf8.RuneCountInString(dedication) > maxDedication {
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "dedication is too long")
	}
	if to != "" && dedication == "" {
		dedication = defaultDedication
	}
	if req.GetLocked() && !r.cfg.Permissions.Allows(p.UserID, rules.RequestLocked) {
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "you can't lock requests")
	}
	tracks, e := r.requested(ctx, p.UserID, req)
	if e != nil {
		return nil, e
	}
	m := msgRequest{
		ctx:   ctx,
		album: req.GetAlbum() != nil,
		reply: make(chan requestReply, 1),
	}
	for _, t := range tracks {
		m.entries = append(m.entries, &Entry{
			Track: t, Kind: Request, RequestedBy: p.UserID, Dedication: dedication, DedicatedTo: to,
			Locked: req.GetLocked(), NonAutoplay: req.GetNonAutoplay(),
		})
	}
	if !r.mb.post(m) {
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room closed")
	}
	select {
	case res := <-m.reply:
		if res.err != nil {
			return nil, res.err
		}
		ids := make([]string, len(res.ids))
		for i, id := range res.ids {
			ids[i] = entryKey(id)
		}
		return &kookboxv1.RequestResult{EntryIds: ids}, nil
	case <-ctx.Done():
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
	}
}

func (r *Room) requested(ctx context.Context, userID string, req *kookboxv1.Request) ([]Track, *kookboxv1.Error) {
	switch {
	case req.GetTrack() != nil:
		if !r.cfg.Permissions.Allows(userID, rules.RequestTrack) {
			return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "you can't request tracks")
		}
		t, e := r.resolve(ctx, req.GetTrack(), true)
		if e != nil {
			return nil, e
		}
		return []Track{t}, nil
	case req.GetAlbum() != nil:
		if !r.cfg.Permissions.Allows(userID, rules.RequestAlbum) {
			return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "you can't request albums")
		}
		return r.resolveAlbum(ctx, req.GetAlbum())
	}
	return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "nothing to request")
}

func (r *Room) resolveAlbum(ctx context.Context, ref *kookboxv1.AlbumRef) ([]Track, *kookboxv1.Error) {
	unknown := rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown album")
	id, err := strconv.ParseInt(ref.GetId(), 10, 64)
	if err != nil || id <= 0 {
		return nil, unknown
	}
	tracks, err := r.cfg.Store.AlbumTracks(ctx, ref.GetSource(), id)
	switch {
	case err != nil:
		r.log.Error("resolve album", "id", id, "err", err)
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "")
	case len(tracks) == 0:
		return nil, unknown
	}
	if r.cfg.Remote != nil {
		checked := map[string]bool{}
		for _, t := range tracks {
			if checked[t.Source] {
				continue
			}
			checked[t.Source] = true
			if e := r.remoteError(r.cfg.Remote.Playable(ctx, r.cfg.ID, t.Source)); e != nil {
				return nil, e
			}
		}
	}
	return tracks, nil
}

// resolve finds a requested track by its public ref. With request set, a track not yet in the library is fetched
// from its source as pending, and the track's source must be playable in the room.
func (r *Room) resolve(ctx context.Context, ref *kookboxv1.TrackRef, request bool) (Track, *kookboxv1.Error) {
	unknown := rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown track")
	id, err := r.trackID(ctx, ref)
	fetch := errors.Is(err, ErrGone) && request && ref.GetSource() != library.Source && r.cfg.Remote != nil
	if fetch {
		if e := r.fetchAllowed(); e != nil {
			return Track{}, e
		}
		id, err = r.cfg.Remote.Admit(ctx, r.cfg.ID, ref.GetSource(), ref.GetId())
		if e := r.remoteError(err); e != nil {
			return Track{}, e
		}
	}
	if err != nil {
		if errors.Is(err, ErrGone) {
			return Track{}, unknown
		}
		r.log.Error("resolve track", "ref", ref.GetId(), "err", err)
		return Track{}, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "")
	}
	t, e := r.storedTrack(ctx, id, ref)
	if e == nil && !fetch && request && t.Pending && r.cfg.Remote != nil {
		if e = r.fetchAllowed(); e != nil {
			return Track{}, e
		}
		if e = r.remoteError(r.cfg.Remote.Playable(ctx, r.cfg.ID, t.Source)); e == nil {
			id, err = r.cfg.Remote.Admit(ctx, r.cfg.ID, ref.GetSource(), ref.GetId())
			if e = r.remoteError(err); e == nil {
				t, e = r.storedTrack(ctx, id, ref)
			}
		}
	}
	if e != nil {
		return Track{}, e
	}
	if request && r.cfg.Remote != nil {
		if e := r.remoteError(r.cfg.Remote.Playable(ctx, r.cfg.ID, t.Source)); e != nil {
			return Track{}, e
		}
	}
	return t, nil
}

func (r *Room) storedTrack(ctx context.Context, id int64, ref *kookboxv1.TrackRef) (Track, *kookboxv1.Error) {
	t, err := r.cfg.Store.Track(ctx, id)
	switch {
	case errors.Is(err, ErrGone), err == nil && t.Source != ref.GetSource():
		return Track{}, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown track")
	case err != nil:
		r.log.Error("resolve track", "id", id, "err", err)
		return Track{}, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "")
	}
	return t, nil
}

// trackID maps a public ref to a library id, including removed tracks.
func (r *Room) trackID(ctx context.Context, ref *kookboxv1.TrackRef) (int64, error) {
	if ref.GetSource() == library.Source {
		id, err := strconv.ParseInt(ref.GetId(), 10, 64)
		if err != nil || id <= 0 {
			return 0, ErrGone
		}
		return id, nil
	}
	if ref.GetSource() == "" || ref.GetId() == "" {
		return 0, ErrGone
	}
	return r.cfg.Store.TrackID(ctx, ref.GetSource(), ref.GetId())
}

func (r *Room) remoteError(err error) *kookboxv1.Error {
	var ue *UnavailableError
	switch {
	case err == nil:
		return nil
	case errors.As(err, &ue):
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, ue.Reason)
	case errors.Is(err, ErrGone):
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown track")
	}
	r.log.Error("remote track", "err", err)
	return rpcError(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "")
}

// Next skips the current track. It returns once the player has been told.
func (r *Room) Next(ctx context.Context, by string) error {
	reply := make(chan error, 1)
	if !r.mb.post(msgNext{ctx: ctx, by: by, reply: reply}) {
		return ErrClosed
	}
	select {
	case err := <-reply:
		return err
	case <-ctx.Done():
		return ctx.Err()
	}
}

// SetOutputLatency changes how far the room's speakers run behind the stream.
func (r *Room) SetOutputLatency(d time.Duration) { r.mb.post(msgLatency{d}) }

// LibraryChanged tells the room the library changed.
func (r *Room) LibraryChanged() { r.mb.post(msgLibrary{}) }

// ArtChanged tells the room that artwork was stored for some tracks.
func (r *Room) ArtChanged() { r.mb.post(msgArt{}) }

// MusicAdded tells the room new music arrived.
func (r *Room) MusicAdded(added *kookboxv1.MusicAdded) { r.mb.post(msgMusic{added}) }

func rpcError(code kookboxv1.ErrorCode, detail string) *kookboxv1.Error {
	return &kookboxv1.Error{Code: code, Detail: detail}
}

func newEpoch() string { return rand.Text() }

func (r *Room) safeHandle(ctx context.Context, m msg) (err error) {
	defer func() {
		p := recover()
		if p == nil && err == nil {
			return
		}
		if p == nil && ctx.Err() != nil {
			answer(m, rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room closed"), ErrClosed)
			err = ctx.Err()
			return
		}
		if p != nil {
			r.log.Error("room handler panicked", "panic", p, "msg", fmt.Sprintf("%T", m))
		} else {
			r.log.Error("room handler failed", "err", err, "msg", fmt.Sprintf("%T", m))
		}
		err = r.recoverFrom(ctx, m)
	}()
	if err := r.handle(ctx, m); err != nil {
		return err
	}
	r.sweepPolls()
	return nil
}

func answer(m msg, e *kookboxv1.Error, nextErr error) {
	switch m := m.(type) {
	case msgRequest:
		select {
		case m.reply <- requestReply{err: e}:
		default:
		}
	case msgNext:
		select {
		case m.reply <- nextErr:
		default:
		}
	case msgSkip:
		select {
		case m.reply <- e:
		default:
		}
	case msgVote:
		select {
		case m.reply <- voteReply{err: e}:
		default:
		}
	case errReplier:
		select {
		case m.errReply() <- e:
		default:
		}
	case msgFunc:
		close(m.reply)
	}
}

func (r *Room) recoverFrom(ctx context.Context, m msg) error {
	answer(m, rpcError(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, ""), errors.New("room: skip failed"))
	now := time.Now()
	r.panics = append(r.panics, now)
	for len(r.panics) > 0 && now.Sub(r.panics[0]) > panicWindow {
		r.panics = r.panics[1:]
	}
	if len(r.panics) >= maxPanics {
		r.log.Error("closing room: handlers keep failing")
		return ErrPanicLoop
	}
	if err := guard(func() error { return r.restore(ctx) }); err != nil {
		return fmt.Errorf("restore after failure: %w", err)
	}
	return nil
}

func (r *Room) restore(ctx context.Context) error {
	if err := r.reload(ctx); err != nil {
		return err
	}
	if r.headStarted && r.head.Track.ID == r.unsaved {
		if err := r.commit(ctx, Change{Order: withHead(r.head, r.upcoming), Drawn: []int64{r.unsaved}, Events: []PlayEvent{playedEvent(r.head)}}); err != nil {
			return err
		}
	}
	r.unsaved = 0
	if err := r.dropLeftHead(ctx); err != nil {
		return err
	}
	r.clearSkip()
	if err := r.loadControls(ctx); err != nil {
		return err
	}
	if err := r.loadQuotas(ctx); err != nil {
		return err
	}
	widen, err := r.loadEvents(ctx)
	if err != nil {
		return err
	}
	if err := r.dropLoaded(ctx); err != nil {
		return err
	}
	if err := r.reseason(ctx, widen, false); err != nil {
		return err
	}
	r.sweepPolls()
	r.resync()
	r.cued = staleCue
	if err := r.refill(ctx); err != nil {
		return err
	}
	r.recue()
	return nil
}

func guard(fn func() error) (err error) {
	defer func() {
		if p := recover(); p != nil {
			err = fmt.Errorf("panic: %v", p)
		}
	}()
	return fn()
}

func (r *Room) handle(ctx context.Context, m msg) error {
	switch m := m.(type) {
	case msgJoin:
		r.join(m.sub, m.epoch, m.lastSeq)
	case msgLeave:
		r.dropSub(m.sub)
	case msgRequest:
		return r.request(ctx, m)
	case msgNext:
		if err := m.ctx.Err(); err != nil {
			m.reply <- err
			return nil
		}
		if r.playing != "" {
			r.skipCurrent(m.by, kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_SKIPPED)
		}
		m.reply <- nil
	case msgSkip:
		return r.skip(ctx, m)
	case msgVote:
		m.reply <- r.vote(m)
	case msgPollEnd:
		return r.pollEnded(ctx, m)
	case msgTransport:
		m.reply <- r.transport(m)
	case msgVolume:
		return r.setVolume(m)
	case msgBan:
		return r.ban(ctx, m)
	case msgUnban:
		return r.unban(ctx, m)
	case msgClearDedication:
		return r.clearDedication(m)
	case msgBanExpiry:
		return r.banExpired(ctx, m)
	case msgPolicyTick:
		r.policyTick(ctx, m)
	case msgMemberChanged:
		r.memberChanged(ctx, m)
	case msgPresenceGrace:
		r.presenceGrace(m)
	case msgProfileChanged:
		r.profileChanged(m)
	case msgSetPolicy:
		m.reply <- r.setPolicy(m)
	case msgMaySaveThemes:
		m.reply <- r.still(m.by, rules.ManageRoom, savedThemesDenied)
	case msgSetTheme:
		e := r.setTheme(m)
		var err error
		if e == nil {
			r.compileEvents()
			err = r.applyEvents(ctx, resyncChanged)
		}
		m.reply <- e
		return err
	case msgSetTimeZone:
		m.reply <- r.setTimeZone(m)
		return r.applyEvents(ctx, resyncChanged)
	case msgEventTick:
		return r.eventTick(ctx, m)
	case msgPutEvent:
		return r.putEvent(ctx, m)
	case msgDeleteEvent:
		return r.deleteEvent(ctx, m)
	case msgListEvents:
		r.listEvents(m)
	case msgGetPolicies:
		r.getPolicies(m)
	case msgGetTagFilter:
		r.getTagFilter(m)
	case msgSetTagFilter:
		return r.setTagFilter(ctx, m)
	case msgTagsChanged:
		return r.tagsChanged(ctx)
	case msgPlayer:
		switch m.ev.Kind {
		case Started:
			return r.started(ctx, m.ev)
		case Ended:
			return r.ended(ctx, m.ev)
		case Failed:
			return r.failed(ctx, m.ev)
		case Stalled, Unstalled:
			if r.stall(m.ev) {
				r.progressed(m.ev)
			}
		case Paused, Resumed:
			r.streamPaused = m.ev.Kind == Paused
			r.progressed(m.ev)
		case HeldExternally, ReleasedExternally:
			r.followTransport(m.ev)
		case Seeked:
			r.progressed(m.ev)
		case VolumeReported:
			return r.followVolume(ctx, m.ev)
		}
	case msgLatency:
		if r.cfg.OutputLatency != m.d {
			r.cfg.OutputLatency = m.d
			r.resync()
		}
	case msgLibrary:
		return r.libraryChanged(ctx)
	case msgArt:
		r.refreshArt(ctx)
	case msgMusic:
		r.broadcastUnsequenced(func(ev *kookboxv1.Event) {
			ev.Body = &kookboxv1.Event_MusicAdded{MusicAdded: m.added}
		}, gateway.Subscription.MusicAdded)
	case msgGrace:
		if m.gen == r.graceGen && r.head == nil {
			if r.cued != "" && r.cued != staleCue && time.Now().Before(r.graceUntil) {
				r.armGrace(m.gen, min(r.cfg.EndGrace, time.Until(r.graceUntil)))
				break
			}
			if r.announced != "" {
				r.publishTrack()
			}
			r.clearSkip()
		}
	case msgBackoff:
		r.backoff, r.failures = false, 0
		r.recue()
	case msgFunc:
		m.fn()
		close(m.reply)
	}
	return nil
}

func (r *Room) load(ctx context.Context) error {
	if err := r.reload(ctx); err != nil {
		return err
	}
	if err := r.loadControls(ctx); err != nil {
		return err
	}
	if err := r.loadQuotas(ctx); err != nil {
		return err
	}
	widen, err := r.loadEvents(ctx)
	if err != nil {
		return err
	}
	if err := r.dropLoaded(ctx); err != nil {
		return err
	}
	if err := r.reseason(ctx, widen, false); err != nil {
		return err
	}
	if err := r.refill(ctx); err != nil {
		return err
	}
	r.recue()
	return nil
}

func (r *Room) reload(ctx context.Context) error {
	entries, gone, err := r.cfg.Store.Load(ctx, r.cfg.ID)
	if err != nil {
		return err
	}
	r.head, r.headStarted, r.headPos, r.upcoming = nil, false, nil, nil
	r.loadGone, r.pendingGaps = gone, nil
	moved := false
	if i := indexOf(entries, r.playing); i > 0 {
		e := entries[i]
		if g, ok := apart(itemPtr(e), entries, i); ok {
			g.before = entries[i+1]
			r.pendingGaps = []gap{g}
		}
		rest := without(entries, e)
		if artist, ok := rules.FrontGap(itemPtr(e), itemsOf(rest)); ok {
			r.pendingGaps = append(r.pendingGaps, gap{before: rest[0], artist: artist})
		}
		entries, moved = withHead(e, rest), true
	}
	if len(entries) > 0 {
		r.head, entries = entries[0], entries[1:]
		r.announced = r.head.key()
		if r.head.key() == r.playing {
			r.headStarted, r.headPos = true, r.playingPos
		}
	}
	r.upcoming = entries
	if moved {
		return r.commit(ctx, Change{Order: withHead(r.head, entries)})
	}
	return nil
}

func (r *Room) commit(ctx context.Context, c Change) error {
	return r.cfg.Store.Commit(ctx, r.cfg.ID, c, time.Now())
}

func (r *Room) request(ctx context.Context, m msgRequest) error {
	unavailable := rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
	by := m.entries[0].RequestedBy
	if e := r.userBanned(by); e != nil {
		m.reply <- requestReply{err: e}
		return nil
	}
	if e := r.requestAllowed(by, m); e != nil {
		m.reply <- requestReply{err: e}
		return nil
	}
	now := time.Now()
	w, e := r.quota(by, requestPermission(m), now)
	if e != nil {
		m.reply <- requestReply{err: e}
		return nil
	}
	charged := charges(by, requestPermission(m), w, now)
	bypass := r.cfg.AllowConsecutiveArtists || r.cfg.Permissions.Allows(by, rules.RequestConsecutiveArtistTracks)
	entries, e := r.unbannedTracks(m.entries)
	if e == nil {
		entries, e = r.withinLimit(m.ctx, entries)
	}
	if e != nil {
		m.reply <- requestReply{err: e}
		return nil
	}
	var admitted []Admission
	for retried := false; ; retried = true {
		if m.ctx.Err() != nil {
			m.reply <- requestReply{err: unavailable}
			return nil
		}
		p, err := r.planRequest(m.ctx, entries, m.album || bypass)
		if err == nil && len(p.added) == 0 {
			m.reply <- requestReply{err: rejection(p.rejected, m.album)}
			return nil
		}
		if err == nil {
			admitted = r.admissions(p.added)
			err = r.commit(m.ctx, Change{
				Removed: slices.Concat(p.replaced, p.trimmed), Requested: p.requested, Order: withHead(r.head, p.up), Charges: charged, Admitted: admitted,
				Events: requestedEvents(p.added),
			})
		}
		switch {
		case err != nil && m.ctx.Err() != nil:
			m.reply <- requestReply{err: unavailable}
			return nil
		case errors.Is(err, ErrGone):
			if !retried {
				if entries = r.live(m.ctx, entries); len(entries) > 0 {
					continue
				}
			}
			m.reply <- requestReply{err: rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown track")}
			return nil
		case err != nil:
			return err
		}
		return r.requestCommitted(ctx, m, p, charged, admitted)
	}
}

func requestPermission(m msgRequest) rules.Permission {
	if m.album {
		return rules.RequestAlbum
	}
	return rules.RequestTrack
}

func (r *Room) requestAllowed(by string, m msgRequest) *kookboxv1.Error {
	what := "you can't request tracks"
	if m.album {
		what = "you can't request albums"
	}
	switch {
	case !r.cfg.Permissions.Allows(by, requestPermission(m)):
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, what)
	case m.entries[0].Locked && !r.cfg.Permissions.Allows(by, rules.RequestLocked):
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "you can't lock requests")
	}
	return r.recipientAllowed(by, m.entries[0].DedicatedTo)
}

func (r *Room) recipientAllowed(by, to string) *kookboxv1.Error {
	if to == "" {
		return nil
	}
	if to == by {
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "you can't dedicate to yourself")
	}
	_, member := r.cfg.Permissions.Role(to)
	if _, banned := r.activeBan(BanTarget{UserID: to}); !member || banned || r.cfg.Permissions.Spectator(to) {
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "dedicate to someone in the room")
	}
	return nil
}

func (r *Room) admissions(added []*Entry) []Admission {
	var out []Admission
	for _, e := range added {
		if e.Track.Pending {
			out = append(out, Admission{TrackID: e.Track.ID, By: e.RequestedBy, Autoplay: !e.NonAutoplay})
		}
	}
	return out
}

func (r *Room) requestCommitted(ctx context.Context, m msgRequest, p *requestPlan, charged []Charge, admitted []Admission) error {
	for _, e := range p.added {
		e.Track.Pending = false
	}
	if r.cfg.LibraryChanged != nil && slices.ContainsFunc(admitted, func(a Admission) bool { return a.Autoplay }) {
		go r.cfg.LibraryChanged()
	}
	r.upcoming = p.up
	for _, e := range p.requested {
		r.cancelPoll(e.key())
	}
	r.sweepPolls()
	ids := make([]int64, len(p.added))
	for i, e := range p.added {
		ids[i] = e.ID
	}
	r.charged(charged)
	m.reply <- requestReply{ids: ids}
	by := p.added[0].RequestedBy
	r.publishQueue(kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UPCOMING_REPLACED_WITH_REQUEST, by, p.replacedOps.render(r.render))
	r.publishQueue(kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_REQUESTED, by,
		append(p.requestedOps.render(r.render), removeOps(p.trimmed)...))
	if err := r.refill(ctx); err != nil {
		return err
	}
	r.recue()
	return nil
}

func rejection(why rules.Rejection, album bool) *kookboxv1.Error {
	detail := "that track is already requested"
	switch {
	case album:
		detail = "every track on that album is already playing or requested"
	case why == rules.Playing:
		detail = "that track is playing now"
	}
	return rpcError(kookboxv1.ErrorCode_ERROR_CODE_CONFLICT, detail)
}

func (r *Room) live(ctx context.Context, entries []*Entry) []*Entry {
	return slices.DeleteFunc(slices.Clone(entries), func(e *Entry) bool {
		_, err := r.cfg.Store.Track(ctx, e.Track.ID)
		return errors.Is(err, ErrGone)
	})
}

func (r *Room) refill(ctx context.Context) error {
	var ops []*kookboxv1.QueueOp
	defer func() {
		r.publishQueue(kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_FILLER, "", ops)
		if r.refreshArt(ctx) && r.cfg.MissingArt != nil {
			r.cfg.MissingArt()
		}
	}()
	skip := r.unplayable(ctx)
	avoid := r.avoid
	r.avoid = nil
	for len(r.upcoming) < r.cfg.Upcoming {
		t, ok, err := r.cfg.Store.Draw(ctx, r.cfg.ID, DrawOpts{Eligible: r.cfg.Eligible, SkipSources: skip, Season: r.season(), Avoid: avoid}, time.Now())
		if err != nil || !ok {
			return err
		}
		e := &Entry{Track: t, Kind: Filler, CreatedAt: time.Now()}
		up := inserted(r.upcoming, len(r.upcoming), e)
		if err := r.commit(ctx, Change{Order: withHead(r.head, up)}); err != nil {
			if errors.Is(err, ErrGone) {
				continue
			}
			return err
		}
		r.upcoming = up
		ops = append(ops, insertOp(len(up)-1, r.render(e)))
	}
	return nil
}

func (r *Room) next() *Entry {
	switch {
	case r.head != nil && !r.headStarted:
		return r.head
	case len(r.upcoming) > 0:
		return r.upcoming[0]
	}
	return nil
}

func (r *Room) recue() {
	d := r.next()
	if r.heldEntry != r.playing && (d == nil || d.key() != r.heldEntry) {
		r.release()
	}
	if r.backoff {
		d = nil
	}
	key := ""
	if d != nil {
		key = d.key()
	}
	if key == r.cued {
		return
	}
	r.cued = key
	if d == nil {
		r.player.Cue(nil)
		return
	}
	r.player.Cue(&Item{EntryID: key, Track: d.Track})
}

func position(ev PlayerEvent) *uint64 {
	if !ev.OnStream {
		return nil
	}
	ms := uint64(max(ev.Pos.Milliseconds(), 0))
	return &ms
}

func (r *Room) started(ctx context.Context, ev PlayerEvent) error {
	if ev.EntryID == r.cued {
		r.cued = ""
	}
	r.release()
	if r.playing != ev.EntryID {
		r.clearStall(r.playing)
	}
	r.playing, r.playingPos = ev.EntryID, position(ev)
	if r.head != nil && r.head.key() == ev.EntryID {
		r.beginProgress(ev)
		if r.headStarted {
			return nil
		}
		r.unsaved = r.head.Track.ID
		if err := r.commit(ctx, Change{Order: withHead(r.head, r.upcoming), Drawn: []int64{r.head.Track.ID}, Events: []PlayEvent{playedEvent(r.head)}}); err != nil {
			return err
		}
		r.unsaved = 0
		r.headStarted, r.headPos, r.lastStarted = true, r.playingPos, r.head
		r.publishTrack()
		r.broadcastProgress()
		r.recue()
		return nil
	}
	idx := indexOf(r.upcoming, ev.EntryID)
	if idx < 0 {
		r.log.Warn("player started an entry that is no longer queued; skipping it", "entry", ev.EntryID)
		r.player.Skip(ev.EntryID)
		return nil
	}
	r.beginProgress(ev)
	e := r.upcoming[idx]
	var removed []*Entry
	if r.head != nil {
		removed = []*Entry{r.head}
	}
	r.unsaved = e.Track.ID
	events := append(r.removalEvents(r.head), playedEvent(e))
	up, ops, err := r.commitDrop(ctx, dropSpec{after: e, drop: []*Entry{e}, front: idx > 0}, func(up []*Entry) Change {
		return Change{Removed: removed, Order: withHead(e, up), Drawn: []int64{e.Track.ID}, Events: events}
	})
	if err != nil {
		return err
	}
	r.unsaved = 0
	r.head, r.headStarted, r.headPos, r.upcoming, r.lastStarted = e, true, r.playingPos, up, e
	reason, by := kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_PLAYING_CHANGED, ""
	ending := r.ending()
	if r.skipping {
		reason, by = r.skipReason, r.skipBy
		r.clearSkip()
	}
	r.sweepPolls()
	r.publishTrackEnding(ending)
	r.broadcastProgress()
	r.publishQueue(reason, by, ops.render(r.render))
	if err := r.refill(ctx); err != nil {
		return err
	}
	r.recue()
	return nil
}

func (r *Room) ended(ctx context.Context, ev PlayerEvent) error {
	takenOver := errors.Is(ev.Err, ErrTakenOver)
	if r.playing == ev.EntryID {
		r.progressed(ev)
		r.clearStall(r.playing)
		r.playing, r.playingPos = "", nil
	}
	if ev.EntryID == r.announced {
		r.endedEntry, r.endedElapsed, r.endedErr = ev.EntryID, nil, ev.Err != nil && !takenOver
		if ev.OnStream {
			ms := uint32(max(ev.Elapsed.Milliseconds(), 0))
			r.endedElapsed = &ms
		}
	}
	switch {
	case takenOver:
		r.log.Info("playback taken over outside kookbox; pausing", "entry", ev.EntryID, "via", ev.Via)
		r.yieldTransport(ev.Via)
	case ev.Err != nil:
		r.failures++
		r.log.Warn("track ended with an error", "entry", ev.EntryID, "err", ev.Err)
	default:
		r.failures = 0
	}
	if r.head == nil || r.head.key() != ev.EntryID {
		return nil
	}
	if err := r.commit(ctx, Change{Removed: []*Entry{r.head}, Order: r.upcoming, Events: r.removalEvents(r.head)}); err != nil {
		return err
	}
	r.lastHead, r.lastPos, r.endedPos, r.lastStarted = r.head, r.headPos, position(ev), r.head
	r.head, r.headStarted, r.headPos = nil, false, nil
	r.graceGen++
	r.graceUntil = time.Now().Add(r.cfg.EndGrace + r.cfg.CueGrace)
	r.armGrace(r.graceGen, r.cfg.EndGrace)
	r.checkFailures()
	if err := r.refill(ctx); err != nil {
		return err
	}
	r.recue()
	return nil
}

func (r *Room) failed(ctx context.Context, ev PlayerEvent) error {
	if ev.EntryID == r.cued {
		r.cued = ""
	}
	var e *Entry
	wasHead := r.head != nil && !r.headStarted && r.head.key() == ev.EntryID
	if wasHead {
		e = r.head
	} else if i := indexOf(r.upcoming, ev.EntryID); i >= 0 {
		e = r.upcoming[i]
	}
	if ue := offline(ev.Err); ue != nil && e != nil {
		r.hold(ue.Reason, ev)
		return nil
	}
	r.release()
	r.failures++
	r.log.Warn("track failed to start", "entry", ev.EntryID, "err", ev.Err)
	if e != nil {
		_, ops, err := r.removeEntry(ctx, e, nil)
		if err != nil {
			return err
		}
		r.sweepPolls()
		if !wasHead || len(ops) > 0 {
			r.publishQueue(kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_ERRORED, "", ops.render(r.render))
		}
		if wasHead {
			r.publishTrackRemoved(kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_ERRORED, "")
		}
		if err := r.refill(ctx); err != nil {
			return err
		}
	}
	r.checkFailures()
	r.recue()
	return nil
}

func (r *Room) hold(reason string, ev PlayerEvent) {
	if r.held != reason {
		r.log.Warn("player offline; holding the queue", "entry", ev.EntryID, "err", ev.Err)
	}
	if r.playing == "" || r.heldEntry != r.playing {
		r.heldEntry = ev.EntryID
	}
	r.setHeld(reason)
	r.backOff()
	r.recue()
}

func (r *Room) release() {
	if r.held == "" {
		return
	}
	if r.backoffTimer != nil {
		r.backoffTimer.Stop()
	}
	r.backoff, r.heldEntry = false, ""
	r.setHeld("")
}

func (r *Room) setHeld(reason string) {
	if r.held == reason {
		return
	}
	r.held = reason
	r.publish(func(ev *kookboxv1.Event) {
		ev.Body = &kookboxv1.Event_HeldChanged{HeldChanged: &kookboxv1.HeldChanged{Reason: reason}}
	})
}

func (r *Room) checkFailures() {
	if r.backoff || r.failures < r.cfg.MaxFailures {
		return
	}
	r.log.Warn("tracks keep failing; pausing playback", "failures", r.failures, "retry_in", r.cfg.FailureBackoff)
	r.backOff()
}

func (r *Room) backOff() {
	if r.backoff {
		return
	}
	r.backoff = true
	r.backoffTimer = time.AfterFunc(r.cfg.FailureBackoff, func() { r.mb.post(msgBackoff{}) })
}

func (r *Room) libraryChanged(ctx context.Context) error {
	gone, err := r.cfg.Store.Refresh(ctx, r.cfg.ID)
	if err != nil {
		return err
	}
	isGone := make(map[int64]bool, len(gone))
	for _, id := range gone {
		isGone[id] = true
	}
	unplayable := r.unplayableFiller(ctx)
	refreshed := r.refreshTracks(ctx)
	drops, err := r.dropUnstarted(ctx, func(e *Entry) bool { return isGone[e.ID] || unplayable(e) })
	if err != nil {
		return err
	}
	var ops []*kookboxv1.QueueOp
	for _, e := range withHead(r.head, r.upcoming) {
		if refreshed[e] {
			ops = append(ops, updateOp(r.render(e)))
		}
	}
	ops = append(ops, drops...)
	r.publishQueue(kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UNSPECIFIED, "", ops)
	if err := r.refill(ctx); err != nil {
		return err
	}
	if e := r.entry(r.heldEntry); r.held != "" && e != nil && offline(r.playable(ctx, e.Track.Source)) == nil {
		r.release()
	}
	r.recue()
	return nil
}

func (r *Room) dropUnstarted(ctx context.Context, drop func(*Entry) bool) ([]*kookboxv1.QueueOp, error) {
	var queued []*Entry
	for _, e := range r.upcoming {
		if drop(e) {
			queued = append(queued, e)
		}
	}
	head, removed := r.head, queued
	var lead *Entry
	if head != nil && !r.headStarted && drop(head) {
		removed = append(slices.Clone(queued), head)
		lead, head = head, nil
	}
	headGone := lead != nil
	if len(removed) == 0 && len(r.pendingGaps) == 0 {
		return nil, nil
	}
	up, ops, err := r.commitDrop(ctx, dropSpec{after: r.boundary(head), lead: lead, drop: queued}, func(up []*Entry) Change {
		return Change{Removed: removed, Order: withHead(head, up)}
	})
	if err != nil {
		return nil, err
	}
	r.head, r.upcoming = head, up
	r.sweepPolls()
	if headGone {
		r.publishTrack()
	}
	return ops.render(r.render), nil
}

func (r *Room) unplayableFiller(ctx context.Context) func(*Entry) bool {
	skip := slices.DeleteFunc(r.unplayable(ctx), func(src string) bool {
		err := r.playable(ctx, src)
		return err == nil || offline(err) != nil
	})
	return func(e *Entry) bool { return e.Kind == Filler && slices.Contains(skip, e.Track.Source) }
}

// dropLoaded drops entries a load found gone, banned or unplayable; separators it draws need the season loaded.
func (r *Room) dropLoaded(ctx context.Context) error {
	gone, now, unplayable := r.loadGone, time.Now(), r.unplayableFiller(ctx)
	r.loadGone = nil
	ops, err := r.dropUnstarted(ctx, func(e *Entry) bool {
		b, banned := r.bans[BanTarget{TrackID: e.Track.ID}]
		return slices.Contains(gone, e.ID) || (banned && b.Active(now)) || unplayable(e)
	})
	r.publishQueue(kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UNSPECIFIED, "", ops)
	return err
}

func (r *Room) playable(ctx context.Context, src string) error {
	if r.cfg.Remote == nil {
		return nil
	}
	return r.cfg.Remote.Playable(ctx, r.cfg.ID, src)
}

func (r *Room) unplayable(ctx context.Context) []string {
	if r.cfg.Remote == nil {
		return nil
	}
	return r.cfg.Remote.Unplayable(ctx, r.cfg.ID)
}

func (r *Room) refreshTracks(ctx context.Context) map[*Entry]bool {
	refreshed := map[*Entry]bool{}
	for _, e := range withHead(r.head, r.upcoming) {
		t, err := r.cfg.Store.Track(ctx, e.Track.ID)
		if err != nil {
			continue
		}
		if e == r.head && r.headStarted && t.Duration == 0 {
			t.Duration = e.Track.Duration
		}
		if t == e.Track {
			continue
		}
		old := e.Track
		old.ArtID, old.ArtRev = t.ArtID, t.ArtRev
		e.Track = t
		refreshed[e] = true
		// Re-cueing the head could race its Started event.
		if old != t && e != r.head && e.key() == r.cued {
			r.cued = staleCue
		}
	}
	return refreshed
}

func (r *Room) armGrace(gen int, d time.Duration) {
	time.AfterFunc(d, func() { r.mb.post(msgGrace{gen}) })
}

// refreshArt publishes artwork stored since remote entries were queued and reports whether any still lack it.
func (r *Room) refreshArt(ctx context.Context) (missing bool) {
	var ops []*kookboxv1.QueueOp
	for _, e := range withHead(r.head, r.upcoming) {
		if e.Track.ArtID != "" || e.Track.Source == library.Source {
			continue
		}
		t, err := r.cfg.Store.Track(ctx, e.Track.ID)
		switch {
		case err != nil:
			continue
		case t.ArtID == "":
			missing = true
			continue
		}
		e.Track.ArtID = t.ArtID
		ops = append(ops, updateOp(r.render(e)))
	}
	r.publishQueue(kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UNSPECIFIED, "", ops)
	return missing
}

func (r *Room) clearSkip() {
	r.skipping, r.skipBy, r.skipEntry, r.skipReason = false, "", "", kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_UNSPECIFIED
}

func (r *Room) do(fn func()) bool {
	reply := make(chan struct{})
	if !r.mb.post(msgFunc{fn: fn, reply: reply}) {
		return false
	}
	<-reply
	return true
}
