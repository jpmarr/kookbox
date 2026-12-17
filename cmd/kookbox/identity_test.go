package main

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/cookiejar"
	"net/http/httptest"
	"net/url"
	"path/filepath"
	"strings"
	"testing"
	"testing/fstest"
	"time"

	"github.com/coder/websocket"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/mixer"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/source/local"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func testAuth(t *testing.T, devAuth bool) (*store.Store, *auth.Service) {
	t.Helper()
	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	svc, err := auth.New(t.Context(), auth.Config{Store: st, DevAuth: devAuth, InsecureCookies: true, Logger: discard()})
	if err != nil {
		t.Fatal(err)
	}
	return st, svc
}

type identityServer struct {
	t     *testing.T
	srv   *httptest.Server
	st    *store.Store
	svc   *auth.Service
	owner *device
}

type device struct {
	t      *testing.T
	s      *identityServer
	client *http.Client
	userID string
}

func startIdentityServer(t *testing.T) *identityServer {
	t.Helper()
	t.Setenv("KOOKBOX_FFMPEG", filepath.Join(t.TempDir(), "no-ffmpeg"))
	st, svc := testAuth(t, false)
	main, err := st.EnsureRoom(t.Context(), room.DefaultSlug, "Main")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := st.CreateRoom(t.Context(), db.CreateRoomParams{Slug: "other", Name: "Other", CreatedAt: 1}); err != nil {
		t.Fatal(err)
	}
	for i := range 4 {
		if _, err := st.UpsertTrack(t.Context(), db.UpsertTrackParams{
			Source: "local", SourceRef: fmt.Sprintf("/m/%d.mp3", i), Title: fmt.Sprintf("Song %d", i), DurationMs: 60000, Now: 1,
		}); err != nil {
			t.Fatal(err)
		}
	}
	streams := mixer.NewStreams()
	rooms, stop, err := startRooms(t.Context(), discard(), st, streams, svc.Access(), svc.UserBanned, nil, nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(stop)
	t.Cleanup(svc.OnMemberChange(rooms.MemberChanged))
	mux, gw := newMux(fstest.MapFS{}, "dev", options{auth: svc, hub: rooms, searcher: &sourceSearcher{lib: local.New(st, ""), cat: newCatalog(st, discard(), local.New(st, ""), nil, nil), access: svc.Access()}})
	streams.Register(mux, svc.StreamGate(svc.RoomID))
	s := &identityServer{t: t, srv: httptest.NewServer(mux), st: st, svc: svc}
	t.Cleanup(s.srv.Close)
	t.Cleanup(func() { _ = gw.Shutdown(t.Context()) })

	token, ok, err := svc.Bootstrap(t.Context(), main.ID, false)
	if err != nil || !ok {
		t.Fatalf("bootstrap: %v %v", ok, err)
	}
	s.owner = s.join(token, "Olive")
	return s
}

func (s *identityServer) newDevice() *device {
	jar, _ := cookiejar.New(nil)
	return &device{t: s.t, s: s, client: &http.Client{Jar: jar, Timeout: 10 * time.Second}}
}

func (s *identityServer) join(token, name string) *device {
	s.t.Helper()
	d := s.newDevice()
	var out struct {
		UserID string `json:"userId"`
	}
	if code := d.call(http.MethodPost, "/api/join", map[string]string{"token": token, "name": name}, &out); code != http.StatusOK {
		s.t.Fatalf("join %s: %d", name, code)
	}
	d.userID = out.UserID
	return d
}

func (d *device) call(method, path string, body, out any) int {
	d.t.Helper()
	var rd *strings.Reader
	if body != nil {
		b, _ := json.Marshal(body)
		rd = strings.NewReader(string(b))
	} else {
		rd = strings.NewReader("")
	}
	req, _ := http.NewRequestWithContext(d.t.Context(), method, d.s.srv.URL+path, rd)
	if body != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	resp, err := d.client.Do(req)
	if err != nil {
		d.t.Fatal(err)
	}
	defer func() { _ = resp.Body.Close() }()
	if out != nil {
		_ = json.NewDecoder(resp.Body).Decode(out)
	}
	return resp.StatusCode
}

func (d *device) invite(role string) string {
	d.t.Helper()
	var out struct {
		Invite struct {
			Token string `json:"token"`
		} `json:"invite"`
	}
	if code := d.call(http.MethodPost, "/api/rooms/main/invites", map[string]any{"role": role, "ttlSeconds": 600}, &out); code != http.StatusCreated {
		d.t.Fatalf("invite %s: %d", role, code)
	}
	return out.Invite.Token
}

func (d *device) dial() (*websocket.Conn, int, error) {
	d.t.Helper()
	u, _ := url.Parse(d.s.srv.URL)
	h := http.Header{}
	for _, c := range d.client.Jar.Cookies(u) {
		h.Add("Cookie", c.Name+"="+c.Value)
	}
	conn, resp, err := websocket.Dial(d.t.Context(), wsURL(d.s.srv, ""), &websocket.DialOptions{HTTPHeader: h})
	status := 0
	if resp != nil {
		status = resp.StatusCode
		if resp.Body != nil {
			_ = resp.Body.Close()
		}
	}
	if conn != nil {
		d.t.Cleanup(func() { _ = conn.CloseNow() })
	}
	return conn, status, err
}

func (d *device) mustDial() *websocket.Conn {
	d.t.Helper()
	conn, status, err := d.dial()
	if err != nil {
		d.t.Fatalf("dial: %d %v", status, err)
	}
	return conn
}

func command(t *testing.T, conn *websocket.Conn, cmd *kookboxv1.Command) *kookboxv1.Result {
	t.Helper()
	send(t, conn, cmd)
	for {
		if r := receive(t, conn).GetResult(); r.GetCommandId() == cmd.GetId() {
			return r
		}
	}
}

func joinRoom(t *testing.T, conn *websocket.Conn, id, slug string) *kookboxv1.Result {
	t.Helper()
	return command(t, conn, &kookboxv1.Command{Id: id, Kind: &kookboxv1.Command_JoinRoom{JoinRoom: &kookboxv1.JoinRoom{RoomId: slug}}})
}

func setVolume(t *testing.T, conn *websocket.Conn, id string, v uint32) *kookboxv1.Result {
	t.Helper()
	return command(t, conn, &kookboxv1.Command{Id: id, Kind: &kookboxv1.Command_SetVolume{SetVolume: &kookboxv1.SetVolume{Volume: v}}})
}

const deniedCode = kookboxv1.ErrorCode_ERROR_CODE_DENIED

func TestInviteSessionAndWebSocketAuth(t *testing.T) {
	s := startIdentityServer(t)
	guest := s.join(s.owner.invite("listener"), "Gus")

	conn := guest.mustDial()
	if res := joinRoom(t, conn, "j", "main"); res.GetJoinRoom() == nil {
		t.Fatalf("guest join: %v", res)
	}
	if res := command(t, conn, &kookboxv1.Command{Id: "r", Kind: &kookboxv1.Command_Request{Request: &kookboxv1.Request{
		Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: "4"}},
	}}}); res.GetError() != nil && res.GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_CONFLICT {
		t.Fatalf("guest request: %v", res)
	}
	if res := setVolume(t, conn, "v1", 20); res.GetError().GetCode() != deniedCode {
		t.Fatalf("listener set the volume: %v", res)
	}
	if code := s.owner.call(http.MethodPut, "/api/rooms/main/members/"+guest.userID, map[string]any{"role": "dj"}, nil); code != http.StatusNoContent {
		t.Fatalf("promote: %d", code)
	}
	if res := setVolume(t, conn, "v2", 20); res.GetError() != nil {
		t.Fatalf("dj set the volume: %v", res)
	}
	if res := joinRoom(t, conn, "j2", "other"); res.GetError().GetCode() != deniedCode {
		t.Fatalf("non-member joined other: %v", res)
	}

	anon := s.newDevice()
	if _, status, err := anon.dial(); err == nil || status != http.StatusUnauthorized {
		t.Fatalf("anonymous dial: %d %v", status, err)
	}
}

