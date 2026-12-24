package main

import (
	"encoding/binary"
	"os/exec"
	"reflect"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/mixer"
	"github.com/jpmarr/kookbox/internal/room"
)

func TestParseCaptures(t *testing.T) {
	got, err := parseCaptures(" main=avfoundation::BlackHole 2ch ;\nden = dshow:audio=CABLE Output (VB-Audio)\nlab=alsa:hw:Loopback,1;")
	if err != nil {
		t.Fatal(err)
	}
	want := roomCaptures{
		"main": {format: "avfoundation", device: ":BlackHole 2ch"},
		"den":  {format: "dshow", device: "audio=CABLE Output (VB-Audio)"},
		"lab":  {format: "alsa", device: "hw:Loopback,1"},
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("got %+v", got)
	}
	if got, err := parseCaptures(""); err != nil || len(got) != 0 {
		t.Fatalf("empty: %v %v", got, err)
	}
	for _, bad := range []string{"main", "main=pulse", "main=pulse:", "=pulse:x", "main=:x", "a=pulse:x;a=pulse:y"} {
		if _, err := parseCaptures(bad); err == nil {
			t.Errorf("%q: want an error", bad)
		}
	}
}

func TestCaptureReachesTheRoomStream(t *testing.T) {
	ffmpeg, err := exec.LookPath("ffmpeg")
	if err != nil {
		t.Skip("ffmpeg not on PATH")
	}
	captures := roomCaptures{"r": {format: "lavfi", device: "sine=f=1000"}}
	factory := mixerPlayers(t.Context(), discard(), mixer.NewStreams(), nil, ffmpeg, 0, nil, captures, nil)
	p, stop, err := factory("r", func(room.PlayerEvent) {})
	if err != nil {
		t.Fatal(err)
	}
	defer stop()
	plain, stopPlain, err := factory("other", func(room.PlayerEvent) {})
	if err != nil {
		t.Fatal(err)
	}
	defer stopPlain()
	if _, ok := plain.(liveStream); ok {
		t.Fatal("a room without a capture got a live stream side")
	}
	live := p.(*liveMixerPlayer)
	blocks, cancel := live.m.SubscribePCM()
	defer cancel()
	live.Live(true)
	deadline := time.After(5 * time.Second)
	for {
		select {
		case b := <-blocks:
			for i := 0; i+1 < len(b.Data); i += 2 {
				if int16(binary.LittleEndian.Uint16(b.Data[i:])) > 1000 {
					return
				}
			}
		case <-deadline:
			t.Fatal("no captured audio on the room stream")
		}
	}
}
