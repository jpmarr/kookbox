package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"maps"
	"os"
	"time"

	"github.com/jpmarr/kookbox/internal/mixer"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/sink"
	"github.com/jpmarr/kookbox/internal/sink/sonos"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/local"
	"github.com/jpmarr/kookbox/internal/source/spotify"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/theme"
)

// roomAccess supplies each room's permissions and users' display names and avatars.
type roomAccess interface {
	ForRoom(roomID int64) rules.Permissions
	Name(userID string) string
	Avatar(userID string) string
}

var roomPacks = theme.BuiltinPacks

func startRooms(ctx context.Context, logger *slog.Logger, st *store.Store, streams *mixer.Streams, access roomAccess, onBan func(roomID int64, userID string), cat *catalog, spot *spotifyService, sp *speakers) (reg *room.Registry, stop func(), err error) {
	crossfade, err := crossfadeFromEnv()
	if err != nil {
		return nil, nil, err
	}
	sinks, err := sinksFromEnv()
	if err != nil {
		return nil, nil, err
	}
	if (sp == nil || sp.stream == nil) && sinks.has("sonos") {
		return nil, nil, errors.New("KOOKBOX_SINKS: sonos needs an address the speaker can reach; set KOOKBOX_LAN_IP or KOOKBOX_LAN_URL")
	}
	captures, err := capturesFromEnv()
	if err != nil {
		return nil, nil, err
	}
	if cat == nil {
		cat = newCatalog(st, logger, local.New(st, ""), nil, spot)
	}
	ffmpeg := lookBinary(logger, "KOOKBOX_FFMPEG", "ffmpeg")
	if sp != nil {
		if err := sp.load(ctx, sinks); err != nil {
			return nil, nil, err
		}
		sp.noStream = ffmpeg == ""
	}
	ctx, cancel := context.WithCancel(ctx)
	players := room.TimerPlayers
	if ffmpeg != "" {
		set := newSourceSet(st, append([]source.MusicSource{local.New(st, ffmpeg)}, cat.Remote()...)...)
		players = mixerPlayers(ctx, logger, streams, set.open, ffmpeg, crossfade, sinks, captures, sp)
	} else {
		logger.Warn("ffmpeg not found on PATH (set KOOKBOX_FFMPEG to its path): rooms advance on a timer with no audio stream or sinks")
		if len(sinks) > 0 {
			logger.Warn("KOOKBOX_SINKS ignored: sinks need ffmpeg")
		}
		if len(captures) > 0 {
			logger.Warn("KOOKBOX_CAPTURE ignored: capture inputs need ffmpeg")
		}
	}
	cfg := room.RegistryConfig{Rooms: st, Store: room.NewSQLStore(st).WithSourcesFunc(cat.Configured), Players: players, Logger: logger,
		PermissionsFor: access.ForRoom, Names: access.Name, Avatars: access.Avatar, UserBanned: onBan, Remote: cat,
		Packs: roomPacks(), NoAudioStream: ffmpeg == ""}
	if ffmpeg != "" {
		cfg.OutputLatency = sinks.latency
		if sp != nil {
			cfg.OutputLatency = sp.latency
		}
	}
	if cat.art != nil {
		cfg.MissingArt = cat.art.wake
	}
	if spot != nil {
		cfg.Players = segmentPlayers(players, spot, spot.env.handover)
		cfg.CueGrace = spot.env.handover + spotify.DefaultStartTimeout
	}
	reg = room.NewRegistry(cfg)
	if sp != nil {
		sp.setLatency = reg.SetOutputLatency
	}
	stop = func() {
		cancel()
		reg.Wait()
	}
	if err := reg.Start(ctx); err != nil {
		stop()
		return nil, nil, err
	}
	warnUnknownRooms(ctx, logger, st, "KOOKBOX_SINKS", maps.Keys(sinks))
	warnUnknownRooms(ctx, logger, st, "KOOKBOX_CAPTURE", maps.Keys(captures))
	return reg, stop, nil
}

func crossfadeFromEnv() (time.Duration, error) {
	v := os.Getenv("KOOKBOX_CROSSFADE")
	if v == "" {
		return 0, nil
	}
	d, err := time.ParseDuration(v)
	if err != nil || d < 0 || d > mixer.MaxCrossfade {
		return 0, fmt.Errorf("KOOKBOX_CROSSFADE: want a duration from 0s to %v, got %q", mixer.MaxCrossfade, v)
	}
	return d, nil
}

type openFunc func(ctx context.Context, t room.Track, offset time.Duration) (io.ReadCloser, error)

