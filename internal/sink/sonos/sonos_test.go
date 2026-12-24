package sonos

import (
	"context"
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"slices"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"
)

const roomURL = "http://10.0.0.2:8080/rooms/main/stream.mp3?k=one"

// zonePlayer is a fake speaker; lead, if set, is the player coordinating its group.
type zonePlayer struct {
	*httptest.Server
	lead *zonePlayer

	mu       sync.Mutex
	state    string
	uri      string
	didl     string
	calls    []string
	failPlay bool
	fault    int
	down     bool
	volume   int
	noVolume bool
	volumes  []string
}

func newZonePlayer(t *testing.T, state, uri string) *zonePlayer {
	t.Helper()
	z := &zonePlayer{state: state, uri: uri}
	z.Server = httptest.NewServer(z)
	t.Cleanup(z.Close)
	return z
}

func (z *zonePlayer) addr() string { return strings.TrimPrefix(z.URL, "http://") }

func (z *zonePlayer) set(state, uri string) {
	z.mu.Lock()
	defer z.mu.Unlock()
	z.state, z.uri = state, uri
}

func (z *zonePlayer) take() []string {
	z.mu.Lock()
	defer z.mu.Unlock()
	c := z.calls
	z.calls = nil
	return c
}

func (z *zonePlayer) topology() string {
	lead := z
	if z.lead != nil {
		lead = z.lead
	}
	member := func(id string, p *zonePlayer) string {
		return fmt.Sprintf(`<ZoneGroupMember UUID="%s" Location="%s/xml/device_description.xml"/>`, id, p.URL)
	}
	members := member("LEAD", lead)
	if lead != z {
		members = member("ME", z) + members
	}
	return `<ZoneGroupState><ZoneGroups>` +
		`<ZoneGroup Coordinator="X"><ZoneGroupMember UUID="X" Location="http://10.9.9.9:1400/x"/></ZoneGroup>` +
		`<ZoneGroup Coordinator="LEAD">` + members + `</ZoneGroup></ZoneGroups></ZoneGroupState>`
}

func (z *zonePlayer) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	_, action, _ := strings.Cut(strings.Trim(r.Header.Get("SOAPACTION"), `"`), "#")
	raw, _ := io.ReadAll(r.Body)
	args, err := parseResponse(raw)
	z.mu.Lock()
	defer z.mu.Unlock()
	if err != nil || z.down {
		http.Error(w, "no", http.StatusServiceUnavailable)
		return
	}
	fields := ""
	switch action {
	case "GetZoneGroupState":
		fields = "<ZoneGroupState>" + escape(z.topology()) + "</ZoneGroupState>"
	case "GetTransportInfo":
		fields = "<CurrentTransportState>" + z.state + "</CurrentTransportState>"
	case "GetPositionInfo":
		fields = "<TrackURI>" + escape(z.uri) + "</TrackURI>"
	case "GetGroupVolume", "SnapshotGroupVolume", "SetGroupVolume":
		if z.noVolume || r.URL.Path != "/MediaRenderer/GroupRenderingControl/Control" || args["InstanceID"] != "0" {
			http.Error(w, "no", http.StatusInternalServerError)
			return
		}
		switch action {
		case "GetGroupVolume":
			fields = fmt.Sprintf("<CurrentVolume>%d</CurrentVolume>", z.volume)
		case "SnapshotGroupVolume":
			z.volumes = append(z.volumes, "snapshot")
		default:
			z.volumes = append(z.volumes, args["DesiredVolume"])
			z.volume, _ = strconv.Atoi(args["DesiredVolume"])
		}
	default:
		z.calls = append(z.calls, action)
		if z.fault != 0 || action == "Play" && z.failPlay {
			z.failPlay = false
			w.WriteHeader(http.StatusInternalServerError)
			_, _ = fmt.Fprintf(w, `<s:Envelope xmlns:s="x"><s:Body><s:Fault><detail><UPnPError><errorCode>%d</errorCode></UPnPError></detail></s:Fault></s:Body></s:Envelope>`, max(z.fault, 701))
			return
		}
		switch action {
		case "SetAVTransportURI":
			z.uri = strings.Replace(args["CurrentURI"], radioScheme, radioScheme+"http://", 1)
			z.didl, z.state = args["CurrentURIMetaData"], "STOPPED"
		case "Play":
			z.state = "PLAYING"
		case "Stop":
			z.state = "STOPPED"
		}
	}
	_, _ = fmt.Fprintf(w, `<s:Envelope xmlns:s="x"><s:Body><u:%sResponse xmlns:u="y">%s</u:%sResponse></s:Body></s:Envelope>`, action, fields, action)
}

