package main

import (
	"context"
	"fmt"
	"iter"
	"log/slog"
	"net"
	"net/netip"
	"net/url"
	"os"
	"os/exec"
	"runtime"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/mixer"
	"github.com/jpmarr/kookbox/internal/sink"
	"github.com/jpmarr/kookbox/internal/sink/sonos"
	"github.com/jpmarr/kookbox/internal/store"
)

const (
	snapcastPort        = "4953"
	snapcastControlPort = "1705"
	sonosPort           = "1400"
	maxSonosLatency     = 30 * time.Second
)

type sinkSpec struct {
	kind    string
	addr    string
	control string
	stream  string
	device  string
	ffplay  string
	latency time.Duration
}

type roomSinks map[string][]sinkSpec

// streamURL returns the plain-http address of a room's stream, key included, for a speaker on the LAN.
type streamURL func(ctx context.Context, slug string) (string, error)

// latency is how far behind the stream the room is heard, when every one of its outputs is a speaker that lags.
func (r roomSinks) latency(slug string) time.Duration {
	var most time.Duration
	for _, s := range r[slug] {
		if s.kind != "sonos" {
			return 0
		}
		most = max(most, s.latency)
	}
	return most
}

func (r roomSinks) has(kind string) bool {
	for _, specs := range r {
		if slices.ContainsFunc(specs, func(s sinkSpec) bool { return s.kind == kind }) {
			return true
		}
	}
	return false
}

