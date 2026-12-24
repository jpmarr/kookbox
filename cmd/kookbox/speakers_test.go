package main

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/mixer"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/sink/sonos"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type fakeSonos struct {
	mu       sync.Mutex
	speakers map[string]*fakeSpeaker
}

type fakeSpeaker struct {
	addr, state, uri string
	volume           string
}

func (f *fakeSonos) add(t *testing.T, uuid, state, uri string) {
	t.Helper()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { f.serve(w, r, uuid) }))
	t.Cleanup(srv.Close)
	f.mu.Lock()
	defer f.mu.Unlock()
	f.speakers[uuid] = &fakeSpeaker{strings.TrimPrefix(srv.URL, "http://"), state, uri, "20"}
}

func (f *fakeSonos) addrs() (out []string) {
	f.mu.Lock()
	defer f.mu.Unlock()
	for _, s := range f.speakers {
		out = append(out, s.addr)
	}
	return out
}

func (f *fakeSonos) set(uuid, state, uri string) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.speakers[uuid].state, f.speakers[uuid].uri = state, uri
}

func (f *fakeSonos) serve(w http.ResponseWriter, r *http.Request, uuid string) {
	raw, _ := io.ReadAll(r.Body)
	_, action, _ := strings.Cut(strings.Trim(r.Header.Get("SOAPACTION"), `"`), "#")
	f.mu.Lock()
	defer f.mu.Unlock()
	me, out := f.speakers[uuid], ""
	switch action {
	case "GetZoneGroupState":
		for id, s := range f.speakers {
			out += fmt.Sprintf(`<ZoneGroup Coordinator="%[1]s"><ZoneGroupMember UUID="%[1]s" ZoneName="%[1]s" Location="http://%[2]s/x"/></ZoneGroup>`, id, s.addr)
		}
		out = "<ZoneGroupState><![CDATA[<ZoneGroups>" + out + "</ZoneGroups>]]></ZoneGroupState>"
	case "GetTransportInfo":
		out = "<CurrentTransportState>" + me.state + "</CurrentTransportState>"
	case "GetPositionInfo":
		out = "<TrackURI>" + me.uri + "</TrackURI>"
	case "SetAVTransportURI":
		_, rest, _ := strings.Cut(string(raw), "<CurrentURI>")
		me.uri, _, _ = strings.Cut(rest, "</CurrentURI>")
	case "GetGroupVolume":
		out = "<CurrentVolume>" + me.volume + "</CurrentVolume>"
	case "SetGroupVolume":
		_, rest, _ := strings.Cut(string(raw), "<DesiredVolume>")
		me.volume, _, _ = strings.Cut(rest, "</DesiredVolume>")
	case "Play":
		me.state = "PLAYING"
	case "Stop":
		me.state = "STOPPED"
	}
	_, _ = fmt.Fprintf(w, `<s:Envelope xmlns:s="x"><s:Body><R>%s</R></s:Body></s:Envelope>`, out)
}

type speakerHarness struct {
	*speakers
	t       *testing.T
	sonos   *fakeSonos
	latency map[string]time.Duration
}

func newSpeakerHarness(t *testing.T, env roomSinks) *speakerHarness {
	t.Helper()
	st, _ := testAuth(t, false)
	h := &speakerHarness{t: t, sonos: &fakeSonos{speakers: map[string]*fakeSpeaker{}}, latency: map[string]time.Duration{}}
	rooms := map[string]int64{}
	for slug, name := range map[string]string{"main": "Main", "garage": "Garage"} {
		row, err := st.CreateRoom(t.Context(), db.CreateRoomParams{Slug: slug, Name: name, CreatedAt: 1})
		if err != nil {
			t.Fatal(err)
		}
		rooms[slug] = row.ID
	}
	h.speakers = &speakers{auth: headerAuth{rooms: rooms}, st: st, log: discard(), candidates: h.sonos.addrs,
		stream: func(_ context.Context, slug string) (string, error) {
			return "http://10.0.0.2/rooms/" + slug + "/stream.mp3", nil
		},
		setLatency: func(slug string, d time.Duration) { h.latency[slug] = d }}
	h.reload(env)
	return h
}

func (h *speakerHarness) reload(env roomSinks) {
	h.t.Helper()
	if err := h.load(h.t.Context(), env); err != nil {
		h.t.Fatal(err)
	}
}