type harness struct {
	*Sink
	t   *testing.T
	url string
}

func newHarness(t *testing.T, z *zonePlayer) *harness {
	h := &harness{t: t, url: roomURL}
	h.Sink = New(z.addr(), "Kook & box", func(context.Context) (string, error) { return h.url, nil }, slog.New(slog.DiscardHandler))
	return h
}

func (h *harness) step(claim bool, z *zonePlayer, want ...string) {
	h.t.Helper()
	if err := h.tick(h.t.Context(), claim); err != nil {
		h.t.Fatalf("tick: %v", err)
	}
	if got := z.take(); !slices.Equal(got, want) {
		h.t.Fatalf("speaker was sent %v, want %v", got, want)
	}
}

func TestPlaysOnAnIdleSpeakerAndLeavesItPlaying(t *testing.T) {
	for _, uri := range []string{"", "x-sonosapi-stream:radio2"} {
		z := newZonePlayer(t, "STOPPED", uri)
		h := newHarness(t, z)
		h.step(false, z, "SetAVTransportURI", "Play")
		if z.uri != "x-rincon-mp3radio://"+roomURL {
			t.Fatalf("speaker loaded %q", z.uri)
		}
		if err := xml.Unmarshal([]byte(z.didl), new(struct{})); err != nil || !strings.Contains(z.didl, "Kook &amp; box") {
			t.Fatalf("metadata %q: %v", z.didl, err)
		}
		h.step(false, z)
		z.set("TRANSITIONING", z.uri)
		h.step(false, z)
	}
}

func TestStandsDownUntilReclaimed(t *testing.T) {
	ours := radioScheme + roomURL
	for name, tc := range map[string]struct {
		played     bool
		state, uri string
	}{
		"busy at start":       {false, "PLAYING", "x-sonosapi-stream:radio2"},
		"another source":      {true, "PLAYING", "hls-radio://x"},
		"another idle source": {true, "STOPPED", "hls-radio://x"},
		"paused on speaker":   {true, "PAUSED_PLAYBACK", ours},
		"stopped on speaker":  {true, "STOPPED", ours},
	} {
		t.Run(name, func(t *testing.T) {
			z := newZonePlayer(t, "STOPPED", "")
			h := newHarness(t, z)
			if tc.played {
				h.step(false, z, "SetAVTransportURI", "Play")
				h.step(false, z)
			}
			z.set(tc.state, tc.uri)
			h.step(false, z)
			z.set("STOPPED", tc.uri)
			h.step(false, z)
			z.set(tc.state, tc.uri)
			h.step(true, z, "SetAVTransportURI", "Play")
			h.step(false, z)
		})
	}
}

func TestRestartsAStreamThatDidNotStart(t *testing.T) {
	z := newZonePlayer(t, "STOPPED", "")
	h := newHarness(t, z)
	h.step(false, z, "SetAVTransportURI", "Play")
	z.set("STOPPED", z.uri)
	h.step(false, z, "Play")
	z.set("STOPPED", z.uri)
	z.failPlay = true
	h.step(false, z, "Play", "SetAVTransportURI", "Play")
	z.set("STOPPED", "")
	h.step(false, z, "SetAVTransportURI", "Play")
}

func TestWaitsWhileTheSourceIsUnknown(t *testing.T) {
	for state, uri := range map[string]string{"TRANSITIONING": "", "PLAYING": "x-rincon:LEAD"} {
		z := newZonePlayer(t, "STOPPED", "")
		h := newHarness(t, z)
		h.step(false, z, "SetAVTransportURI", "Play")
		z.set(state, uri)
		h.step(false, z)
		z.set("STOPPED", "")
		h.step(false, z, "SetAVTransportURI", "Play")
	}
}

func TestReissuesWhenTheKeyOrAddressChanges(t *testing.T) {
	z := newZonePlayer(t, "STOPPED", "")
	h := newHarness(t, z)
	h.step(false, z, "SetAVTransportURI", "Play")
	for _, u := range []string{strings.Replace(roomURL, "one", "two", 1), strings.Replace(roomURL, "10.0.0.2", "10.0.0.3", 1)} {
		h.url = u
		h.step(false, z, "SetAVTransportURI", "Play")
		h.step(false, z)
	}
}

