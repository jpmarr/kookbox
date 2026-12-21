package gateway

import (
	"context"
	"fmt"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"regexp"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/coder/websocket"
	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
)

type queryAuth struct{}

func (queryAuth) Authenticate(_ http.ResponseWriter, r *http.Request) (auth.Principal, error) {
	u := r.URL.Query().Get("user")
	switch u {
	case "":
		return auth.Principal{}, auth.ErrUnauthenticated
	case "flood":
		return auth.Principal{}, auth.ErrRateLimited
	}
	return auth.Principal{UserID: u, Name: u, DeviceID: r.URL.Query().Get("device")}, nil
}

func newServer(t *testing.T, cfg Config) (*Gateway, string) {
	t.Helper()
	if cfg.Auth == nil {
		cfg.Auth = queryAuth{}
	}
	g := New(cfg)
	srv := httptest.NewServer(g)
	t.Cleanup(srv.Close)
	t.Cleanup(func() {
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		_ = g.Shutdown(ctx)
	})
	return g, "ws" + strings.TrimPrefix(srv.URL, "http")
}

func userURL(base, user string) string { return base + "?user=" + user }

func TestFiftyClientsReceiveOrderedEvents(t *testing.T) {
	const clients, events = 50, 500
	room := newFakeRoom("r1")
	_, url := newServer(t, Config{Hub: fakeHub{"r1": room}})

	conns := make([]*client, clients)
	for i := range conns {
		conns[i] = mustDial(t, userURL(url, fmt.Sprintf("u%d", i)))
		conns[i].join("j", "r1", "", 0)
	}
	for i, c := range conns {
		if res := c.result(); res.GetJoinRoom() == nil || res.GetCommandId() != "j" {
			t.Fatalf("client %d: join result %v", i, res)
		}
		if ev := c.event(); ev.GetSnapshot() == nil || ev.GetSeq() != 0 {
			t.Fatalf("client %d: want snapshot at 0, got %v", i, ev)
		}
	}
	if n := room.subCount(); n != clients {
		t.Fatalf("subscribers = %d", n)
	}

	go func() {
		for range events {
			room.publish(nil)
		}
	}()

	var wg sync.WaitGroup
	errs := make(chan error, clients)
	for i, c := range conns {
		wg.Go(func() {
			for want := uint64(1); want <= events; want++ {
				env, err := c.recv()
				if err != nil {
					errs <- fmt.Errorf("client %d: %w", i, err)
					return
				}
				if got := env.GetEvent().GetSeq(); got != want {
					errs <- fmt.Errorf("client %d: seq %d, want %d", i, got, want)
					return
				}
			}
		})
	}
	wg.Wait()
	close(errs)
	for err := range errs {
		t.Error(err)
	}
}

func TestJoinCarriesBuildID(t *testing.T) {
	_, url := newServer(t, Config{Hub: fakeHub{"r1": newFakeRoom("r1")}, BuildID: "b42"})
	c := mustDial(t, userURL(url, "u1"))
	c.join("j", "r1", "", 0)
	if got := c.result().GetJoinRoom().GetBuildId(); got != "b42" {
		t.Fatalf("build id = %q, want b42", got)
	}
}

func TestResumeCursor(t *testing.T) {
	room := newFakeRoom("r1")
	for range 10 {
		room.publish(nil)
	}
	_, url := newServer(t, Config{Hub: fakeHub{"r1": room}, SendBuffer: 16})

	t.Run("replays missed events", func(t *testing.T) {
		c := mustDial(t, userURL(url, "a"))
		c.join("j", "r1", room.epoch, 7)
		res := c.result().GetJoinRoom()
		if !res.GetResumed() || res.GetSeq() != 10 {
			t.Fatalf("result %v", res)
		}
		for want := uint64(8); want <= 10; want++ {
			if ev := c.event(); ev.GetSeq() != want || ev.GetSnapshot() != nil {
				t.Fatalf("replay: got %v, want seq %d", ev, want)
			}
		}
		room.publish(nil)
		if ev := c.event(); ev.GetSeq() != 11 {
			t.Fatalf("live: got %v", ev)
		}
	})

	for _, tc := range []struct {
		name    string
		epoch   string
		lastSeq func() uint64
	}{
		{"empty cursor", "", func() uint64 { return 0 }},
		{"other epoch", "stale", func() uint64 { return 5 }},
		{"future seq", room.epoch, func() uint64 { return room.seq + 5 }},
		{"gap over replay budget", room.epoch, func() uint64 { return room.seq - 9 }},
	} {
		t.Run(tc.name, func(t *testing.T) {
			c := mustDial(t, userURL(url, "b"))
			c.join("j", "r1", tc.epoch, tc.lastSeq())
			res := c.result().GetJoinRoom()
			if res.GetResumed() {
				t.Fatalf("resumed: %v", res)
			}
			ev := c.event()
			if ev.GetSnapshot() == nil || ev.GetSeq() != res.GetSeq() {
				t.Fatalf("want snapshot at %d, got %v", res.GetSeq(), ev)
			}
			next := room.publish(nil)
			if ev := c.event(); ev.GetSeq() != next.GetSeq() || next.GetSeq() != res.GetSeq()+1 {
				t.Fatalf("live: got %v after snapshot %d", ev, res.GetSeq())
			}
		})
	}
}

