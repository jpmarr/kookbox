package main

import (
	"net/http"
	"net/url"
	"path/filepath"
	"strings"
	"testing"

	"github.com/coder/websocket"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/store"
)

func fragment(t *testing.T, link, key string) string {
	t.Helper()
	u, err := url.Parse(link)
	if err != nil || !strings.HasPrefix(u.Fragment, key+"=") {
		t.Fatalf("link %q", link)
	}
	return strings.TrimPrefix(u.Fragment, key+"=")
}

func (s *identityServer) pairDisplay(approver *device) *device {
	s.t.Helper()
	kiosk := s.newDevice()
	var pair struct {
		Code      string `json:"code"`
		PollToken string `json:"pollToken"`
		URL       string `json:"url"`
	}
	if code := kiosk.call(http.MethodPost, "/api/display/pair", map[string]any{}, &pair); code != http.StatusOK {
		s.t.Fatalf("pair: %d", code)
	}
	var status struct{ Status, Room string }
	if code := kiosk.call(http.MethodPost, "/api/display/pair/claim", map[string]string{"pollToken": pair.PollToken}, &status); code != http.StatusAccepted || status.Status != "waiting" {
		s.t.Fatalf("early claim: %d %+v", code, status)
	}
	code := fragment(s.t, pair.URL, "c")
	if c := approver.call(http.MethodPost, "/api/display/pair/preview", map[string]string{"code": code}, nil); c != http.StatusOK {
		s.t.Fatalf("pair preview: %d", c)
	}
	if c := approver.call(http.MethodPost, "/api/display/pair/approve", map[string]string{"code": code, "room": "main"}, nil); c != http.StatusNoContent {
		s.t.Fatalf("approve: %d", c)
	}
	if c := kiosk.call(http.MethodPost, "/api/display/pair/claim", map[string]string{"pollToken": pair.PollToken}, &status); c != http.StatusOK || status.Room != "main" {
		s.t.Fatalf("claim: %d %+v", c, status)
	}
	if c := kiosk.call(http.MethodPost, "/api/display/pair/claim", map[string]string{"pollToken": pair.PollToken}, nil); c != http.StatusGone {
		s.t.Fatalf("second claim: %d", c)
	}
	return kiosk
}

func (d *device) joinCode() string {
	d.t.Helper()
	var c struct {
		URL string `json:"url"`
	}
	if code := d.call(http.MethodPost, "/api/rooms/main/join-code", map[string]any{}, &c); code != http.StatusOK {
		d.t.Fatalf("join code: %d", code)
	}
	return fragment(d.t, c.URL, "t")
}

func searchResult(t *testing.T, conn *websocket.Conn, id string) *kookboxv1.Result {
	t.Helper()
	return command(t, conn, &kookboxv1.Command{Id: id, Kind: &kookboxv1.Command_Search{Search: &kookboxv1.Search{Query: "Song"}}})
}