func (h *speakerHarness) call(method, user, room, body string) (int, roomSpeakerJSON) {
	h.t.Helper()
	req := httptest.NewRequest(method, "/api/rooms/"+room+"/speaker", strings.NewReader(body))
	req.Header.Set("X-User", user)
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	h.handler().ServeHTTP(w, req)
	var out roomSpeakerJSON
	if w.Body.Len() > 0 {
		_ = json.Unmarshal(w.Body.Bytes(), &out)
	}
	return w.Code, out
}

func (h *speakerHarness) get(room string) roomSpeakerJSON {
	h.t.Helper()
	code, out := h.call(http.MethodGet, "owner", room, "")
	if code != http.StatusOK {
		h.t.Fatalf("GET = %d", code)
	}
	return out
}

func (h *speakerHarness) pick(room, uuid string, want int) {
	h.t.Helper()
	if code, _ := h.call(http.MethodPut, "owner", room, `{"uuid":"`+uuid+`"}`); code != want {
		h.t.Fatalf("pick %q for %s = %d, want %d", uuid, room, code, want)
	}
}

func (h *speakerHarness) speaker(room, uuid string) speakerJSON {
	h.t.Helper()
	for _, s := range h.get(room).Speakers {
		if s.UUID == uuid {
			return s
		}
	}
	h.t.Fatalf("%s is not listed", uuid)
	return speakerJSON{}
}

func (h *speakerHarness) waitFor(uuid, state, uri string) {
	h.t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for {
		h.sonos.mu.Lock()
		s := *h.sonos.speakers[uuid]
		h.sonos.mu.Unlock()
		if s.state == state && strings.Contains(s.uri, uri) {
			return
		}
		if time.Now().After(deadline) {
			h.t.Fatalf("%s is %+v, want %s %s", uuid, s, state, uri)
		}
		time.Sleep(5 * time.Millisecond)
	}
}

func TestChooseSpeakerWhileTheRoomRuns(t *testing.T) {
	h := newSpeakerHarness(t, nil)
	h.sonos.add(t, "Kitchen", "PLAYING", "x-sonosapi-stream:radio2")
	h.sonos.add(t, "Dining", "STOPPED", "")
	_, detach := h.attach(t.Context(), "main", nil, discard())
	defer func() { detach() }()

	if s := h.speaker("main", "Kitchen"); s.State != "busy" || s.Chosen {
		t.Fatalf("kitchen = %+v", s)
	}
	h.pick("main", "Kitchen", http.StatusNoContent)
	h.waitFor("Kitchen", "PLAYING", "/rooms/main/")
	if s := h.speaker("main", "Kitchen"); s.State != "playing" || !s.Chosen || h.latency["main"] != sonos.DefaultLatency {
		t.Fatalf("kitchen = %+v, latency %v", s, h.latency)
	}
	if s := h.speaker("garage", "Kitchen"); s.Room != "Main" {
		t.Fatalf("garage sees %+v", s)
	}
	h.pick("garage", "Kitchen", http.StatusConflict)

	h.pick("main", "Dining", http.StatusNoContent)
	h.waitFor("Dining", "PLAYING", "/rooms/main/")
	h.waitFor("Kitchen", "STOPPED", "")

	h.sonos.set("Dining", "PLAYING", "x-sonosapi-stream:radio2")
	h.pick("main", "Dining", http.StatusNoContent)
	h.waitFor("Dining", "PLAYING", "/rooms/main/")

	h.pick("main", "", http.StatusNoContent)
	h.waitFor("Dining", "STOPPED", "")
	if h.latency["main"] != 0 {
		t.Fatalf("latency %v with no speaker", h.latency["main"])
	}
	h.pick("main", "Shed", http.StatusConflict)
}

func TestRestartKeepsTheSpeakerButNeverInterrupts(t *testing.T) {
	h := newSpeakerHarness(t, nil)
	h.sonos.add(t, "Kitchen", "STOPPED", "")
	h.get("main")
	h.pick("main", "Kitchen", http.StatusNoContent)
	h.reload(nil)
	if h.speakers.latency("main") != sonos.DefaultLatency {
		t.Fatal("the choice was not saved")
	}
	_, detach := h.attach(t.Context(), "main", nil, discard())
	h.waitFor("Kitchen", "PLAYING", "/rooms/main/")
	detach()
	h.waitFor("Kitchen", "STOPPED", "")

	h.sonos.set("Kitchen", "PLAYING", "x-sonosapi-stream:radio2")
	_, detach = h.attach(t.Context(), "main", nil, discard())
	defer detach()
	time.Sleep(100 * time.Millisecond)
	h.waitFor("Kitchen", "PLAYING", "radio2")
}