func TestPipelinedCommandsAnswerInOrder(t *testing.T) {
	room := newFakeRoom("r1")
	_, url := newServer(t, Config{Hub: fakeHub{"r1": room}})
	c := mustDial(t, userURL(url, "alice"))

	c.join("1", "r1", "", 0)
	c.send(&kookboxv1.Command{Id: "2", Kind: &kookboxv1.Command_Search{Search: &kookboxv1.Search{Query: "x"}}})
	c.send(&kookboxv1.Command{Id: "3", Kind: &kookboxv1.Command_Request{Request: &kookboxv1.Request{}}})

	var ids []string
	var codes []kookboxv1.ErrorCode
	for len(ids) < 3 {
		env := c.mustRecv()
		if res := env.GetResult(); res != nil {
			ids = append(ids, res.GetCommandId())
			codes = append(codes, res.GetError().GetCode())
			if res.GetCommandId() == "3" && res.GetRequest().GetEntryIds()[0] != "entry-1" {
				t.Errorf("request result %v", res)
			}
		}
	}
	if strings.Join(ids, ",") != "1,2,3" {
		t.Fatalf("result order %v", ids)
	}
	if codes[1] != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE || codes[2] != kookboxv1.ErrorCode_ERROR_CODE_UNSPECIFIED {
		t.Errorf("codes %v", codes)
	}
	if len(room.requests) != 1 || room.requests[0].UserID != "alice" {
		t.Errorf("requests %v", room.requests)
	}
}

func TestSkipAndVote(t *testing.T) {
	room := newFakeRoom("r1")
	_, url := newServer(t, Config{Hub: fakeHub{"r1": room}})
	c := mustDial(t, userURL(url, "alice"))

	c.send(&kookboxv1.Command{Id: "early", Kind: &kookboxv1.Command_Skip{Skip: &kookboxv1.Skip{EntryId: "e1"}}})
	if res := c.result(); res.GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
		t.Fatalf("skip before join: %v", res)
	}
	c.join("1", "r1", "", 0)
	c.result()
	c.event()

	c.send(&kookboxv1.Command{Id: "2", Kind: &kookboxv1.Command_Skip{Skip: &kookboxv1.Skip{EntryId: "e1"}}})
	if res := c.result(); res.GetCommandId() != "2" || res.GetSkip() == nil {
		t.Fatalf("skip: %v", res)
	}
	vote := &kookboxv1.Vote{EntryId: "e2", Choice: kookboxv1.VoteChoice_VOTE_CHOICE_SKIP}
	c.send(&kookboxv1.Command{Id: "3", Kind: &kookboxv1.Command_Vote{Vote: vote}})
	if res := c.result(); res.GetCommandId() != "3" || !res.GetVote().GetStarted() {
		t.Fatalf("vote: %v", res)
	}

	room.mu.Lock()
	room.deny = &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_DENIED}
	room.mu.Unlock()
	c.send(&kookboxv1.Command{Id: "4", Kind: &kookboxv1.Command_Vote{Vote: vote}})
	if res := c.result(); res.GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_DENIED {
		t.Fatalf("denied vote: %v", res)
	}

	room.mu.Lock()
	defer room.mu.Unlock()
	if len(room.skips) != 1 || room.skips[0] != "e1" || len(room.votes) != 2 || room.votes[0].GetEntryId() != "e2" {
		t.Fatalf("skips %v votes %v", room.skips, room.votes)
	}
}