func TestDisplayPairingJoinCodeAndApproval(t *testing.T) {
	s := startIdentityServer(t)
	kiosk := s.pairDisplay(s.owner)
	if code := s.owner.call(http.MethodPut, "/api/rooms/main/join-settings", map[string]any{"mode": "rotating", "approval": true}, nil); code != http.StatusNoContent {
		t.Fatalf("settings: %d", code)
	}

	guest := s.newDevice()
	var joined struct {
		UserID  string `json:"userId"`
		Pending bool   `json:"pending"`
	}
	if code := guest.call(http.MethodPost, "/api/join", map[string]string{"token": kiosk.joinCode(), "name": "Gus", "avatar": "headphones:amber"}, &joined); code != http.StatusOK || !joined.Pending {
		t.Fatalf("join: %d %+v", code, joined)
	}
	guest.userID = joined.UserID
	conn := guest.mustDial()
	if res := joinRoom(t, conn, "j", "main"); res.GetError().GetCode() != deniedCode {
		t.Fatalf("pending user joined the room: %v", res)
	}
	if res := searchResult(t, conn, "s"); res.GetError().GetCode() != deniedCode {
		t.Fatalf("pending user searched: %v", res)
	}

	var reqs struct {
		Requests []struct {
			ID     string  `json:"id"`
			UserID string  `json:"userId"`
			Avatar *string `json:"avatar"`
		} `json:"requests"`
	}
	if code := s.owner.call(http.MethodGet, "/api/rooms/main/join-requests", nil, &reqs); code != http.StatusOK || len(reqs.Requests) != 1 ||
		reqs.Requests[0].UserID != guest.userID || *reqs.Requests[0].Avatar != "headphones:amber" {
		t.Fatalf("requests: %d %+v", code, reqs)
	}
	path := "/api/rooms/main/join-requests/" + guest.userID
	id := reqs.Requests[0].ID
	if code := s.owner.call(http.MethodPost, path, map[string]any{"approve": true, "id": "r_stale"}, nil); code != http.StatusConflict {
		t.Fatalf("approve with a stale id: %d", code)
	}
	if code := s.owner.call(http.MethodPost, path, map[string]any{"approve": true, "id": id}, nil); code != http.StatusNoContent {
		t.Fatalf("approve: %d", code)
	}
	if code := s.owner.call(http.MethodPost, path, map[string]any{"approve": false, "id": id}, nil); code != http.StatusConflict {
		t.Fatalf("stale deny: %d", code)
	}
	if res := joinRoom(t, conn, "j2", "main"); res.GetJoinRoom() == nil {
		t.Fatalf("approved user join: %v", res)
	}
	if res := searchResult(t, conn, "s2"); res.GetError() != nil {
		t.Fatalf("approved user search: %v", res)
	}
}

func (s *identityServer) selfPairDisplay(d *device) *device {
	s.t.Helper()
	u, _ := url.Parse(s.srv.URL)
	before := s.newDevice()
	before.userID = d.userID
	before.client.Jar.SetCookies(u, d.client.Jar.Cookies(u))
	var out struct{ Room string }
	if code := d.call(http.MethodPost, "/api/display/pair/self", map[string]any{"room": "main", "as": d.userID, "force": true}, &out); code != http.StatusOK || out.Room != "main" {
		s.t.Fatalf("self pair: %d %+v", code, out)
	}
	if code := before.call(http.MethodGet, "/api/me/devices", nil, nil); code != http.StatusUnauthorized {
		s.t.Fatalf("personal session after self pairing: %d", code)
	}
	return d
}

var pairings = []struct {
	name string
	pair func(s *identityServer, by *device) *device
}{
	{"qr", (*identityServer).pairDisplay},
	{"self", (*identityServer).selfPairDisplay},
}

func TestDisplayIsReadOnlyOverTheGateway(t *testing.T) {
	for _, p := range pairings {
		t.Run(p.name, func(t *testing.T) {
			s := startIdentityServer(t)
			s.assertReadOnlyDisplay(p.pair(s, s.join(s.owner.invite("moderator"), "Mo")))
		})
	}
}

