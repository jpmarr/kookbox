package main

import (
	"fmt"
	"io"
	"net"
	"path/filepath"
	"reflect"
	"runtime"
	"strings"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/mixer"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/sink"
)

func TestParseSinks(t *testing.T) {
	snap := func(addr, control, stream string) sinkSpec {
		return sinkSpec{kind: "snapcast", addr: addr, control: control, stream: stream}
	}
	for in, want := range map[string]roomSinks{
		"":                           {},
		" ; ":                        {},
		"main=snapcast://snapserver": {"main": {snap("snapserver:4953", "snapserver:1705", "kookbox")}},
		"main=snapcast://127.0.0.1:5000?control=off&stream=lounge": {"main": {snap("127.0.0.1:5000", "", "lounge")}},
		"main=snapcast://[::1]?control=Ctl.LAN":                    {"main": {snap("[::1]:4953", "ctl.lan:1705", "kookbox")}},
		"main=snapcast://a:1?control=b:2;party=snapcast://a:3 party=soundcard:": {
			"main":  {snap("a:1", "b:2", "kookbox")},
			"party": {snap("a:3", "a:1705", "kookbox"), {kind: "soundcard"}},
		},
	} {
		got, err := parseSinks(in)
		if err != nil || !reflect.DeepEqual(got, want) {
			t.Errorf("parseSinks(%q) = %+v, %v; want %+v", in, got, err, want)
		}
	}
}

func TestParseSinksErrors(t *testing.T) {
	for in, wantErr := range map[string]string{
		"main":                                   "want <room>=<sink>",
		"=soundcard:":                            "want <room>=<sink>",
		"main=":                                  "want <room>=<sink>",
		"main=http://snapserver":                 "want snapcast://",
		"main=snapcast://":                       "want snapcast://",
		"main=snapcast://h/path":                 "want snapcast://",
		"main=snapcast://u@h":                    "want snapcast://",
		"main=snapcast://h?volume=3":             "unknown option",
		"main=snapcast://h?stream=":              "empty stream name",
		"main=snapcast://h:":                     "bad address",
		"main=snapcast://h:65536":                "bad address",
		"main=snapcast://h:0":                    "bad address",
		"main=snapcast://h?control=h:x":          "bad address",
		"main=snapcast://h?stream=100%Hits":      "invalid URL escape",
		"main=snapcast://H a=snapcast://h:04953": "rooms main and a both use",
		"main=snapcast://127.0.0.1 a=snapcast://[::ffff:127.0.0.1]": "rooms main and a both use",
		"main=snapcast://h a=snapcast://h:4953":                     "rooms main and a both use",
		"main=soundcard: b=soundcard:":                              "both use soundcard",
	} {
		_, err := parseSinks(in)
		if err == nil || !strings.Contains(err.Error(), wantErr) {
			t.Errorf("parseSinks(%q) = %v, want %q", in, err, wantErr)
		}
	}
	var many []string
	for i := range mixer.MaxPCMSubscribers + 1 {
		many = append(many, fmt.Sprintf("main=snapcast://h:%d", 5000+i))
	}
	if _, err := parseSinks(strings.Join(many, ";")); err == nil || !strings.Contains(err.Error(), "at most") {
		t.Errorf("too many sinks: %v", err)
	}
	if runtime.GOOS == "linux" {
		if _, err := parseSinks("main=soundcard: b=soundcard:default"); err == nil {
			t.Error("default and empty ALSA devices treated as different outputs")
		}
	}
	if runtime.GOOS == "darwin" {
		if _, err := parseSinks("main=soundcard:hw:1"); err == nil {
			t.Error("non-numeric AudioToolbox device accepted")
		}
	}
	if runtime.GOOS == "windows" {
		if _, err := parseSinks("main=soundcard:Speakers"); err == nil || !strings.Contains(err.Error(), "SDL_AUDIO_DEVICE_NAME") {
			t.Errorf("windows device: %v", err)
		}
	}
}

func TestSinksFromEnvNeedsFFplayOnWindows(t *testing.T) {
	if runtime.GOOS != "windows" {
		t.Skip("ffplay plays the sound card only on Windows")
	}
	t.Setenv("KOOKBOX_SINKS", "main=soundcard:")
	t.Setenv("KOOKBOX_FFPLAY", filepath.Join(t.TempDir(), "missing.exe"))
	if _, err := sinksFromEnv(); err == nil || !strings.Contains(err.Error(), "ffplay") {
		t.Fatalf("sinksFromEnv = %v", err)
	}
}

func TestSinksFromEnv(t *testing.T) {
	t.Setenv("KOOKBOX_SINKS", "main=gopher://x")
	if _, err := sinksFromEnv(); err == nil || !strings.HasPrefix(err.Error(), "KOOKBOX_SINKS: ") {
		t.Fatalf("sinksFromEnv = %v", err)
	}
	if _, _, err := startRooms(t.Context(), discard(), nil, mixer.NewStreams(), listenerAccess{}, nil, nil, nil); err == nil {
		t.Fatal("bad sinks: want startRooms error")
	}
}

func TestSinkSpecBuild(t *testing.T) {
	s := sinkSpec{kind: "snapcast", addr: "a:1", control: "a:2", stream: "x"}.build("ffmpeg", discard())
	if sc, ok := s.(*sink.Snapcast); !ok || sc.Addr != "a:1" || sc.Control != "a:2" || sc.Stream != "x" {
		t.Fatalf("snapcast build = %#v", s)
	}
	s = sinkSpec{kind: "soundcard", device: "1"}.build("/bin/ffmpeg", discard())
	if sc, ok := s.(*sink.SoundCard); !ok || sc.FFmpeg != "/bin/ffmpeg" || sc.Device != "1" {
		t.Fatalf("soundcard build = %#v", s)
	}
}

func TestRoomPlayerFeedsSinks(t *testing.T) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = ln.Close() }()
	got := make(chan int, 1)
	go func() {
		c, err := ln.Accept()
		if err != nil {
			return
		}
		defer func() { _ = c.Close() }()
		n, _ := io.ReadFull(c, make([]byte, 10*mixer.BlockFrames*4))
		got <- n
	}()

	sinks, err := parseSinks("r=snapcast://" + ln.Addr().String() + "?control=off")
	if err != nil {
		t.Fatal(err)
	}
	factory := mixerPlayers(t.Context(), discard(), mixer.NewStreams(), nil, filepath.Join(t.TempDir(), "no-ffmpeg"), 0, sinks, nil)
	_, stop, err := factory("r", func(room.PlayerEvent) {})
	if err != nil {
		t.Fatal(err)
	}
	select {
	case n := <-got:
		if n != 10*mixer.BlockFrames*4 {
			t.Fatalf("snapserver got %d bytes", n)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("the room's mixer did not feed its snapcast sink")
	}
	stop()
}