func TestControlCommands(t *testing.T) {
	room := newFakeRoom("r1")
	_, url := newServer(t, Config{Hub: fakeHub{"r1": room}})
	c := mustDial(t, userURL(url, "alice"))
	c.join("1", "r1", "", 0)
	c.result()
	c.event()

	user := &kookboxv1.BanTarget{Target: &kookboxv1.BanTarget_UserId{UserId: "bob"}}
	cmds := []*kookboxv1.Command{
		{Id: "t", Kind: &kookboxv1.Command_SetTransport{SetTransport: &kookboxv1.SetTransport{Paused: true}}},
		{Id: "v", Kind: &kookboxv1.Command_SetVolume{SetVolume: &kookboxv1.SetVolume{Volume: 30}}},
		{Id: "b", Kind: &kookboxv1.Command_Ban{Ban: &kookboxv1.Ban{Target: user}}},
		{Id: "u", Kind: &kookboxv1.Command_Unban{Unban: &kookboxv1.Unban{Target: user}}},
		{Id: "p", Kind: &kookboxv1.Command_SetPolicy{SetPolicy: &kookboxv1.SetPolicy{
			Permission: "skip", Scope: &kookboxv1.SetPolicy_RoomDefault{RoomDefault: true}, Change: &kookboxv1.SetPolicy_Clear{Clear: true},
		}}},
		{Id: "z", Kind: &kookboxv1.Command_SetRoomTimeZone{SetRoomTimeZone: &kookboxv1.SetRoomTimeZone{TimeZone: "Europe/London"}}},
		{Id: "g", Kind: &kookboxv1.Command_GetRoomTagFilter{GetRoomTagFilter: &kookboxv1.GetRoomTagFilter{}}},
		{Id: "f", Kind: &kookboxv1.Command_SetRoomTagFilter{SetRoomTagFilter: &kookboxv1.SetRoomTagFilter{Only: []string{"rock"}}}},
	}
	for _, cmd := range cmds {
		c.send(cmd)
		res := c.result()
		ok := res.GetSetTransport() != nil || res.GetSetVolume() != nil || res.GetBan() != nil || res.GetUnban() != nil ||
			res.GetSetPolicy() != nil || res.GetSetRoomTimeZone() != nil || res.GetGetRoomTagFilter() != nil || res.GetSetRoomTagFilter() != nil
		if res.GetCommandId() != cmd.GetId() || !ok {
			t.Fatalf("%s: %v", cmd.GetId(), res)
		}
	}

	room.mu.Lock()
	room.deny = &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_BANNED}
	room.mu.Unlock()
	c.send(cmds[1])
	if res := c.result(); res.GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_BANNED {
		t.Fatalf("banned volume: %v", res)
	}

	room.mu.Lock()
	defer room.mu.Unlock()
	if len(room.controls) != len(cmds)+1 || !proto.Equal(room.controls[1], cmds[1].GetSetVolume()) {
		t.Fatalf("controls %v", room.controls)
	}
}