func (s *identityServer) assertReadOnlyDisplay(kiosk *device) {
	t := s.t
	t.Helper()
	conn := kiosk.mustDial()
	if res := joinRoom(t, conn, "j", "other"); res.GetError().GetCode() != deniedCode {
		t.Fatalf("display joined another room: %v", res)
	}
	if res := joinRoom(t, conn, "j2", "main"); res.GetJoinRoom() == nil {
		t.Fatalf("display join: %v", res)
	}
	user := &kookboxv1.BanTarget{Target: &kookboxv1.BanTarget_UserId{UserId: s.owner.userID}}
	for _, cmd := range []*kookboxv1.Command{
		{Kind: &kookboxv1.Command_Search{Search: &kookboxv1.Search{Query: "Song"}}},
		{Kind: &kookboxv1.Command_Request{Request: &kookboxv1.Request{Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: "1"}}}}},
		{Kind: &kookboxv1.Command_Skip{Skip: &kookboxv1.Skip{EntryId: "1"}}},
		{Kind: &kookboxv1.Command_Vote{Vote: &kookboxv1.Vote{EntryId: "1", Choice: kookboxv1.VoteChoice_VOTE_CHOICE_SKIP}}},
		{Kind: &kookboxv1.Command_SetVolume{SetVolume: &kookboxv1.SetVolume{Volume: 10}}},
		{Kind: &kookboxv1.Command_SetTransport{SetTransport: &kookboxv1.SetTransport{Paused: true}}},
		{Kind: &kookboxv1.Command_Ban{Ban: &kookboxv1.Ban{Target: user}}},
		{Kind: &kookboxv1.Command_Unban{Unban: &kookboxv1.Unban{Target: user}}},
		{Kind: &kookboxv1.Command_SetRoomTimeZone{SetRoomTimeZone: &kookboxv1.SetRoomTimeZone{TimeZone: "UTC"}}},
	} {
		cmd.Id = "c"
		if res := command(t, conn, cmd); res.GetError().GetCode() != deniedCode {
			t.Errorf("display ran %T: %v", cmd.GetKind(), res)
		}
	}
	if code := kiosk.call(http.MethodPost, "/api/me/handoff", map[string]any{}, nil); code != http.StatusForbidden {
		t.Errorf("display handoff: %d", code)
	}
	var members struct {
		Members []struct {
			Name        string   `json:"name"`
			Role        string   `json:"role"`
			Permissions []string `json:"permissions"`
			Devices     []any    `json:"devices"`
		} `json:"members"`
	}
	if code := kiosk.call(http.MethodGet, "/api/rooms/main/members", nil, &members); code != http.StatusOK {
		t.Errorf("display members: %d", code)
	}
	for _, m := range members.Members {
		if m.Role != "" || len(m.Permissions) > 0 || len(m.Devices) > 0 {
			t.Errorf("display saw more than a name: %+v", m)
		}
	}
	if code := kiosk.call(http.MethodGet, "/api/rooms/other/members", nil, nil); code != http.StatusForbidden {
		t.Errorf("display other room's members: %d", code)
	}
}

func TestHandoffEndToEnd(t *testing.T) {
	s := startIdentityServer(t)
	var h struct {
		URL string `json:"url"`
	}
	if code := s.owner.call(http.MethodPost, "/api/me/handoff", map[string]any{}, &h); code != http.StatusOK {
		t.Fatalf("handoff: %d", code)
	}
	tok := fragment(t, h.URL, "t")
	other := s.join(s.owner.invite("listener"), "Lee")
	if code := other.call(http.MethodPost, "/api/handoff", map[string]any{"token": tok, "label": "Phone", "as": other.userID, "replace": false}, nil); code != http.StatusConflict {
		t.Fatalf("replace guard: %d", code)
	}
	phone := s.newDevice()
	var pv struct{ Name string }
	if code := phone.call(http.MethodPost, "/api/handoff/preview", map[string]string{"token": tok}, &pv); code != http.StatusOK || pv.Name != "Olive" {
		t.Fatalf("preview: %d %+v", code, pv)
	}
	var out struct {
		UserID string `json:"userId"`
	}
	if code := phone.call(http.MethodPost, "/api/handoff", map[string]any{"token": tok, "label": "Phone"}, &out); code != http.StatusOK || out.UserID != s.owner.userID {
		t.Fatalf("redeem: %d %+v", code, out)
	}
	phone.userID = out.UserID
	if code := s.newDevice().call(http.MethodPost, "/api/handoff", map[string]any{"token": tok}, nil); code != http.StatusGone {
		t.Fatalf("second use: %d", code)
	}
	conn := phone.mustDial()
	if res := joinRoom(t, conn, "j", "main"); res.GetJoinRoom() == nil {
		t.Fatalf("handed-off device join: %v", res)
	}
}