func sinksFromEnv() (roomSinks, error) {
	s, err := parseSinks(os.Getenv("KOOKBOX_SINKS"))
	if err != nil {
		return nil, fmt.Errorf("KOOKBOX_SINKS: %w", err)
	}
	for _, specs := range s {
		for i, spec := range specs {
			if spec.kind != "soundcard" {
				continue
			}
			if prog, _, _ := sink.Player(runtime.GOOS, spec.device); prog != "ffplay" {
				continue
			}
			if specs[i].ffplay, err = exec.LookPath(envOr("KOOKBOX_FFPLAY", "ffplay")); err != nil {
				return nil, fmt.Errorf("KOOKBOX_SINKS: soundcard needs ffplay on PATH (or KOOKBOX_FFPLAY): %w", err)
			}
		}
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
	if s.kind != "soundcard" {
		return s.kind + " " + s.addr
	}
	_, args, _ := sink.Player(runtime.GOOS, s.device)
	return "soundcard " + strings.Join(args, " ")
}

func parseSink(raw string) (sinkSpec, error) {
	if device, ok := strings.CutPrefix(raw, "soundcard:"); ok {
		if _, _, err := sink.Player(runtime.GOOS, device); err != nil {
			return sinkSpec{}, err
		}
		return sinkSpec{kind: "soundcard", device: device}, nil
	}
	if rest, ok := strings.CutPrefix(raw, "sonos:"); ok {
		return parseSonos(rest)
	}
	u, err := url.Parse(raw)
	if err != nil || u.Scheme != "snapcast" || u.Hostname() == "" || u.User != nil || (u.Path != "" && u.Path != "/") {
		return sinkSpec{}, fmt.Errorf("want snapcast://host[:port][?control=host:port|off&stream=name] soundcard:[device] or sonos:<ip>[?latency=4s], got %q", raw)
	}
	query, qerr := url.ParseQuery(u.RawQuery)
	if qerr != nil {
		return sinkSpec{}, fmt.Errorf("%q: %w", raw, qerr)
	}
	spec := sinkSpec{kind: "snapcast", stream: "kookbox"}
	if spec.addr, err = hostPort(u.Host, snapcastPort); err != nil {
		return sinkSpec{}, fmt.Errorf("%q: %w", raw, err)
	}
	control := u.Hostname()
	for k, vs := range query {
		val := vs[len(vs)-1]
		switch k {
		case "control":
			control = val
		case "stream":
			if val == "" {
				return sinkSpec{}, fmt.Errorf("%q: empty stream name", raw)
			}
			spec.stream = val
		default:
			return sinkSpec{}, fmt.Errorf("%q: unknown option %q", raw, k)
		}
	}
	if control != "off" {
		if spec.control, err = hostPort(control, snapcastControlPort); err != nil {
			return sinkSpec{}, fmt.Errorf("%q: %w", raw, err)
		}
	}
	return spec, nil
}

func parseSonos(raw string) (sinkSpec, error) {
	host, query, _ := strings.Cut(raw, "?")
	addr, err := hostPort(host, sonosPort)
	if err != nil {
		return sinkSpec{}, fmt.Errorf("sonos: %w", err)
	}
	if ap, err := netip.ParseAddrPort(addr); err != nil || !ap.Addr().Is4() {
		return sinkSpec{}, fmt.Errorf("sonos: want the speaker's IPv4 address, got %q", host)
	}
	spec := sinkSpec{kind: "sonos", addr: addr, latency: sonos.DefaultLatency}
	opts, err := url.ParseQuery(query)
	if err != nil {
		return sinkSpec{}, fmt.Errorf("sonos %q: %w", raw, err)
	}
	for k, vs := range opts {
		if k != "latency" {
			return sinkSpec{}, fmt.Errorf("sonos %q: unknown option %q", raw, k)
		}
		if spec.latency, err = time.ParseDuration(vs[len(vs)-1]); err != nil || spec.latency < 0 || spec.latency > maxSonosLatency {
			return sinkSpec{}, fmt.Errorf("sonos %q: want a latency from 0s to %v", raw, maxSonosLatency)
		}
	}
	return spec, nil
}

func hostPort(hp, defaultPort string) (string, error) {
	host, port, err := net.SplitHostPort(hp)
	if err != nil {
		host, port = strings.Trim(hp, "[]"), defaultPort
	}
	n, perr := strconv.Atoi(port)
	if host == "" || perr != nil || n < 1 || n > 65535 {
		return "", fmt.Errorf("bad address %q", hp)
	}
	if ip, err := netip.ParseAddr(host); err == nil {
		host = ip.Unmap().String()
	}
	return net.JoinHostPort(strings.ToLower(host), strconv.Itoa(n)), nil
}

func (s sinkSpec) build(slug, ffmpeg string, stream streamURL, log *slog.Logger) sink.Sink {
	switch s.kind {
	case "soundcard":
		return &sink.SoundCard{FFmpeg: ffmpeg, FFplay: s.ffplay, Device: s.device, Log: log}
	case "sonos":
		return sonos.New(s.addr, sinkTitle, func(ctx context.Context) (string, error) { return stream(ctx, slug) }, log)
	}
	return &sink.Snapcast{Addr: s.addr, Control: s.control, Stream: s.stream, Log: log}
}

func startSinks(ctx context.Context, sinks []sink.Sink, subscribe sink.Subscribe, log *slog.Logger) (stop func()) {
	ctx, cancel := context.WithCancel(ctx)
	var wg sync.WaitGroup
	for _, s := range sinks {
		wg.Go(func() { sink.Supervise(ctx, s, subscribe, log) })
	}
	return func() {
		cancel()
		wg.Wait()
	}
}

func reclaimSinks(sinks []sink.Sink) {
	for _, s := range sinks {
		if r, ok := s.(interface{ Reclaim() }); ok {
			r.Reclaim()
		}
	}
}

func setSinkVolumes(sinks []sink.Sink, v int) {
	for _, s := range sinks {
		if k, ok := s.(*sonos.Sink); ok {
			k.SetVolume(v)
		}
	}
}

func warnUnknownRooms(ctx context.Context, logger *slog.Logger, st *store.Store, env string, slugs iter.Seq[string]) {
	named := slices.Collect(slugs)
	if len(named) == 0 {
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
	for _, slug := range named {
		if !known[slug] {
			logger.Warn(env+" names a room that does not exist", "room", slug)
		}
	}
}