func TestInvalidCommands(t *testing.T) {
	rejecting := newFakeRoom("banned")
	rejecting.reject = &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_BANNED}
	_, url := newServer(t, Config{Hub: fakeHub{"banned": rejecting}})
	c := mustDial(t, userURL(url, "a"))

	for _, tc := range []struct {
		cmd  *kookboxv1.Command
		code kookboxv1.ErrorCode
	}{
		{&kookboxv1.Command{Kind: &kookboxv1.Command_Search{Search: &kookboxv1.Search{}}}, kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		{&kookboxv1.Command{Kind: &kookboxv1.Command_Ping{Ping: &kookboxv1.Ping{}}}, kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		{&kookboxv1.Command{Id: "unknown"}, kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		{&kookboxv1.Command{Id: "early", Kind: &kookboxv1.Command_Request{Request: &kookboxv1.Request{}}}, kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		{&kookboxv1.Command{Id: "noroom", Kind: &kookboxv1.Command_JoinRoom{JoinRoom: &kookboxv1.JoinRoom{RoomId: "nope"}}}, kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		{&kookboxv1.Command{Id: "banned", Kind: &kookboxv1.Command_JoinRoom{JoinRoom: &kookboxv1.JoinRoom{RoomId: "banned"}}}, kookboxv1.ErrorCode_ERROR_CODE_BANNED},
		{&kookboxv1.Command{Id: "after-ban", Kind: &kookboxv1.Command_Request{Request: &kookboxv1.Request{}}}, kookboxv1.ErrorCode_ERROR_CODE_INVALID},
	} {
		c.send(tc.cmd)
		res := c.result()
		if res.GetCommandId() != tc.cmd.GetId() || res.GetError().GetCode() != tc.code {
			t.Errorf("%q: got %v, want %v", tc.cmd.GetId(), res, tc.code)
		}
	}
	if rejecting.subCount() != 0 {
		t.Error("rejected join left a subscriber")
	}
}

func TestSwitchingRoomsLeavesTheOldOne(t *testing.T) {
	a, b := newFakeRoom("a"), newFakeRoom("b")
	_, url := newServer(t, Config{Hub: fakeHub{"a": a, "b": b}})
	c := mustDial(t, userURL(url, "u"))

	c.join("1", "a", "", 0)
	c.result()
	c.event()
	a.mu.Lock()
	var old Subscription
	for s := range a.subs {
		old = s
	}
	a.mu.Unlock()

	c.join("2", "b", "", 0)
	if res := c.result(); res.GetCommandId() != "2" {
		t.Fatalf("result %v", res)
	}
	if a.subCount() != 0 || a.leftCount() != 1 {
		t.Fatalf("old room subs=%d left=%d", a.subCount(), a.leftCount())
	}
	if old.Deliver(&kookboxv1.Event{RoomId: "a", Seq: 99}) {
		t.Error("late delivery on the old subscription was accepted")
	}
	if ev := c.event(); ev.GetRoomId() != "b" || ev.GetSnapshot() == nil {
		t.Fatalf("want b snapshot, got %v", ev)
	}
}

type gate struct {
	mu      sync.Mutex
	blocked chan struct{}
	entered chan struct{}
}

func (g *gate) close() {
	g.mu.Lock()
	g.blocked = make(chan struct{})
	g.entered = make(chan struct{}, 1)
	g.mu.Unlock()
}

func (g *gate) waitEntered(t *testing.T) {
	t.Helper()
	g.mu.Lock()
	entered := g.entered
	g.mu.Unlock()
	select {
	case <-entered:
	case <-time.After(5 * time.Second):
		t.Fatal("writer never reached the gate")
	}
}

func waitEnded(t *testing.T, gw *Gateway) {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		gw.mu.Lock()
		for s := range gw.sessions {
			select {
			case <-s.ended:
				gw.mu.Unlock()
				return
			default:
			}
		}
		gw.mu.Unlock()
		time.Sleep(time.Millisecond)
	}
	t.Fatal("session did not end")
}

func (g *gate) open() {
	g.mu.Lock()
	if g.blocked != nil {
		close(g.blocked)
		g.blocked = nil
	}
	g.mu.Unlock()
}

func (g *gate) wait() {
	g.mu.Lock()
	ch, entered := g.blocked, g.entered
	g.mu.Unlock()
	if ch == nil {
		return
	}
	select {
	case entered <- struct{}{}:
	default:
	}
	<-ch
}

func TestOverflowClosesWithResync(t *testing.T) {
	room := newFakeRoom("r1")
	var g gate
	_, url := newServer(t, Config{Hub: fakeHub{"r1": room}, SendBuffer: 4, beforeWrite: g.wait})

	slow := mustDial(t, userURL(url, "slow"))
	slow.join("j", "r1", "", 0)
	slow.result()
	slow.event()

	g.close()
	room.publish(nil)
	g.waitEntered(t)
	for range 5 {
		room.publish(nil)
	}
	if room.subCount() != 0 {
		t.Fatal("overflowed subscriber was not dropped")
	}
	g.open()
	if code := slow.closeStatus(); code != closeResync {
		t.Fatalf("close status %d", code)
	}

	fresh := mustDial(t, userURL(url, "fresh"))
	fresh.join("j", "r1", "", 0)
	fresh.result()
	if ev := fresh.event(); ev.GetSnapshot() == nil {
		t.Fatalf("want snapshot, got %v", ev)
	}
}

func TestProtocolMismatchSendsReloadEvenWhenQueueIsFull(t *testing.T) {
	room := newFakeRoom("r1")
	var g gate
	gw, url := newServer(t, Config{Hub: fakeHub{"r1": room}, SendBuffer: 4, beforeWrite: g.wait})
	c := mustDial(t, userURL(url, "a"))
	c.join("j", "r1", "", 0)
	c.result()
	c.event()

	g.close()
	room.publish(nil)
	g.waitEntered(t)
	for range 4 {
		room.publish(nil)
	}
	if room.subCount() != 1 {
		t.Fatal("queue overflowed before the mismatch")
	}
	c.sendEnvelope(&kookboxv1.Envelope{Protocol: 99})
	waitEnded(t, gw)
	g.open()

	var reload *kookboxv1.Reload
	for {
		env, err := c.recv()
		if err != nil {
			if code := websocket.CloseStatus(err); code != closeProtocol {
				t.Fatalf("close status %d (%v)", code, err)
			}
			break
		}
		if r := env.GetEvent().GetReload(); r != nil {
			reload = r
		}
	}
	if reload == nil || reload.GetServerProtocol() != 1 {
		t.Fatalf("reload = %v", reload)
	}
}

func TestCommandFloodIsAPolicyViolation(t *testing.T) {
	room := newFakeRoom("r1")
	room.block = make(chan struct{})
	defer close(room.block)
	_, url := newServer(t, Config{Hub: fakeHub{"r1": room}})
	c := mustDial(t, userURL(url, "a"))
	c.join("j", "r1", "", 0)
	c.result()
	c.event()

	for i := range commandBuffer + 2 {
		c.send(&kookboxv1.Command{Id: fmt.Sprint(i), Kind: &kookboxv1.Command_Request{Request: &kookboxv1.Request{}}})
	}
	if code := c.closeStatus(); code != websocket.StatusPolicyViolation {
		t.Fatalf("close status %d", code)
	}
}

func TestTextFrameIsRejected(t *testing.T) {
	_, url := newServer(t, Config{Hub: NoRooms{}})
	c := mustDial(t, userURL(url, "a"))
	if err := c.conn.Write(c.ctx, websocket.MessageText, []byte("hi")); err != nil {
		t.Fatal(err)
	}
	if code := c.closeStatus(); code != websocket.StatusUnsupportedData {
		t.Fatalf("close status %d", code)
	}
}

func TestProjectorDoesNotMutateSharedEvents(t *testing.T) {
	room := newFakeRoom("r1")
	ratings := map[string]uint32{"a": 1, "b": 5}
	projector := func(p auth.Principal, ev *kookboxv1.Event) *kookboxv1.Event {
		if ev.GetTrackChanged() == nil {
			return ev
		}
		out := proto.CloneOf(ev)
		r := ratings[p.UserID]
		out.GetTrackChanged().MyRating = &r
		return out
	}
	_, url := newServer(t, Config{Hub: fakeHub{"r1": room}, Projector: projector})

	ca, cb := mustDial(t, userURL(url, "a")), mustDial(t, userURL(url, "b"))
	for _, c := range []*client{ca, cb} {
		c.join("j", "r1", "", 0)
		c.result()
		c.event()
	}
	shared := room.publish(func(ev *kookboxv1.Event) {
		ev.Body = &kookboxv1.Event_TrackChanged{TrackChanged: &kookboxv1.TrackChanged{}}
	})
	if got := ca.event().GetTrackChanged().GetMyRating(); got != 1 {
		t.Errorf("a rating %d", got)
	}
	if got := cb.event().GetTrackChanged().GetMyRating(); got != 5 {
		t.Errorf("b rating %d", got)
	}
	if shared.GetTrackChanged().MyRating != nil {
		t.Error("shared event was mutated")
	}
}

func TestUpgradeChecks(t *testing.T) {
	_, url := newServer(t, Config{Hub: NoRooms{}, Auth: auth.Deny{}})
	_, status, err := dial(t, url, nil)
	if err == nil || status != http.StatusUnauthorized {
		t.Fatalf("deny: err=%v status=%d", err, status)
	}

	_, url = newServer(t, Config{Hub: NoRooms{}})
	_, status, err = dial(t, userURL(url, "a"), http.Header{"Origin": {"https://evil.example"}})
	if err == nil || status != http.StatusForbidden {
		t.Fatalf("foreign origin: err=%v status=%d", err, status)
	}
}

func TestOriginAllowed(t *testing.T) {
	allowed, err := ParseOrigins("https://kookbox.example.ts.net, http://localhost:5050")
	if err != nil {
		t.Fatal(err)
	}
	g := New(Config{Hub: NoRooms{}, Auth: auth.Deny{}, AllowedOrigins: allowed})

	for _, tc := range []struct {
		host    string
		origins []string
		want    bool
	}{
		{"box:8080", nil, true},
		{"box:8080", []string{"http://box:8080"}, true},
		{"box:8080", []string{"https://box:8080"}, true},
		{"BOX:8080", []string{"http://box:8080"}, true},
		{"box", []string{"https://box:443"}, true},
		{"box", []string{"https://box"}, true},
		{"box", []string{"http://box"}, true},
		{"box:443", []string{"http://box:443"}, true},
		{"[::1]", []string{"https://[::1]"}, true},
		{"[::1]:8080", []string{"http://[::1]:8080"}, true},
		{"box:8080", []string{"http://box"}, false},
		{"box", []string{"http://box:8080"}, false},
		{"box:8080", []string{"http://box:9090"}, false},
		{"box:8080", []string{"http://evil.example"}, false},
		{"box:8080", []string{"null"}, false},
		{"box:8080", []string{"ftp://box:8080"}, false},
		{"box:8080", []string{"http://box:8080", "http://box:8080"}, false},
		{"box:8080", []string{"https://kookbox.example.ts.net"}, true},
		{"box:8080", []string{"https://kookbox.example.ts.net:443"}, true},
		{"box:8080", []string{"http://kookbox.example.ts.net"}, false},
		{"box:8080", []string{"http://localhost:5050"}, true},
		{"box:8080", []string{"http://localhost:5051"}, false},
	} {
		req := httptest.NewRequest(http.MethodGet, "/ws", nil)
		req.Host = tc.host
		for _, o := range tc.origins {
			req.Header.Add("Origin", o)
		}
		if got := g.originAllowed(req); got != tc.want {
			t.Errorf("host %s origins %v: got %v", tc.host, tc.origins, got)
		}
	}

	if _, err := ParseOrigins("https://ok.example,javascript:alert(1)"); err == nil {
		t.Error("bad origin accepted")
	}
}

func TestShutdownClosesSessionsAndRefusesNewOnes(t *testing.T) {
	room := newFakeRoom("r1")
	g, url := newServer(t, Config{Hub: fakeHub{"r1": room}})
	c := mustDial(t, userURL(url, "a"))
	c.join("j", "r1", "", 0)
	c.result()
	c.event()

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	errc := make(chan error, 1)
	go func() { errc <- g.Shutdown(ctx) }()

	if code := c.closeStatus(); code != websocket.StatusGoingAway {
		t.Fatalf("close status %d", code)
	}
	if err := <-errc; err != nil {
		t.Fatal(err)
	}
	if room.subCount() != 0 {
		t.Error("session did not leave its room")
	}
	_, status, err := dial(t, userURL(url, "b"), nil)
	if err == nil || status != http.StatusServiceUnavailable {
		t.Fatalf("after shutdown: err=%v status=%d", err, status)
	}
}

func TestJoinPolicyWindowsCapability(t *testing.T) {
	room := newFakeRoom("r1")
	_, url := newServer(t, Config{Hub: fakeHub{"r1": room}})
	c := mustDial(t, userURL(url, "alice"))
	c.join("1", "r1", "", 0)
	c.result()
	c.event()
	c.send(&kookboxv1.Command{Id: "2", Kind: &kookboxv1.Command_JoinRoom{JoinRoom: &kookboxv1.JoinRoom{RoomId: "r1", PolicyWindows: true}}})
	c.result()
	c.event()
	room.mu.Lock()
	defer room.mu.Unlock()
	if !slices.Equal(room.windows, []bool{false, true}) {
		t.Errorf("PolicyWindows per join = %v", room.windows)
	}
}

type fakeBrowser struct {
	mu   sync.Mutex
	room string
}

func (b *fakeBrowser) Browse(_ context.Context, p auth.Principal, room string, q *kookboxv1.Browse) (*kookboxv1.BrowseResult, *kookboxv1.Error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.room = room
	if q.GetSeek() == "bad" {
		return nil, &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_INVALID}
	}
	return &kookboxv1.BrowseResult{Offset: q.GetOffset(), Matched: p.UserID != ""}, nil
}

func TestBrowse(t *testing.T) {
	_, plain := newServer(t, Config{Hub: fakeHub{"r1": newFakeRoom("r1")}})
	c := mustDial(t, userURL(plain, "alice"))
	c.send(&kookboxv1.Command{Id: "1", Kind: &kookboxv1.Command_Browse{Browse: &kookboxv1.Browse{}}})
	if res := c.result(); res.GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
		t.Fatalf("without a browser: %v", res)
	}

	b := &fakeBrowser{}
	_, url := newServer(t, Config{Hub: fakeHub{"r1": newFakeRoom("r1")}, Browser: b})
	c = mustDial(t, userURL(url, "alice"))
	c.join("1", "r1", "", 0)
	c.send(&kookboxv1.Command{Id: "2", Kind: &kookboxv1.Command_Browse{Browse: &kookboxv1.Browse{Offset: 5}}})
	for {
		res := c.mustRecv().GetResult()
		if res == nil || res.GetCommandId() == "1" {
			continue
		}
		if res.GetCommandId() != "2" || res.GetBrowse().GetOffset() != 5 || !res.GetBrowse().GetMatched() {
			t.Fatalf("browse result %v", res)
		}
		break
	}
	b.mu.Lock()
	if b.room != "r1" {
		t.Errorf("room %q", b.room)
	}
	b.mu.Unlock()
	c.send(&kookboxv1.Command{Id: "3", Kind: &kookboxv1.Command_Browse{Browse: &kookboxv1.Browse{Seek: "bad"}}})
	for {
		res := c.mustRecv().GetResult()
		if res == nil {
			continue
		}
		if res.GetCommandId() != "3" || res.GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
			t.Fatalf("browse error %v", res)
		}
		break
	}
}

