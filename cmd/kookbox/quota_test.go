package main

import (
	"fmt"
	"testing"
	"time"

	"github.com/coder/websocket"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

// exchange sends cmd and returns its result and the policy windows that arrived first.
func exchange(t *testing.T, conn *websocket.Conn, cmd *kookboxv1.Command) (*kookboxv1.Result, []*kookboxv1.PolicyWindow) {
	t.Helper()
	send(t, conn, cmd)
	var windows []*kookboxv1.PolicyWindow
	for {
		env := receive(t, conn)
		if pw := env.GetEvent().GetPolicyWindow(); pw != nil {
			windows = append(windows, pw)
		}
		if r := env.GetResult(); r.GetCommandId() == cmd.GetId() {
			return r, windows
		}
	}
}

// joinForWindows joins a room asking for policy windows; it returns the playing track id and the first window.
func joinForWindows(t *testing.T, conn *websocket.Conn, slug string) (playing string, first *kookboxv1.PolicyWindow) {
	t.Helper()
	res := command(t, conn, &kookboxv1.Command{Id: "j", Kind: &kookboxv1.Command_JoinRoom{JoinRoom: &kookboxv1.JoinRoom{RoomId: slug, PolicyWindows: true}}})
	if res.GetJoinRoom() == nil {
		t.Fatalf("join: %v", res)
	}
	for {
		ev := receive(t, conn).GetEvent()
		if snap := ev.GetSnapshot(); snap != nil {
			playing = snap.GetNowPlaying().GetTrack().GetRef().GetId()
		}
		if pw := ev.GetPolicyWindow(); pw != nil {
			if ev.GetSeq() != 0 {
				t.Fatalf("policy window with seq %d", ev.GetSeq())
			}
			return playing, pw
		}
	}
}

func requestWindow(pw *kookboxv1.PolicyWindow) *kookboxv1.PermissionWindow {
	for _, w := range pw.GetWindows() {
		if w.GetPermission() == "request_track" {
			return w
		}
	}
	return nil
}

func requestTrack(id, track string) *kookboxv1.Command {
	return &kookboxv1.Command{Id: id, Kind: &kookboxv1.Command_Request{Request: &kookboxv1.Request{
		Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: track}},
	}}}
}

func setListenerPolicy(id, legacy string) *kookboxv1.Command {
	return &kookboxv1.Command{Id: id, Kind: &kookboxv1.Command_SetPolicy{SetPolicy: &kookboxv1.SetPolicy{
		Permission: "request_track",
		Scope:      &kookboxv1.SetPolicy_Role{Role: "listener"},
		Change:     &kookboxv1.SetPolicy_Legacy{Legacy: legacy},
	}}}
}

func TestQuotaPolicyEndToEnd(t *testing.T) {
	s := startIdentityServer(t)
	lee := s.join(s.owner.invite("listener"), "Lee")

	owner := s.owner.mustDial()
	joinRoom(t, owner, "j", "main")
	if res := command(t, owner, setListenerPolicy("p1", ";;allow,2,60")); res.GetSetPolicy() == nil {
		t.Fatalf("set policy: %v", res)
	}

	conn := lee.mustDial()
	playing, pw := joinForWindows(t, conn, "main")
	if w := requestWindow(pw); !w.GetAllowed() || w.GetRemaining() != 2 || w.GetLimit() != 2 || w.GetWindowMinutes() != 60 {
		t.Fatalf("first window %v", w)
	}
	var free []string
	for i := 1; len(free) < 3; i++ {
		if id := fmt.Sprint(i); id != playing {
			free = append(free, id)
		}
	}

	start := time.Now()
	for i, track := range free[:2] {
		res, windows := exchange(t, conn, requestTrack(fmt.Sprintf("r%d", i), track))
		if res.GetError() != nil {
			t.Fatalf("request %s: %v", track, res)
		}
		if len(windows) != 1 || requestWindow(windows[0]).GetRemaining() != uint32(1-i) {
			t.Fatalf("windows after request %d: %v", i, windows)
		}
	}
	res, _ := exchange(t, conn, requestTrack("r3", free[2]))
	e := res.GetError()
	retry := time.UnixMilli(e.GetRetryAtUnixMs())
	if e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_QUOTA || retry.Before(start.Add(59*time.Minute)) || retry.After(time.Now().Add(time.Hour+time.Millisecond)) {
		t.Fatalf("third request: %v (retry in %v)", e, time.Until(retry))
	}

	send(t, owner, setListenerPolicy("p2", ";;deny"))
	for {
		if pw := receive(t, conn).GetEvent().GetPolicyWindow(); pw != nil {
			if w := requestWindow(pw); w.GetAllowed() || w.GetLimited() || w.RetryAtUnixMs != nil {
				t.Fatalf("closed window %v", w)
			}
			break
		}
	}
	if res, _ := exchange(t, conn, requestTrack("r4", free[2])); res.GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_QUOTA {
		t.Fatalf("closed request: %v", res)
	}

	if code := s.owner.call("PUT", "/api/rooms/main/members/"+lee.userID, map[string]any{"role": "dj"}, nil); code != 204 {
		t.Fatalf("promote: %d", code)
	}
	for {
		if pw := receive(t, conn).GetEvent().GetPolicyWindow(); pw != nil {
			if w := requestWindow(pw); !w.GetAllowed() || w.GetLimited() {
				t.Fatalf("a promoted dj still has the listener policy: %v", w)
			}
			break
		}
	}
}
