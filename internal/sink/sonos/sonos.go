// Package sonos plays a room on a Sonos speaker, which fetches the room stream itself (docs/spikes/sonos-upnp.md).
package sonos

import (
	"context"
	"log/slog"
	"strings"
	"time"

	"github.com/jpmarr/kookbox/internal/sink"
)

const (
	pollEvery = 5 * time.Second
	stopLimit = 2 * time.Second

	// DefaultLatency is how far a Sonos Move was heard to run behind the room stream.
	DefaultLatency = 4 * time.Second
)

// Sink keeps a speaker, or the group it is in, on the room stream until someone picks something else on it.
type Sink struct {
	speaker player
	title   string
	url     func(context.Context) (string, error)
	log     *slog.Logger
	poll    time.Duration
	reclaim chan struct{}

	held  bool
	heard bool
	away  bool
	said  string
}

var _ sink.Sink = (*Sink)(nil)

// New returns a sink for the speaker at addr (ip:port). streamURL gives the room stream's current plain-http URL.
func New(addr, title string, streamURL func(context.Context) (string, error), log *slog.Logger) *Sink {
	return &Sink{speaker: player(addr), title: title, url: streamURL, log: log.With("speaker", addr), poll: pollEvery,
		reclaim: make(chan struct{}, 1)}
}

// Name implements sink.Sink.
func (s *Sink) Name() string { return "sonos " + string(s.speaker) }

// Reclaim takes the speaker back from whatever it is playing.
func (s *Sink) Reclaim() {
	select {
	case s.reclaim <- struct{}{}:
	default:
	}
}

// Run implements sink.Sink. It leaves the room's PCM alone.
func (s *Sink) Run(ctx context.Context, _ sink.Subscribe) error {
	t := time.NewTicker(s.poll)
	defer t.Stop()
	claim := false
	for {
		if err := s.tick(ctx, claim); err == nil {
			claim = false
		} else if ctx.Err() == nil {
			s.heard = false
			s.say(slog.LevelWarn, "sonos: speaker not responding as expected; retrying", "err", err)
		}
		select {
		case <-ctx.Done():
			s.release(context.WithoutCancel(ctx))
			return nil
		case <-s.reclaim:
			claim = true
		case <-t.C:
		}
	}
}

func (s *Sink) tick(ctx context.Context, claim bool) error {
	want, err := s.url(ctx)
	if err != nil {
		return err
	}
	lead, err := s.speaker.coordinator(ctx)
	if err != nil {
		return err
	}
	state, uri, err := lead.status(ctx)
	if err != nil {
		return err
	}
	active := state == "PLAYING" || state == "TRANSITIONING"
	ours, current := sameStream(uri, want)
	switch {
	case current && active:
		s.held, s.away, s.heard = true, false, state == "PLAYING"
		s.say(slog.LevelInfo, "sonos: playing the room")
		return nil
	case claim:
	case s.away:
		return nil
	case ours && (state == "PAUSED_PLAYBACK" || current && s.heard):
		// Pausing a radio stream on the speaker reports STOPPED, as a lost stream does.
		s.standDown("paused on the speaker")
		return nil
	case current:
		if lead.play(ctx) == nil {
			return nil
		}
	case active && uri == "", strings.HasPrefix(uri, "x-rincon:"):
		// Changing source, or joining a group the group list does not show yet.
		return nil
	case !ours && uri != "" && (s.held || active):
		s.standDown("playing something else")
		return nil
	}
	if err := lead.load(ctx, want, s.title); err != nil {
		return err
	}
	s.held, s.away, s.heard = true, false, false
	return nil
}

func (s *Sink) standDown(why string) {
	s.away = true
	s.say(slog.LevelInfo, "sonos: left alone until the room is paused and played again", "why", why)
}

func (s *Sink) release(ctx context.Context) {
	ctx, cancel := context.WithTimeout(ctx, stopLimit)
	defer cancel()
	want, err := s.url(ctx)
	if err != nil {
		return
	}
	lead, err := s.speaker.coordinator(ctx)
	if err != nil {
		return
	}
	if _, uri, err := lead.status(ctx); err != nil {
		return
	} else if ours, _ := sameStream(uri, want); ours {
		_ = lead.stop(ctx)
	}
}

func (s *Sink) say(level slog.Level, msg string, args ...any) {
	if msg == s.said {
		return
	}
	s.said = msg
	s.log.Log(context.Background(), level, msg, args...)
}

// sameStream reports whether the speaker's URI is this room's stream, and whether it is exactly want.
// Speakers report x-rincon-mp3radio://http://host/… for the x-rincon-mp3radio://host/… they were given.
func sameStream(uri, want string) (ours, current bool) {
	rest, ok := strings.CutPrefix(uri, radioScheme)
	if !ok {
		return false, false
	}
	rest, want = strings.TrimPrefix(rest, "http://"), strings.TrimPrefix(want, "http://")
	return streamPath(rest) == streamPath(want), rest == want
}

func streamPath(hostAndPath string) string {
	_, path, _ := strings.Cut(hostAndPath, "/")
	path, _, _ = strings.Cut(path, "?")
	return path
}