type fakeRater struct {
	mu   sync.Mutex
	user string
	room string
}

func (f *fakeRater) Rate(_ context.Context, p auth.Principal, room string, q *kookboxv1.Rate) (*kookboxv1.RateResult, *kookboxv1.Error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.user, f.room = p.UserID, room
	if q.GetStars() > 3 {
		return nil, &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_INVALID}
	}
	stars := q.GetStars()
	return &kookboxv1.RateResult{Tracks: 1, NowPlayingRating: &stars}, nil
}

func TestRate(t *testing.T) {
	rate := func(id string, stars uint32) *kookboxv1.Command {
		return &kookboxv1.Command{Id: id, Kind: &kookboxv1.Command_Rate{Rate: &kookboxv1.Rate{Stars: stars}}}
	}
	_, plain := newServer(t, Config{Hub: fakeHub{"r1": newFakeRoom("r1")}})
	c := mustDial(t, userURL(plain, "alice"))
	c.send(rate("1", 2))
	if res := c.result(); res.GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
		t.Fatalf("without a rater: %v", res)
	}

	r := &fakeRater{}
	_, url := newServer(t, Config{Hub: fakeHub{"r1": newFakeRoom("r1")}, Rater: r})
	c = mustDial(t, userURL(url, "alice"))
	c.send(rate("1", 2))
	if res := c.result(); res.GetRate().GetNowPlayingRating() != 2 {
		t.Fatalf("rate before joining: %v", res)
	}
	c.join("2", "r1", "", 0)
	c.send(rate("3", 9))
	for {
		res := c.mustRecv().GetResult()
		if res == nil || res.GetCommandId() != "3" {
			continue
		}
		if res.GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
			t.Fatalf("invalid rate: %v", res)
		}
		break
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.user != "alice" || r.room != "r1" {
		t.Errorf("rated as %q in %q", r.user, r.room)
	}
}

