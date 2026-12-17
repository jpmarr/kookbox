package main

import (
	"context"
	"fmt"
	"log/slog"
	"net"
	"net/url"
	"os"
	"runtime"
	"strconv"
	"strings"
	"sync"

	"github.com/jpmarr/kookbox/internal/mixer"
	"github.com/jpmarr/kookbox/internal/sink"
	"github.com/jpmarr/kookbox/internal/store"
)

const (
	snapcastPort        = "4953"
	snapcastControlPort = "1705"
)

type sinkSpec struct {
	kind    string
	addr    string
	control string
	stream  string
	device  string
}

type roomSinks map[string][]sinkSpec

func sinksFromEnv() (roomSinks, error) {
	s, err := parseSinks(os.Getenv("KOOKBOX_SINKS"))
	if err != nil {
		return nil, fmt.Errorf("KOOKBOX_SINKS: %w", err)
	}
	return s, nil
}

func parseSinks(v string) (roomSinks, error) {
	out := roomSinks{}
	seen := map[string]string{}
	for entry := range strings.FieldsFuncSeq(v, func(r rune) bool { return r == ';' || r == ' ' || r == '\t' || r == '\n' }) {
		slug, uri, ok := strings.Cut(entry, "=")
		if !ok || slug == "" || uri == "" {
			return nil, fmt.Errorf("want <room>=<sink>, got %q", entry)
		}
		spec, err := parseSink(uri)
		if err != nil {
			return nil, fmt.Errorf("room %s: %w", slug, err)
		}
		key := spec.output()
		if prev, dup := seen[key]; dup {
			return nil, fmt.Errorf("rooms %s and %s both use %s; each needs its own output", prev, slug, key)
		}
		seen[key] = slug
		out[slug] = append(out[slug], spec)
		if len(out[slug]) > mixer.MaxPCMSubscribers {
			return nil, fmt.Errorf("room %s: at most %d sinks", slug, mixer.MaxPCMSubscribers)
		}
	}
	return out, nil
}

func (s sinkSpec) output() string {
	if s.kind == "snapcast" {
		return "snapcast " + s.addr
	}
	args, _ := sink.OutputArgs(runtime.GOOS, s.device)
	return "soundcard " + strings.Join(args, " ")
}

func parseSink(raw string) (sinkSpec, error) {
	if device, ok := strings.CutPrefix(raw, "soundcard:"); ok {
		if _, err := sink.OutputArgs(runtime.GOOS, device); err != nil {
			return sinkSpec{}, err
		}
		return sinkSpec{kind: "soundcard", device: device}, nil
	}
	u, err := url.Parse(raw)
	if err != nil || u.Scheme != "snapcast" || u.Hostname() == "" || u.User != nil || (u.Path != "" && u.Path != "/") {
		return sinkSpec{}, fmt.Errorf("want snapcast://host[:port][?control=host:port|off&stream=name] or soundcard:[device], got %q", raw)
	}
	spec := sinkSpec{kind: "snapcast", addr: withPort(u.Host, snapcastPort), stream: "kookbox"}
	spec.control = net.JoinHostPort(u.Hostname(), snapcastControlPort)
	for k, vs := range u.Query() {
		val := vs[len(vs)-1]
		switch k {
		case "control":
			spec.control = ""
			if val != "off" {
				spec.control = withPort(val, snapcastControlPort)
			}
		case "stream":
			if val == "" {
				return sinkSpec{}, fmt.Errorf("%q: empty stream name", raw)
			}
			spec.stream = val
		default:
			return sinkSpec{}, fmt.Errorf("%q: unknown option %q", raw, k)
		}
	}
	for _, hp := range []string{spec.addr, spec.control} {
		if hp == "" {
			continue
		}
		h, p, err := net.SplitHostPort(hp)
		if n, perr := strconv.Atoi(p); err != nil || h == "" || perr != nil || n < 1 || n > 65535 {
			return sinkSpec{}, fmt.Errorf("%q: bad address %q", raw, hp)
		}
	}
	return spec, nil
}

func withPort(hostport, port string) string {
	if _, _, err := net.SplitHostPort(hostport); err == nil {
		return hostport
	}
	return net.JoinHostPort(strings.Trim(hostport, "[]"), port)
}

func (s sinkSpec) build(ffmpeg string, log *slog.Logger) sink.Sink {
	if s.kind == "soundcard" {
		return &sink.SoundCard{FFmpeg: ffmpeg, Device: s.device, Log: log}
	}
	return &sink.Snapcast{Addr: s.addr, Control: s.control, Stream: s.stream, Log: log}
}

func startSinks(ctx context.Context, specs []sinkSpec, ffmpeg string, subscribe sink.Subscribe, log *slog.Logger) (stop func()) {
	ctx, cancel := context.WithCancel(ctx)
	var wg sync.WaitGroup
	for _, spec := range specs {
		s := spec.build(ffmpeg, log)
		wg.Go(func() { sink.Supervise(ctx, s, subscribe, log) })
	}
	return func() {
		cancel()
		wg.Wait()
	}
}

func warnUnknownSinkRooms(ctx context.Context, logger *slog.Logger, st *store.Store, sinks roomSinks) {
	if len(sinks) == 0 {
		return
	}
	rooms, err := st.ListRooms(ctx)
	if err != nil {
		return
	}
	known := map[string]bool{}
	for _, r := range rooms {
		known[r.Slug] = true
	}
	for slug := range sinks {
		if !known[slug] {
			logger.Warn("KOOKBOX_SINKS names a room that does not exist", "room", slug)
		}
	}
}
