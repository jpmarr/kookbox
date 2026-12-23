package gateway

import (
	"context"
	"net/http"
	"sync"
	"testing"
	"time"

	"github.com/coder/websocket"
	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/protocol"
)

const ringSize = 64

type fakeHub map[string]*fakeRoom

func (h fakeHub) Room(id string) (Room, error) {
	if r, ok := h[id]; ok {
		return r, nil
	}
	return nil, ErrNoRoom
}

type fakeRoom struct {
	id    string
	epoch string

	mu       sync.Mutex
	seq      uint64
	ring     []*kookboxv1.Event
	subs     map[Subscription]bool
	left     []Subscription
	reject   *kookboxv1.Error
	requests []auth.Principal
	skips    []string
	votes    []*kookboxv1.Vote
	controls []proto.Message
	deny     *kookboxv1.Error
	block    chan struct{}
	windows  []bool
}

func newFakeRoom(id string) *fakeRoom {
	return &fakeRoom{id: id, epoch: "ep-" + id, subs: map[Subscription]bool{}}
}

func (f *fakeRoom) Join(sub Subscription, epoch string, lastSeq uint64) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.windows = append(f.windows, sub.PolicyWindows())
	if f.reject != nil {
		sub.Joined(nil, f.reject)
		return
	}
	oldest := f.seq - uint64(len(f.ring))
	resumed := epoch == f.epoch && lastSeq > 0 && lastSeq <= f.seq && lastSeq >= oldest &&
		int(f.seq-lastSeq) <= sub.ReplayBudget()
	if !sub.Joined(&kookboxv1.JoinRoomResult{Epoch: f.epoch, Seq: f.seq, Resumed: resumed}, nil) {
		return
	}
	if resumed {
		for _, ev := range f.ring[len(f.ring)-int(f.seq-lastSeq):] {
			if !sub.Deliver(ev) {
				return
			}
		}
	} else if !sub.Deliver(&kookboxv1.Event{
		RoomId: f.id, Seq: f.seq,
		Body: &kookboxv1.Event_Snapshot{Snapshot: &kookboxv1.Snapshot{Epoch: f.epoch}},
	}) {
		return
	}
	f.subs[sub] = true
}

func (f *fakeRoom) Leave(sub Subscription) {
	f.mu.Lock()
	defer f.mu.Unlock()
	delete(f.subs, sub)
	f.left = append(f.left, sub)
}

func (f *fakeRoom) Request(ctx context.Context, p auth.Principal, _ *kookboxv1.Request) (*kookboxv1.RequestResult, *kookboxv1.Error) {
	if f.block != nil {
		select {
		case <-f.block:
		case <-ctx.Done():
		}
	}
	f.mu.Lock()
	defer f.mu.Unlock()
	f.requests = append(f.requests, p)
	return &kookboxv1.RequestResult{EntryIds: []string{"entry-1"}}, nil
}

func (f *fakeRoom) Skip(_ context.Context, _ auth.Principal, req *kookboxv1.Skip) (*kookboxv1.SkipResult, *kookboxv1.Error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.skips = append(f.skips, req.GetEntryId())
	if f.deny != nil {
		return nil, f.deny
	}
	return &kookboxv1.SkipResult{}, nil
}

func (f *fakeRoom) ClearDedication(_ context.Context, _ auth.Principal, _ *kookboxv1.ClearDedication) (*kookboxv1.ClearDedicationResult, *kookboxv1.Error) {
	return &kookboxv1.ClearDedicationResult{}, nil
}

func (f *fakeRoom) Vote(_ context.Context, _ auth.Principal, req *kookboxv1.Vote) (*kookboxv1.VoteResult, *kookboxv1.Error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.votes = append(f.votes, req)
	if f.deny != nil {
		return nil, f.deny
	}
	return &kookboxv1.VoteResult{Started: true}, nil
}