type fakeCharter struct {
	mu   sync.Mutex
	room string
}

func (f *fakeCharter) ListCharts(_ context.Context, _ auth.Principal, room string, _ *kookboxv1.ListCharts) (*kookboxv1.ListChartsResult, *kookboxv1.Error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.room = room
	return &kookboxv1.ListChartsResult{Charts: []*kookboxv1.ChartInfo{{Id: "narky"}}}, nil
}

func (f *fakeCharter) GetChart(_ context.Context, _ auth.Principal, room string, q *kookboxv1.GetChart) (*kookboxv1.GetChartResult, *kookboxv1.Error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.room = room
	if q.GetChartId() != "narky" {
		return nil, &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_INVALID}
	}
	return &kookboxv1.GetChartResult{Title: "Narky Chart " + q.GetParentId()}, nil
}

func (f *fakeCharter) GetStats(_ context.Context, _ auth.Principal, room string, q *kookboxv1.GetStats) (*kookboxv1.GetStatsResult, *kookboxv1.Error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.room = room
	if q.GetUserId() != "u1" {
		return nil, &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_INVALID}
	}
	return &kookboxv1.GetStatsResult{Played: 1, Requested: 2, Skipped: 3, VotedOff: 4}, nil
}

func TestCharts(t *testing.T) {
	list := &kookboxv1.Command{Id: "1", Kind: &kookboxv1.Command_ListCharts{ListCharts: &kookboxv1.ListCharts{}}}
	_, plain := newServer(t, Config{Hub: fakeHub{"r1": newFakeRoom("r1")}})
	c := mustDial(t, userURL(plain, "alice"))
	c.send(list)
	if res := c.result(); res.GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
		t.Fatalf("without a charter: %v", res)
	}
	c.send(&kookboxv1.Command{Id: "1s", Kind: &kookboxv1.Command_GetStats{GetStats: &kookboxv1.GetStats{}}})
	if res := c.result(); res.GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
		t.Fatalf("stats without a charter: %v", res)
	}

	ch := &fakeCharter{}
	_, url := newServer(t, Config{Hub: fakeHub{"r1": newFakeRoom("r1")}, Charter: ch})
	c = mustDial(t, userURL(url, "alice"))
	c.join("2", "r1", "", 0)
	c.send(list)
	get := func(id, chart string) *kookboxv1.Result {
		c.send(&kookboxv1.Command{Id: id, Kind: &kookboxv1.Command_GetChart{GetChart: &kookboxv1.GetChart{ChartId: chart, ParentId: "p"}}})
		for {
			if res := c.mustRecv().GetResult(); res != nil && res.GetCommandId() == id {
				return res
			}
		}
	}
	for {
		if res := c.mustRecv().GetResult(); res != nil && res.GetCommandId() == "1" {
			if len(res.GetListCharts().GetCharts()) != 1 {
				t.Fatalf("list %v", res)
			}
			break
		}
	}
	if res := get("3", "narky"); res.GetGetChart().GetTitle() != "Narky Chart p" {
		t.Fatalf("get %v", res)
	}
	if res := get("4", "nope"); res.GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
		t.Fatalf("unknown chart %v", res)
	}
	stats := func(id, user string) *kookboxv1.Result {
		c.send(&kookboxv1.Command{Id: id, Kind: &kookboxv1.Command_GetStats{GetStats: &kookboxv1.GetStats{Target: &kookboxv1.GetStats_UserId{UserId: user}}}})
		for {
			if res := c.mustRecv().GetResult(); res != nil && res.GetCommandId() == id {
				return res
			}
		}
	}
	want := &kookboxv1.GetStatsResult{Played: 1, Requested: 2, Skipped: 3, VotedOff: 4}
	if res := stats("5", "u1"); !proto.Equal(res.GetGetStats(), want) {
		t.Fatalf("stats %v", res)
	}
	if res := stats("6", "nope"); res.GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
		t.Fatalf("bad stats target %v", res)
	}
	ch.mu.Lock()
	defer ch.mu.Unlock()
	if ch.room != "r1" {
		t.Errorf("charts asked in %q", ch.room)
	}
}