func TestRevokedDeviceIsDisconnected(t *testing.T) {
	s := startIdentityServer(t)
	guest := s.join(s.owner.invite("listener"), "Gus")
	conn := guest.mustDial()
	if res := joinRoom(t, conn, "j", "main"); res.GetJoinRoom() == nil {
		t.Fatalf("join: %v", res)
	}

	var me struct {
		DeviceID string `json:"deviceId"`
	}
	guest.call(http.MethodGet, "/api/me", nil, &me)
	if code := s.owner.call(http.MethodDelete, "/api/users/"+guest.userID+"/devices/"+me.DeviceID, nil, nil); code != http.StatusNoContent {
		t.Fatalf("revoke: %d", code)
	}
	for {
		if _, _, err := conn.Read(t.Context()); err != nil {
			if code := websocket.CloseStatus(err); code != 4003 {
				t.Fatalf("close status %d (%v)", code, err)
			}
			break
		}
	}
	if _, status, err := guest.dial(); err == nil || status != http.StatusUnauthorized {
		t.Fatalf("revoked device redial: %d %v", status, err)
	}
	if code := guest.call(http.MethodGet, "/api/me", nil, nil); code != http.StatusUnauthorized {
		t.Fatalf("revoked device /api/me: %d", code)
	}
}

func TestRemovedMemberIsDisconnected(t *testing.T) {
	s := startIdentityServer(t)
	guest := s.join(s.owner.invite("listener"), "Gus")
	conn := guest.mustDial()
	joinRoom(t, conn, "j", "main")
	if code := s.owner.call(http.MethodDelete, "/api/rooms/main/members/"+guest.userID, nil, nil); code != http.StatusNoContent {
		t.Fatalf("remove: %d", code)
	}
	for {
		if _, _, err := conn.Read(t.Context()); err != nil {
			if code := websocket.CloseStatus(err); code != 4004 {
				t.Fatalf("close status %d (%v)", code, err)
			}
			break
		}
	}
	again := guest.mustDial()
	if res := joinRoom(t, again, "j", "main"); res.GetError().GetCode() != deniedCode {
		t.Fatalf("removed member rejoined: %v", res)
	}
}

