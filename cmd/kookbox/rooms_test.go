package main

import (
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"testing"
	"testing/fstest"
	"time"

	"github.com/coder/websocket"
	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/mixer"
	"github.com/jpmarr/kookbox/internal/protocol"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/source/local"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func TestStreamRoutes(t *testing.T) {
	mux, _ := newMux(fstest.MapFS{"index.html": {Data: []byte("shell")}}, "dev", options{})
	mixer.NewStreams().Register(mux, nil)
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/rooms/nope/stream.mp3", nil))
	if rec.Code != http.StatusNotFound {
		t.Fatalf("unknown room stream = %d", rec.Code)
	}
}

type listenerAccess struct{}

func (listenerAccess) ForRoom(int64) rules.Permissions { return rules.Listener{} }
func (listenerAccess) Name(string) string              { return "" }
func (listenerAccess) Avatar(string) string            { return "" }

func TestCrossfadeFromEnv(t *testing.T) {
	for v, ok := range map[string]bool{"": true, "1s": true, "soon": false, "-1s": false, "1h": false} {
		t.Setenv("KOOKBOX_CROSSFADE", v)
		if _, err := crossfadeFromEnv(); (err == nil) != ok {
			t.Errorf("crossfade %q: err %v", v, err)
		}
	}
	t.Setenv("KOOKBOX_CROSSFADE", "soon")
	if _, _, err := startRooms(t.Context(), discard(), nil, mixer.NewStreams(), listenerAccess{}, nil, nil, nil, nil); err == nil {
		t.Fatal("bad crossfade: want error")
	}
}

func TestRunReturnsOnListenError(t *testing.T) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = ln.Close() }()
	done := make(chan error, 1)
	go func() { done <- run(t.Context(), discard(), ln.Addr().String(), t.TempDir()) }()
	select {
	case err := <-done:
		if err == nil {
			t.Fatal("want listen error")
		}
	case <-time.After(10 * time.Second):
		t.Fatal("run did not return after a listen error")
	}
}

func send(t *testing.T, conn *websocket.Conn, cmd *kookboxv1.Command) {
	t.Helper()
	data, err := proto.Marshal(&kookboxv1.Envelope{Protocol: protocol.Version, Body: &kookboxv1.Envelope_Command{Command: cmd}})
	if err != nil {
		t.Fatal(err)
	}
	if err := conn.Write(t.Context(), websocket.MessageBinary, data); err != nil {
		t.Fatal(err)
	}
}