type syncBuffer struct {
	mu sync.Mutex
	b  strings.Builder
}

func (s *syncBuffer) Write(p []byte) (int, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.b.Write(p)
}

func (s *syncBuffer) String() string {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.b.String()
}

func waitNoSessions(t *testing.T, gw *Gateway) {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		gw.mu.Lock()
		n := len(gw.sessions)
		gw.mu.Unlock()
		if n == 0 {
			return
		}
		time.Sleep(time.Millisecond)
	}
	t.Fatal("sessions did not end")
}

func TestAbnormalSessionEndIsLogged(t *testing.T) {
	var buf syncBuffer
	gw, url := newServer(t, Config{Hub: NoRooms{}, Log: slog.New(slog.NewTextHandler(&buf, nil))})

	clean := mustDial(t, userURL(url, "clean"))
	_ = clean.conn.Close(websocket.StatusNormalClosure, "")
	waitNoSessions(t, gw)
	if got := buf.String(); got != "" {
		t.Fatalf("clean close logged %q", got)
	}

	gaveUp := mustDial(t, userURL(url, "gaveup"))
	_ = gaveUp.conn.Close(websocket.StatusNormalClosure, "join timeout")
	waitNoSessions(t, gw)
	got := buf.String()
	for _, want := range []string{"session ended", "reason=gone", "join timeout", "user=gaveup"} {
		if !strings.Contains(got, want) {
			t.Fatalf("log %q lacks %q", got, want)
		}
	}
}