func control[Res any](f *fakeRoom, req proto.Message, ok *Res) (*Res, *kookboxv1.Error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.controls = append(f.controls, req)
	if f.deny != nil {
		return nil, f.deny
	}
	return ok, nil
}

func (f *fakeRoom) SetTransport(_ context.Context, _ auth.Principal, req *kookboxv1.SetTransport) (*kookboxv1.SetTransportResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.SetTransportResult{})
}

func (f *fakeRoom) SetVolume(_ context.Context, _ auth.Principal, req *kookboxv1.SetVolume) (*kookboxv1.SetVolumeResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.SetVolumeResult{})
}

func (f *fakeRoom) Ban(_ context.Context, _ auth.Principal, req *kookboxv1.Ban) (*kookboxv1.BanResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.BanResult{})
}

func (f *fakeRoom) Unban(_ context.Context, _ auth.Principal, req *kookboxv1.Unban) (*kookboxv1.UnbanResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.UnbanResult{})
}

func (f *fakeRoom) SetPolicy(_ context.Context, _ auth.Principal, req *kookboxv1.SetPolicy) (*kookboxv1.SetPolicyResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.SetPolicyResult{})
}

func (f *fakeRoom) SetRoomTimeZone(_ context.Context, _ auth.Principal, req *kookboxv1.SetRoomTimeZone) (*kookboxv1.SetRoomTimeZoneResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.SetRoomTimeZoneResult{})
}

func (f *fakeRoom) UpdateRoomTheme(_ context.Context, _ auth.Principal, req *kookboxv1.UpdateRoomTheme) (*kookboxv1.UpdateRoomThemeResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.UpdateRoomThemeResult{})
}

func (f *fakeRoom) ListSavedThemes(_ context.Context, _ auth.Principal, req *kookboxv1.ListSavedThemes) (*kookboxv1.ListSavedThemesResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.ListSavedThemesResult{})
}

func (f *fakeRoom) SaveTheme(_ context.Context, _ auth.Principal, req *kookboxv1.SaveTheme) (*kookboxv1.SaveThemeResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.SaveThemeResult{})
}

func (f *fakeRoom) RenameSavedTheme(_ context.Context, _ auth.Principal, req *kookboxv1.RenameSavedTheme) (*kookboxv1.RenameSavedThemeResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.RenameSavedThemeResult{})
}

func (f *fakeRoom) DeleteSavedTheme(_ context.Context, _ auth.Principal, req *kookboxv1.DeleteSavedTheme) (*kookboxv1.DeleteSavedThemeResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.DeleteSavedThemeResult{})
}

func (f *fakeRoom) PutRoomEvent(_ context.Context, _ auth.Principal, req *kookboxv1.PutRoomEvent) (*kookboxv1.PutRoomEventResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.PutRoomEventResult{})
}

func (f *fakeRoom) DeleteRoomEvent(_ context.Context, _ auth.Principal, req *kookboxv1.DeleteRoomEvent) (*kookboxv1.DeleteRoomEventResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.DeleteRoomEventResult{})
}

func (f *fakeRoom) ListRoomEvents(_ context.Context, _ auth.Principal, req *kookboxv1.ListRoomEvents) (*kookboxv1.ListRoomEventsResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.ListRoomEventsResult{})
}

func (f *fakeRoom) GetPolicies(_ context.Context, _ auth.Principal, req *kookboxv1.GetPolicies) (*kookboxv1.GetPoliciesResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.GetPoliciesResult{})
}

func (f *fakeRoom) GetRoomTagFilter(_ context.Context, _ auth.Principal, req *kookboxv1.GetRoomTagFilter) (*kookboxv1.RoomTagFilterResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.RoomTagFilterResult{})
}

func (f *fakeRoom) SetRoomTagFilter(_ context.Context, _ auth.Principal, req *kookboxv1.SetRoomTagFilter) (*kookboxv1.RoomTagFilterResult, *kookboxv1.Error) {
	return control(f, req, &kookboxv1.RoomTagFilterResult{Only: req.GetOnly(), Never: req.GetNever()})
}