func receive(t *testing.T, conn *websocket.Conn) *kookboxv1.Envelope {
	t.Helper()
	_, data, err := conn.Read(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	var env kookboxv1.Envelope
	if err := proto.Unmarshal(data, &env); err != nil {
		t.Fatal(err)
	}
	return &env
}

func TestRoomOverWebSocket(t *testing.T) {
	t.Setenv("KOOKBOX_FFMPEG", filepath.Join(t.TempDir(), "no-ffmpeg"))
	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer st.Close()
	var ids []int64
	for i := range 4 {
		id, err := st.UpsertTrack(t.Context(), db.UpsertTrackParams{
			Source: "local", SourceRef: fmt.Sprintf("/m/%d.mp3", i), Title: fmt.Sprintf("Song %d", i), DurationMs: 60000, Now: 1,
		})
		if err != nil {
			t.Fatal(err)
		}
		ids = append(ids, id)
	}
	svc, err := auth.New(t.Context(), auth.Config{Store: st, DevAuth: true, Logger: discard()})
	if err != nil {
		t.Fatal(err)
	}
	rooms, stop, err := startRooms(t.Context(), discard(), st, mixer.NewStreams(), svc.Access(), nil, nil, nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	defer stop()
	mux, gw := newMux(fstest.MapFS{}, "dev", options{devAuth: true, auth: svc, hub: rooms, searcher: &sourceSearcher{lib: local.New(st, ""), cat: newCatalog(st, discard(), local.New(st, ""), nil, nil)}})
	srv := httptest.NewServer(mux)
	defer srv.Close()
	defer func() { _ = gw.Shutdown(t.Context()) }()

	conn, _, err := dialWS(t, wsURL(srv, "?dev_name=bot"))
	if err != nil {
		t.Fatal(err)
	}
	send(t, conn, &kookboxv1.Command{Id: "1", Kind: &kookboxv1.Command_JoinRoom{JoinRoom: &kookboxv1.JoinRoom{RoomId: "main"}}})
	if res := receive(t, conn).GetResult(); res.GetJoinRoom().GetEpoch() == "" || res.GetJoinRoom().GetResumed() {
		t.Fatalf("join result %v", res)
	}
	snap := receive(t, conn).GetEvent().GetSnapshot()
	if !snap.GetNoAudioStream() {
		t.Error("snapshot without ffmpeg does not say there is no audio stream")
	}
	queued := len(snap.GetQueue())
	if snap.GetNowPlaying() != nil {
		queued++
	}
	if queued != 4 {
		t.Fatalf("snapshot %v", snap)
	}

	send(t, conn, &kookboxv1.Command{Id: "s", Kind: &kookboxv1.Command_Search{Search: &kookboxv1.Search{Query: "song 2"}}})
	var found []*kookboxv1.Track
	for {
		if r := receive(t, conn).GetResult(); r.GetCommandId() == "s" {
			found = r.GetSearch().GetTracks()
			break
		}
	}
	if len(found) != 1 || found[0].GetRef().GetId() != fmt.Sprint(ids[2]) {
		t.Fatalf("search found %v", found)
	}

	refs := []*kookboxv1.TrackRef{found[0].GetRef()}
	for _, i := range []int{0, 1, 3} {
		refs = append(refs, &kookboxv1.TrackRef{Source: "local", Id: fmt.Sprint(ids[i])})
	}
	var entryID string
	var requested *kookboxv1.QueueChanged
	for n, ref := range refs {
		cmd := fmt.Sprintf("req-%d", n)
		send(t, conn, &kookboxv1.Command{Id: cmd, Kind: &kookboxv1.Command_Request{Request: &kookboxv1.Request{
			Target: &kookboxv1.Request_Track{Track: ref},
		}}})
		var res *kookboxv1.Result
		for res == nil {
			env := receive(t, conn)
			if r := env.GetResult(); r.GetCommandId() == cmd {
				res = r
			}
			if q := env.GetEvent().GetQueueChanged(); q.GetReason() == kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_REQUESTED {
				requested = q
			}
		}
		if res.GetError().GetCode() == kookboxv1.ErrorCode_ERROR_CODE_CONFLICT {
			continue
		}
		if len(res.GetRequest().GetEntryIds()) != 1 {
			t.Fatalf("request result %v", res)
		}
		entryID = res.GetRequest().GetEntryIds()[0]
		break
	}
	if entryID == "" {
		t.Fatal("every request conflicted")
	}
	for requested == nil {
		if q := receive(t, conn).GetEvent().GetQueueChanged(); q.GetReason() == kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_TRACK_REQUESTED {
			requested = q
		}
	}
	if ins := requested.GetOps()[0].GetInsert(); ins == nil || ins.GetEntry().GetId() != entryID ||
		ins.GetEntry().GetRequestedByUserId() != "dev:bot" || ins.GetEntry().GetRequestedByName() != "bot" {
		t.Fatalf("requested %v, entry %s", requested, entryID)
	}
	if err := conn.Close(websocket.StatusNormalClosure, ""); err != nil {
		t.Errorf("close: %v", err)
	}
}

func TestMixerEventsKeepTheirTime(t *testing.T) {
	at := time.UnixMilli(1797000000000)
	var got room.PlayerEvent
	forwardMixerEvent(mixer.Event{Kind: mixer.Paused, ItemID: "a", At: at}, func(e room.PlayerEvent) { got = e })
	if !got.At.Equal(at) || got.Kind != room.Paused {
		t.Fatalf("forwarded %+v", got)
	}
}
