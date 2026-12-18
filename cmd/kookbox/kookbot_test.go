package main

import (
	"bytes"
	"fmt"
	"net/http/httptest"
	"path/filepath"
	"testing"
	"testing/fstest"
	"time"

	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/kookbot"
	"github.com/jpmarr/kookbox/internal/mixer"
	"github.com/jpmarr/kookbox/internal/source/local"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func TestKookbotAgainstRoomAndGateway(t *testing.T) {
	if testing.Short() {
		t.Skip("soak")
	}
	t.Setenv("KOOKBOX_FFMPEG", filepath.Join(t.TempDir(), "no-ffmpeg"))
	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer st.Close()
	for i := range 30 {
		if _, err := st.UpsertTrack(t.Context(), db.UpsertTrackParams{
			Source: "local", SourceRef: fmt.Sprintf("/m/%d.mp3", i), Title: fmt.Sprintf("Kookbot %d", i),
			DurationMs: int64(2000 + 300*(i%7)), Now: 1,
		}); err != nil {
			t.Fatal(err)
		}
	}
	svc, err := auth.New(t.Context(), auth.Config{Store: st, DevAuth: true, InsecureCookies: true, Logger: discard()})
	if err != nil {
		t.Fatal(err)
	}
	rooms, stop, err := startRooms(t.Context(), discard(), st, mixer.NewStreams(), svc.Access(), nil, nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	defer stop()
	lib := local.New(st, "")
	mux, gw := newMux(fstest.MapFS{}, "dev", options{devAuth: true, auth: svc, hub: rooms,
		searcher: &sourceSearcher{lib: lib, cat: newCatalog(st, discard(), lib, nil, nil), access: svc.Access(), roomID: svc.RoomID, users: st, cache: newSearchCache()}})
	srv := httptest.NewServer(mux)
	defer srv.Close()
	defer func() { _ = gw.Shutdown(t.Context()) }()

	cfg := kookbot.Defaults()
	cfg.URL = srv.URL
	cfg.Mix = []kookbot.MixPart{{Personality: "skipper", Bots: 1}, {Personality: "lemming", Bots: 3},
		{Personality: "voter", Bots: 2}, {Personality: "flapper", Bots: 2}, {Personality: "auditor", Bots: 1}}
	cfg.Duration, cfg.Ramp = 5*time.Second, 200*time.Millisecond
	cfg.AuditEvery, cfg.FlapStay = 300*time.Millisecond, 600*time.Millisecond
	cfg.MaxP99 = 2 * time.Second
	var out bytes.Buffer
	rep, err := kookbot.Run(t.Context(), cfg, &out)
	if err != nil {
		t.Fatal(err)
	}
	rep.Summary(&out)
	if !rep.Pass {
		t.Fatalf("soak failed:\n%s", out.String())
	}
	t.Log(out.String())
}