func TestModeratorCannotBanOwner(t *testing.T) {
	s := startIdentityServer(t)
	mod := s.join(s.owner.invite("moderator"), "Mo")
	lis := s.join(s.owner.invite("listener"), "Lee")
	conn := mod.mustDial()
	joinRoom(t, conn, "j", "main")
	ban := func(id, user string) *kookboxv1.Result {
		return command(t, conn, &kookboxv1.Command{Id: id, Kind: &kookboxv1.Command_Ban{Ban: &kookboxv1.Ban{
			Target: &kookboxv1.BanTarget{Target: &kookboxv1.BanTarget_UserId{UserId: user}},
		}}})
	}
	if res := ban("b1", s.owner.userID); res.GetError().GetCode() != deniedCode {
		t.Fatalf("moderator banned the owner: %v", res)
	}
	if res := ban("b2", lis.userID); res.GetError() != nil {
		t.Fatalf("moderator banned a listener: %v", res)
	}
}

func TestStreamRoutesAreGated(t *testing.T) {
	s := startIdentityServer(t)
	guest := s.join(s.owner.invite("listener"), "Gus")
	get := func(d *device, path string) int {
		req, _ := http.NewRequestWithContext(t.Context(), http.MethodGet, s.srv.URL+path, nil)
		resp, err := d.client.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		_ = resp.Body.Close()
		return resp.StatusCode
	}
	anon := s.newDevice()
	if code := get(anon, "/rooms/main/stream.mp3"); code != http.StatusUnauthorized {
		t.Errorf("anonymous stream: %d", code)
	}
	if code := get(anon, "/rooms/main/stream/anchor?sid=x"); code != http.StatusUnauthorized {
		t.Errorf("anonymous anchor: %d", code)
	}
	if code := get(guest, "/rooms/main/stream.mp3"); code != http.StatusNotFound {
		t.Errorf("member past the gate (no mixer, so 404): %d", code)
	}
	var key struct{ Key string }
	if code := s.owner.call(http.MethodPost, "/api/rooms/main/stream-key", map[string]any{}, &key); code != http.StatusOK {
		t.Fatalf("rotate: %d", code)
	}
	if code := get(anon, "/rooms/main/stream.mp3?k="+key.Key); code != http.StatusNotFound {
		t.Errorf("stream key past the gate: %d", code)
	}
	s.owner.call(http.MethodPost, "/api/rooms/main/stream-key", map[string]any{}, nil)
	if code := get(anon, "/rooms/main/stream.mp3?k="+key.Key); code != http.StatusUnauthorized {
		t.Errorf("old stream key: %d", code)
	}
}