func TestPingIsAnsweredAheadOfQueuedCommands(t *testing.T) {
	room := newFakeRoom("r1")
	room.block = make(chan struct{})
	defer close(room.block)
	_, url := newServer(t, Config{Hub: fakeHub{"r1": room}})
	c := mustDial(t, userURL(url, "a"))
	c.join("j", "r1", "", 0)
	c.result()
	c.event()

	c.send(&kookboxv1.Command{Id: "slow", Kind: &kookboxv1.Command_Request{Request: &kookboxv1.Request{}}})
	c.send(&kookboxv1.Command{Id: "p", Kind: &kookboxv1.Command_Ping{Ping: &kookboxv1.Ping{}}})
	if res := c.result(); res.GetCommandId() != "p" || res.GetPing() == nil {
		t.Fatalf("want ping answer first, got %v", res)
	}
}

func TestSlowCommandsAreLoggedWithTheirQueueWait(t *testing.T) {
	var buf syncBuffer
	room := newFakeRoom("r1")
	room.block = make(chan struct{})
	_, url := newServer(t, Config{Hub: fakeHub{"r1": room}, Browser: &fakeBrowser{},
		Log: slog.New(slog.NewTextHandler(&buf, nil)), slowCommand: 50 * time.Millisecond})
	c := mustDial(t, userURL(url, "a"))
	c.join("j", "r1", "", 0)
	c.result()
	c.event()

	c.send(&kookboxv1.Command{Id: "slow", Kind: &kookboxv1.Command_Request{Request: &kookboxv1.Request{}}})
	c.send(&kookboxv1.Command{Id: "b", Kind: &kookboxv1.Command_Browse{Browse: &kookboxv1.Browse{}}})
	time.Sleep(100 * time.Millisecond)
	close(room.block)
	for _, id := range []string{"slow", "b"} {
		if res := c.result(); res.GetCommandId() != id {
			t.Fatalf("want %s, got %v", id, res)
		}
	}
	wants := []*regexp.Regexp{
		regexp.MustCompile(`"slow command" kind=request queued=\S+ took=[1-9]\d\dms user=a`),
		regexp.MustCompile(`"slow command" kind=browse queued=[1-9]\d\dms`),
	}
	got := ""
	for deadline := time.Now().Add(2 * time.Second); time.Now().Before(deadline); time.Sleep(5 * time.Millisecond) {
		if got = buf.String(); wants[0].MatchString(got) && wants[1].MatchString(got) {
			break
		}
	}
	for _, want := range wants {
		if !want.MatchString(got) {
			t.Errorf("log %q lacks %q", got, want)
		}
	}
	if strings.Contains(got, "kind=join_room") {
		t.Errorf("fast join logged: %q", got)
	}
}
