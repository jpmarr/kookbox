package mixer

import (
	"context"
	"encoding/json"
	"net/http"
	"testing"
	"testing/synctest"
	"time"
)

func TestFullStreamIgnoresVolumeButNotPause(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		room, full := newCaptureEncoder(), newCaptureEncoder()
		m := New(Config{
			Encoder:     func(context.Context) (Encoder, error) { return room, nil },
			FullEncoder: func(context.Context) (Encoder, error) { return full, nil },
		})
		ctx, cancel := context.WithCancel(t.Context())
		done := make(chan struct{})
		go func() {
			_ = m.Run(ctx)
			close(done)
		}()
		m.SetVolume(0)
		m.Cue(dcItem("a", 5*SampleRate, 1000))
		time.Sleep(time.Second)
		m.Pause()
		time.Sleep(time.Second)
		cancel()
		<-done

		for i, v := range room.left() {
			if v != 0 {
				t.Fatalf("muted room stream has %d at frame %d", v, i)
			}
		}
		got := full.left()
		if v := got[SampleRate/2]; v != 1000 {
			t.Errorf("full stream has %d while the room is muted, want 1000", v)
		}
		if v := got[SampleRate*3/2]; v != 0 {
			t.Errorf("full stream has %d while paused, want 0", v)
		}
	})
}

func TestFullStreamHTTP(t *testing.T) {
	room, full := &fakeFactory{}, &fakeFactory{}
	m, srv := startStreamConfig(t, Config{Encoder: room.new, FullEncoder: full.new}, nil)
	url := srv.URL + "/rooms/r1/stream.mp3"
	bad := get(t, http.MethodGet, url+"?level=half")
	_ = bad.Body.Close()
	if bad.StatusCode != http.StatusBadRequest {
		t.Errorf("unknown level = %d, want 400", bad.StatusCode)
	}

	resp := get(t, http.MethodGet, url+"?level=full&sid=me")
	defer func() { _ = resp.Body.Close() }()
	readFrames(t, resp.Body, 3)
	if n := m.full.fan.count(); n != 1 {
		t.Fatalf("%d listeners on the full stream", n)
	}

	m.out.fan.reset()
	liveEpoch := func() uint64 {
		a := get(t, http.MethodGet, srv.URL+"/rooms/r1/stream/anchor?sid=me")
		defer func() { _ = a.Body.Close() }()
		var body struct{ LiveEpoch uint64 }
		if err := json.NewDecoder(a.Body).Decode(&body); err != nil {
			t.Fatal(err)
		}
		return body.LiveEpoch
	}
	if e := liveEpoch(); e != 0 {
		t.Errorf("a room encoder restart moved the full stream's epoch to %d", e)
	}
	m.full.fan.reset()
	if e := liveEpoch(); e != 1 {
		t.Errorf("full stream's epoch = %d after its own restart, want 1", e)
	}
}