func TestCommandsGoToTheGroupCoordinator(t *testing.T) {
	lead := newZonePlayer(t, "STOPPED", "")
	member := newZonePlayer(t, "PLAYING", "x-rincon:LEAD")
	member.lead = lead
	h := newHarness(t, member)
	h.step(false, lead, "SetAVTransportURI", "Play")
	if got := member.take(); len(got) != 0 {
		t.Fatalf("group member was sent %v", got)
	}
}

func TestReportsUPnPFaults(t *testing.T) {
	z := newZonePlayer(t, "STOPPED", "")
	z.fault = 714
	var fault *UPnPError
	if err := newHarness(t, z).tick(t.Context(), false); !errors.As(err, &fault) || fault.Code != 714 {
		t.Fatalf("tick = %v, want UPnP 714", err)
	}
	if got := z.take(); !slices.Equal(got, []string{"SetAVTransportURI"}) {
		t.Fatalf("speaker was sent %v after a refused stream", got)
	}
}

func TestFindCoordinatorErrors(t *testing.T) {
	for _, topology := range []string{"", "<ZoneGroups/>", "<ZoneGroups><broken",
		`<ZoneGroup Coordinator="GONE"><ZoneGroupMember UUID="ME" Location="http://1.2.3.4:1400/x"/></ZoneGroup>`} {
		groups, err := parseTopology(topology)
		if err != nil {
			continue
		}
		if c, err := findCoordinator(groups, "1.2.3.4:1400"); err == nil {
			t.Errorf("findCoordinator(%q) = %q", topology, c)
		}
	}
}

func (z *zonePlayer) waitFor(t *testing.T, state string) {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for {
		z.mu.Lock()
		got := z.state
		z.mu.Unlock()
		if got == state {
			return
		}
		if time.Now().After(deadline) {
			t.Fatalf("speaker is %s, want %s", got, state)
		}
		time.Sleep(time.Millisecond)
	}
}

func TestRestartsAfterAnOutage(t *testing.T) {
	z := newZonePlayer(t, "STOPPED", "")
	h := newHarness(t, z)
	h.poll = 5 * time.Millisecond
	ctx, cancel := context.WithCancel(t.Context())
	done := make(chan struct{})
	go func() {
		defer close(done)
		_ = h.Run(ctx, nil)
	}()
	defer func() {
		cancel()
		<-done
	}()
	z.waitFor(t, "PLAYING")
	time.Sleep(30 * time.Millisecond)
	z.mu.Lock()
	z.down, z.state = true, "STOPPED"
	z.mu.Unlock()
	time.Sleep(30 * time.Millisecond)
	z.mu.Lock()
	z.down = false
	z.mu.Unlock()
	z.waitFor(t, "PLAYING")
}

func TestRun(t *testing.T) {
	z := newZonePlayer(t, "PLAYING", "x-sonosapi-stream:radio2")
	h := newHarness(t, z)
	h.poll = 5 * time.Millisecond
	run := func() (stop func()) {
		ctx, cancel := context.WithCancel(t.Context())
		done := make(chan error, 1)
		go func() { done <- h.Run(ctx, nil) }()
		return func() {
			cancel()
			if err := <-done; err != nil {
				t.Fatal(err)
			}
		}
	}

	stop := run()
	time.Sleep(30 * time.Millisecond)
	stop()
	if got := z.take(); len(got) != 0 {
		t.Fatalf("a busy speaker was sent %v", got)
	}

	z.down = true
	stop = run()
	h.Reclaim()
	time.Sleep(30 * time.Millisecond)
	z.mu.Lock()
	z.down, z.state = false, "PAUSED_PLAYBACK"
	z.mu.Unlock()
	z.waitFor(t, "PLAYING")
	stop()
	z.waitFor(t, "STOPPED")
}

func (z *zonePlayer) setVolume(v int) {
	z.mu.Lock()
	defer z.mu.Unlock()
	z.volume = v
}

func (z *zonePlayer) wantVolumes(t *testing.T, want ...string) {
	t.Helper()
	z.mu.Lock()
	defer z.mu.Unlock()
	if !slices.Equal(z.volumes, want) {
		t.Fatalf("speaker was sent volumes %v, want %v", z.volumes, want)
	}
	z.volumes = nil
}

func newVolumeHarness(t *testing.T, z *zonePlayer) (h *harness, reports func() []int) {
	h = newHarness(t, z)
	var got []int
	h.OnVolume = func(v int) { got = append(got, v) }
	return h, func() []int {
		out := got
		got = nil
		return out
	}
}