func TestSpeakerFromEnvWins(t *testing.T) {
	h := newSpeakerHarness(t, nil)
	h.sonos.add(t, "Kitchen", "STOPPED", "")
	h.sonos.add(t, "Dining", "STOPPED", "")
	h.reload(roomSinks{"main": {{kind: "sonos", addr: h.sonos.speakers["Kitchen"].addr, latency: time.Second}}})
	if got := h.get("main"); !got.Fixed || got.Missing != "" || !h.speaker("main", "Kitchen").Chosen {
		t.Fatalf("main = %+v", got)
	}
	h.pick("main", "Dining", http.StatusConflict)
	h.pick("garage", "Kitchen", http.StatusConflict)
	if d := h.speakers.latency("main"); d != time.Second {
		t.Fatalf("latency %v", d)
	}
}

func TestSpeakerNextToAnInstantOutputHasNoLatency(t *testing.T) {
	h := newSpeakerHarness(t, roomSinks{"main": {{kind: "soundcard"}}})
	h.sonos.add(t, "Kitchen", "STOPPED", "")
	h.get("main")
	h.pick("main", "Kitchen", http.StatusNoContent)
	if d := h.latency["main"]; d != 0 {
		t.Fatalf("latency %v", d)
	}
}

func TestSpeakersAccessAndProblems(t *testing.T) {
	h := newSpeakerHarness(t, nil)
	for _, m := range []string{http.MethodGet, http.MethodPut} {
		if code, _ := h.call(m, "guest", "main", "{}"); code != http.StatusForbidden {
			t.Errorf("%s as a guest = %d", m, code)
		}
		if code, _ := h.call(m, "owner", "attic", "{}"); code != http.StatusNotFound {
			t.Errorf("%s for an unknown room = %d", m, code)
		}
	}
	if got := h.get("main"); !strings.Contains(got.Problem, "KOOKBOX_LAN_IP") {
		t.Errorf("no address: %+v", got)
	}
	h.noStream = true
	if got := h.get("main"); !strings.Contains(got.Problem, "ffmpeg") {
		t.Errorf("no ffmpeg: %+v", got)
	}
}

func TestMissingSpeakerIsNamed(t *testing.T) {
	h := newSpeakerHarness(t, nil)
	h.sonos.add(t, "Kitchen", "STOPPED", "")
	h.sonos.add(t, "Dining", "STOPPED", "")
	h.get("main")
	h.pick("main", "Kitchen", http.StatusNoContent)
	h.sonos.mu.Lock()
	delete(h.sonos.speakers, "Kitchen")
	h.sonos.mu.Unlock()
	h.known, h.looked = nil, false
	if got := h.get("main"); got.Missing != "Kitchen" || len(got.Speakers) != 1 {
		t.Fatalf("main = %+v", got)
	}
}

func TestSpeakerOverriddenByEnvIsFree(t *testing.T) {
	h := newSpeakerHarness(t, nil)
	h.sonos.add(t, "Kitchen", "STOPPED", "")
	h.sonos.add(t, "Dining", "STOPPED", "")
	h.get("main")
	h.pick("main", "Kitchen", http.StatusNoContent)

	h.reload(roomSinks{"main": {{kind: "sonos", addr: h.sonos.speakers["Dining"].addr}}})
	h.get("garage")
	h.pick("garage", "Kitchen", http.StatusNoContent)

	h.reload(roomSinks{"main": {{kind: "sonos", addr: h.sonos.speakers["Kitchen"].addr}}})
	if d := h.speakers.latency("garage"); d != 0 || h.speaker("garage", "Kitchen").Room != "Main" {
		t.Fatalf("garage has latency %v and %+v", d, h.get("garage"))
	}
}