func (f *fakeRoom) publish(body func(*kookboxv1.Event)) *kookboxv1.Event {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.seq++
	ev := &kookboxv1.Event{RoomId: f.id, Seq: f.seq}
	if body != nil {
		body(ev)
	} else {
		ev.Body = &kookboxv1.Event_QueueChanged{QueueChanged: &kookboxv1.QueueChanged{}}
	}
	f.ring = append(f.ring, ev)
	if len(f.ring) > ringSize {
		f.ring = f.ring[1:]
	}
	for sub := range f.subs {
		if !sub.Deliver(ev) {
			delete(f.subs, sub)
		}
	}
	return ev
}

func (f *fakeRoom) subCount() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.subs)
}

func (f *fakeRoom) leftCount() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.left)
}

type client struct {
	t    *testing.T
	conn *websocket.Conn
	ctx  context.Context
}

func dial(t *testing.T, url string, header http.Header) (*client, int, error) {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	t.Cleanup(cancel)
	conn, resp, err := websocket.Dial(ctx, url, &websocket.DialOptions{HTTPHeader: header})
	status := 0
	if resp != nil {
		status = resp.StatusCode
		if resp.Body != nil {
			_ = resp.Body.Close()
		}
	}
	if err != nil {
		return nil, status, err
	}
	conn.SetReadLimit(1 << 20)
	t.Cleanup(func() { _ = conn.CloseNow() })
	return &client{t: t, conn: conn, ctx: ctx}, status, nil
}

func mustDial(t *testing.T, url string) *client {
	t.Helper()
	c, _, err := dial(t, url, nil)
	if err != nil {
		t.Fatal(err)
	}
	return c
}

func (c *client) sendEnvelope(env *kookboxv1.Envelope) {
	c.t.Helper()
	data, err := proto.Marshal(env)
	if err != nil {
		c.t.Fatal(err)
	}
	if err := c.conn.Write(c.ctx, websocket.MessageBinary, data); err != nil {
		c.t.Fatal(err)
	}
}

func (c *client) send(cmd *kookboxv1.Command) {
	c.t.Helper()
	c.sendEnvelope(&kookboxv1.Envelope{Protocol: protocol.Version, Body: &kookboxv1.Envelope_Command{Command: cmd}})
}

func (c *client) join(id, room, epoch string, lastSeq uint64) {
	c.t.Helper()
	c.send(&kookboxv1.Command{Id: id, Kind: &kookboxv1.Command_JoinRoom{JoinRoom: &kookboxv1.JoinRoom{RoomId: room, Epoch: epoch, LastSeq: lastSeq}}})
}

func (c *client) recv() (*kookboxv1.Envelope, error) {
	_, data, err := c.conn.Read(c.ctx)
	if err != nil {
		return nil, err
	}
	env := &kookboxv1.Envelope{}
	return env, proto.Unmarshal(data, env)
}

func (c *client) mustRecv() *kookboxv1.Envelope {
	c.t.Helper()
	env, err := c.recv()
	if err != nil {
		c.t.Fatal(err)
	}
	return env
}

func (c *client) result() *kookboxv1.Result {
	c.t.Helper()
	env := c.mustRecv()
	if env.GetResult() == nil {
		c.t.Fatalf("want Result, got %v", env)
	}
	return env.GetResult()
}

func (c *client) event() *kookboxv1.Event {
	c.t.Helper()
	env := c.mustRecv()
	if env.GetEvent() == nil {
		c.t.Fatalf("want Event, got %v", env)
	}
	return env.GetEvent()
}

func (c *client) closeStatus() websocket.StatusCode {
	c.t.Helper()
	for {
		if _, err := c.recv(); err != nil {
			return websocket.CloseStatus(err)
		}
	}
}