func TestTakesOnTheSpeakersVolume(t *testing.T) {
	z := newZonePlayer(t, "STOPPED", "")
	z.volume = 20
	h, reports := newVolumeHarness(t, z)
	h.SetVolume(90)
	h.step(false, z, "SetAVTransportURI", "Play")
	if got := reports(); !slices.Equal(got, []int{20}) || len(h.volume) != 0 {
		t.Fatalf("reported %v with %d waiting, want 20 alone", got, len(h.volume))
	}
	h.applyVolume(t.Context(), 20)
	z.wantVolumes(t)

	h.applyVolume(t.Context(), 30)
	h.applyVolume(t.Context(), 0)
	h.applyVolume(t.Context(), 30)
	z.wantVolumes(t, "snapshot", "30", "0", "30")

	for _, tc := range []struct{ speaker, room int }{{29, 30}, {31, 30}, {50, 50}, {31, 31}, {0, 0}} {
		z.setVolume(tc.speaker)
		h.step(false, z)
		if got := reports(); !slices.Equal(got, []int{tc.room}) {
			t.Fatalf("speaker at %d reported %v, want %d", tc.speaker, got, tc.room)
		}
	}

	z.setVolume(0)
	h.step(false, z)
	h.applyVolume(t.Context(), 10)
	z.wantVolumes(t, "10")
}

func TestLeavesTheVolumeOfAnotherSourceAlone(t *testing.T) {
	z := newZonePlayer(t, "STOPPED", "")
	z.volume = 20
	h, reports := newVolumeHarness(t, z)
	h.step(false, z, "SetAVTransportURI", "Play")
	reports()
	h.applyVolume(t.Context(), 25)
	z.wantVolumes(t, "snapshot", "25")
	z.set("PLAYING", "x-sonosapi-stream:radio2")
	h.applyVolume(t.Context(), 60)
	h.step(false, z)
	h.applyVolume(t.Context(), 70)
	z.wantVolumes(t)
	if got := reports(); len(got) != 0 {
		t.Fatalf("reported %v", got)
	}
	z.setVolume(15)
	h.step(true, z, "SetAVTransportURI", "Play")
	z.wantVolumes(t)
	if got := reports(); !slices.Equal(got, []int{15}) {
		t.Fatalf("reported %v, want 15", got)
	}
}

func TestVolumeFaultsDoNotDisturbTheStream(t *testing.T) {
	z := newZonePlayer(t, "STOPPED", "")
	z.volume = 20
	h, reports := newVolumeHarness(t, z)
	h.step(false, z, "SetAVTransportURI", "Play")
	reports()
	broken := func(b bool) {
		z.mu.Lock()
		defer z.mu.Unlock()
		z.noVolume = b
	}
	broken(true)
	h.step(false, z)
	broken(false)
	h.applyVolume(t.Context(), 40)
	z.wantVolumes(t, "snapshot", "40")

	broken(true)
	h.applyVolume(t.Context(), 50)
	broken(false)
	h.step(false, z)
	if got := reports(); !slices.Equal(got, []int{40}) {
		t.Fatalf("reported %v, want the speaker's 40", got)
	}
}

func TestSetsTheCoordinatorsVolumeWithoutWaitingForThePoll(t *testing.T) {
	lead := newZonePlayer(t, "STOPPED", "")
	lead.volume = 20
	member := newZonePlayer(t, "PLAYING", "x-rincon:LEAD")
	member.lead = lead
	h := newHarness(t, member)
	h.poll = time.Hour
	adopted := make(chan int, 1)
	h.OnVolume = func(v int) { adopted <- v }
	ctx, cancel := context.WithCancel(t.Context())
	done := make(chan struct{})
	go func() {
		defer close(done)
		_ = h.Run(ctx, nil)
	}()
	defer func() {
		cancel()
		<-done
	}()
	<-adopted
	for v := 21; v <= 60; v++ {
		h.SetVolume(v)
	}
	deadline := time.Now().Add(5 * time.Second)
	for {
		lead.mu.Lock()
		got := lead.volume
		lead.mu.Unlock()
		if got == 60 {
			break
		}
		if time.Now().After(deadline) {
			t.Fatalf("volume %d, want 60", got)
		}
		time.Sleep(time.Millisecond)
	}
	member.wantVolumes(t)
}