func mixerPlayers(ctx context.Context, logger *slog.Logger, streams *mixer.Streams, open openFunc, ffmpeg string, crossfade time.Duration, sinks roomSinks, captures roomCaptures, sp *speakers) room.PlayerFactory {
	return func(slug string, emit func(room.PlayerEvent)) (room.Player, func(), error) {
		log := logger.With("room", slug)
		var outputs []sink.Sink
		var stream streamURL
		if sp != nil {
			stream = sp.stream
		}
		onVolume := func(v int) { emit(room.PlayerEvent{Kind: room.VolumeReported, Volume: v, Via: "sonos"}) }
		for _, spec := range sinks[slug] {
			out := spec.build(slug, ffmpeg, stream, log)
			if k, ok := out.(*sonos.Sink); ok {
				k.OnVolume = onVolume
			}
			outputs = append(outputs, out)
		}
		speaker, detachSpeaker := &roomSpeaker{}, func() {}
		ctx, cancel := context.WithCancel(ctx)
		if sp != nil && sp.stream != nil {
			speaker, detachSpeaker = sp.attach(ctx, slug, onVolume, log)
		}
		m := mixer.New(mixer.Config{
			Crossfade:   crossfade,
			Encoder:     mixer.FFmpegEncoder(ffmpeg),
			FullEncoder: mixer.FFmpegEncoder(ffmpeg),
			Logger:      log,
			OnEvent: func(e mixer.Event) {
				if e.Kind == mixer.Resumed {
					reclaimSinks(outputs)
					speaker.reclaim()
				}
				forwardMixerEvent(e, emit)
			},
		})
		streams.Add(slug, m)
		done := make(chan struct{})
		go func() {
			defer close(done)
			_ = m.Run(ctx)
		}()
		stopSinks := startSinks(ctx, outputs, m.SubscribePCM, log)
		stop := func() {
			stopSinks()
			detachSpeaker()
			streams.Remove(slug)
			cancel()
			<-done
		}
		p := &mixerPlayer{m: m, open: open, setSpeakers: func(v int) {
			setSinkVolumes(outputs, v)
			speaker.setVolume(v)
		}}
		if c, ok := captures[slug]; ok {
			return &liveMixerPlayer{mixerPlayer: p, input: c.item(ffmpeg)}, stop, nil
		}
		return p, stop, nil
	}
}

func forwardMixerEvent(e mixer.Event, emit func(room.PlayerEvent)) {
	ev := room.PlayerEvent{EntryID: e.ItemID, Pos: e.StreamPos.Duration(), Elapsed: e.Elapsed.Duration(), OnStream: true, Err: e.Err, At: e.At}
	switch e.Kind {
	case mixer.Started:
		ev.Kind = room.Started
	case mixer.Ended:
		ev.Kind = room.Ended
	case mixer.Failed:
		ev.Kind = room.Failed
	case mixer.Stalled:
		ev.Kind = room.Stalled
	case mixer.Unstalled:
		ev.Kind = room.Unstalled
	case mixer.Paused:
		ev.Kind = room.Paused
	case mixer.Resumed:
		ev.Kind = room.Resumed
	default:
		return
	}
	emit(ev)
}

type mixerPlayer struct {
	m           *mixer.Mixer
	open        openFunc
	setSpeakers func(volume int)
	loaded      bool
}

func (p *mixerPlayer) Cue(it *room.Item) {
	if it == nil {
		p.m.Cue(nil)
		return
	}
	track := it.Track
	p.m.Cue(&mixer.Item{ID: it.EntryID, Open: func(ctx context.Context, offset time.Duration) (io.ReadCloser, error) {
		return p.open(ctx, track, offset)
	}})
}

func (p *mixerPlayer) Skip(entryID string) { p.m.SkipItem(entryID) }

func (p *mixerPlayer) Pause() { p.m.Pause() }

func (p *mixerPlayer) Resume() { p.m.Resume() }

// SetVolume implements room.Player. The first call is the room's saved level, which must not override a speaker's own.
func (p *mixerPlayer) SetVolume(v int) {
	p.m.SetVolume(v)
	if p.loaded && p.setSpeakers != nil {
		p.setSpeakers(v)
	}
	p.loaded = true
}

type liveMixerPlayer struct {
	*mixerPlayer
	input *mixer.Item
}

func (p *liveMixerPlayer) Live(on bool) {
	if on {
		p.m.SetInput(p.input)
	} else {
		p.m.SetInput(nil)
	}
}

func (p *liveMixerPlayer) Position() time.Duration { return p.m.Position().Duration() }