func TestAdminLinkOnALiveStore(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "kookbox.db")
	if _, err := adminLink(t.Context(), path, "main"); err == nil {
		t.Fatal("admin link created a database")
	}
	st, err := store.Open(t.Context(), path)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = st.Close() }()
	if _, err := st.EnsureRoom(t.Context(), room.DefaultSlug, "Main"); err != nil {
		t.Fatal(err)
	}
	svc, err := auth.New(t.Context(), auth.Config{Store: st, InsecureCookies: true, Logger: discard()})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := adminLink(t.Context(), path, "nope"); err == nil {
		t.Fatal("admin link for an unknown room")
	}
	for _, name := range []string{"First", "Second"} {
		p, err := adminLink(t.Context(), path, "main")
		link := "https://kook.example" + p
		if err != nil || !strings.HasPrefix(link, "https://kook.example/join#t=") {
			t.Fatalf("link %q %v", link, err)
		}
		j, err := svc.Redeem(t.Context(), auth.Redemption{Token: fragment(t, link, "t"), Name: name})
		if err != nil || !j.Principal.ServerOwner {
			t.Fatalf("redeem %s: %+v %v", name, j, err)
		}
	}
}

func TestBanningThePairerDisconnectsTheDisplay(t *testing.T) {
	for _, p := range pairings {
		t.Run(p.name, func(t *testing.T) {
			s := startIdentityServer(t)
			mod := s.join(s.owner.invite("moderator"), "Mo")
			s.assertBanEndsDisplay(mod, p.pair(s, mod))
		})
	}
}

func (s *identityServer) assertBanEndsDisplay(mod, kiosk *device) {
	t := s.t
	t.Helper()
	conn := kiosk.mustDial()
	if res := joinRoom(t, conn, "j", "main"); res.GetJoinRoom() == nil {
		t.Fatalf("display join: %v", res)
	}
	owner := s.owner.mustDial()
	joinRoom(t, owner, "j", "main")
	if res := command(t, owner, &kookboxv1.Command{Id: "b", Kind: &kookboxv1.Command_Ban{Ban: &kookboxv1.Ban{
		Target: &kookboxv1.BanTarget{Target: &kookboxv1.BanTarget_UserId{UserId: mod.userID}},
	}}}); res.GetError() != nil {
		t.Fatalf("ban: %v", res)
	}
	for {
		if _, _, err := conn.Read(t.Context()); err != nil {
			if code := websocket.CloseStatus(err); code != 4003 {
				t.Fatalf("close status %d (%v)", code, err)
			}
			break
		}
	}
	if code := kiosk.call(http.MethodGet, "/api/me", nil, nil); code != http.StatusUnauthorized {
		t.Errorf("display of a banned pairer: %d", code)
	}
}

func TestSelfPairDisplayEndToEnd(t *testing.T) {
	s := startIdentityServer(t)
	lis := s.join(s.owner.invite("listener"), "Lee")
	if code := lis.call(http.MethodPost, "/api/display/pair/self", map[string]any{"room": "main", "as": lis.userID, "force": true}, nil); code != http.StatusForbidden {
		t.Errorf("listener self paired: %d", code)
	}
	var conflict struct {
		LastSignIn bool `json:"lastSignIn"`
	}
	if code := s.owner.call(http.MethodPost, "/api/display/pair/self", map[string]any{"room": "main", "as": s.owner.userID}, &conflict); code != http.StatusConflict || !conflict.LastSignIn {
		t.Fatalf("unforced last sign-in: %d %+v", code, conflict)
	}
	personal := s.owner.mustDial()
	joinRoom(t, personal, "j", "main")
	kiosk := s.selfPairDisplay(s.owner)
	for {
		if _, _, err := personal.Read(t.Context()); err != nil {
			if code := websocket.CloseStatus(err); code != 4003 {
				t.Fatalf("personal connection close status %d (%v)", code, err)
			}
			break
		}
	}
	var me struct {
		Display *struct{ Room string } `json:"display"`
	}
	if code := kiosk.call(http.MethodGet, "/api/me", nil, &me); code != http.StatusOK || me.Display == nil || me.Display.Room != "main" {
		t.Fatalf("me after self pairing: %d %+v", code, me)
	}
	conn := kiosk.mustDial()
	if res := joinRoom(t, conn, "j", "main"); res.GetJoinRoom() == nil {
		t.Fatalf("display join: %v", res)
	}
}