func TestFixedSpeakerOnAnotherNetworkIsFound(t *testing.T) {
	h := newSpeakerHarness(t, nil)
	h.sonos.add(t, "Kitchen", "STOPPED", "")
	h.candidates = func() []string { return nil }
	h.reload(roomSinks{"main": {{kind: "sonos", addr: h.sonos.speakers["Kitchen"].addr}}})
	if !h.speaker("main", "Kitchen").Chosen {
		t.Fatal("not found at its configured address")
	}
}

func TestTakingBackAGroupKeepsTheChosenSpeaker(t *testing.T) {
	h := newSpeakerHarness(t, nil)
	h.sonos.add(t, "Kitchen", "STOPPED", "")
	h.get("main")
	h.pick("main", "Kitchen", http.StatusNoContent)
	kitchen := h.known[0].Members[0]
	h.known = []sonos.Group{{UUID: "Dining", Addr: "10.0.0.9:1400", Names: []string{"Dining", "Kitchen"},
		Members: []sonos.Member{{UUID: "Dining", Addr: "10.0.0.9:1400"}, kitchen}}}
	h.pick("main", "Dining", http.StatusNoContent)
	if got := h.chosen["main"]; got.Uuid != "Kitchen" || got.Addr != kitchen.Addr {
		t.Fatalf("saved %+v", got)
	}
}

func TestSearchesTheNetworkOnlyWhenAsked(t *testing.T) {
	h := newSpeakerHarness(t, nil)
	scans := 0
	h.candidates = func() []string { scans++; return []string{"127.0.0.1:1"} }
	h.get("main")
	first := scans
	h.get("main")
	if after := scans - first; after != 1 {
		t.Fatalf("a refresh asked for candidates %d times, want only the problem check", after)
	}
}

func TestSpeakerCandidatesStayOnPrivateNetworks(t *testing.T) {
	at := func(s string) func() (netip.Addr, bool) {
		return func() (netip.Addr, bool) { return netip.MustParseAddr(s), true }
	}
	for want, opts := range map[int][]options{
		254: {{lanIP: at("192.168.1.20")}, {lanURL: "http://10.0.0.5:8080"}},
		0:   {{lanIP: at("8.8.8.8")}, {lanURL: "http://8.8.8.8"}, {lanURL: "http://kookbox.lan"}, {}},
	} {
		for _, o := range opts {
			if got := len(o.speakerCandidates()); got != want {
				t.Errorf("%q: %d candidates, want %d", o.lanURL, got, want)
			}
		}
	}
}

func TestRoomVolumeIsTheSpeakersVolume(t *testing.T) {
	for name, fixed := range map[string]bool{"chosen": false, "KOOKBOX_SINKS": true} {
		t.Run(name, func(t *testing.T) {
			h := newSpeakerHarness(t, nil)
			h.sonos.add(t, "Kitchen", "STOPPED", "")
			var env roomSinks
			if fixed {
				env = roomSinks{"main": {{kind: "sonos", addr: h.sonos.speakers["Kitchen"].addr}}}
				h.reload(env)
			}
			reports := make(chan room.PlayerEvent, 16)
			factory := mixerPlayers(t.Context(), discard(), mixer.NewStreams(), nil, filepath.Join(t.TempDir(), "no-ffmpeg"), 0, env, nil, h.speakers)
			p, stop, err := factory("main", func(ev room.PlayerEvent) {
				if ev.Kind == room.VolumeReported {
					reports <- ev
				}
			})
			if err != nil {
				t.Fatal(err)
			}
			defer stop()
			p.SetVolume(90)
			if !fixed {
				h.get("main")
				h.pick("main", "Kitchen", http.StatusNoContent)
			}
			select {
			case ev := <-reports:
				if ev.Volume != 20 || ev.Via != "sonos" || ev.EntryID != "" {
					t.Fatalf("report %+v, want the speaker's 20", ev)
				}
			case <-time.After(5 * time.Second):
				t.Fatal("the speaker's volume was not reported")
			}
			p.SetVolume(35)
			deadline := time.Now().Add(3 * time.Second)
			for {
				h.sonos.mu.Lock()
				got := h.sonos.speakers["Kitchen"].volume
				h.sonos.mu.Unlock()
				if got == "35" {
					return
				}
				if got != "20" || time.Now().After(deadline) {
					t.Fatalf("speaker volume %s, want 35", got)
				}
				time.Sleep(5 * time.Millisecond)
			}
		})
	}
}
