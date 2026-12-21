package auth

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"mime"
	"net/http"
	"net/url"
	"strings"
	"time"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store/db"
)

const maxBody = 4 << 10

// Handler serves the /api identity endpoints.
func (s *Service) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("POST /api/join", s.serveJoin)
	mux.HandleFunc("POST /api/join/preview", s.servePreviewInvite)
	mux.HandleFunc("GET /api/me", s.serveMe)
	mux.HandleFunc("GET /api/avatars", serveAvatars)
	mux.Handle("DELETE /api/session", s.authed(true, s.serveSignOut))
	mux.Handle("POST /api/me/handoff", s.signedIn(s.serveCreateHandoff))
	mux.HandleFunc("POST /api/handoff/preview", s.servePreviewHandoff)
	mux.HandleFunc("POST /api/handoff", s.serveRedeemHandoff)
	mux.HandleFunc("POST /api/display/pair", s.serveStartPairing)
	mux.Handle("POST /api/display/pair/preview", s.signedIn(s.servePreviewPairing))
	mux.Handle("POST /api/display/pair/approve", s.signedIn(s.serveApprovePairing))
	mux.HandleFunc("POST /api/display/pair/claim", s.serveClaimPairing)
	mux.Handle("POST /api/rooms/{room}/join-code", s.roomRoute(true, s.serveJoinCode))
	mux.Handle("GET /api/rooms/{room}/join-settings", s.inRoom(s.serveGetJoinSettings))
	mux.Handle("PUT /api/rooms/{room}/join-settings", s.inRoom(s.serveSetJoinSettings))
	mux.Handle("GET /api/rooms/{room}/join-requests", s.inRoom(s.serveListJoinRequests))
	mux.Handle("POST /api/rooms/{room}/join-requests/{user}", s.inRoom(s.serveDecideJoinRequest))
	mux.Handle("POST /api/me/passkeys/register/begin", s.signedIn(s.serveBeginPasskeyRegistration))
	mux.Handle("POST /api/me/passkeys/register/finish", s.signedIn(s.serveFinishPasskeyRegistration))
	mux.Handle("GET /api/me/passkeys", s.signedIn(s.serveListPasskeys))
	mux.Handle("PUT /api/me/passkeys/{passkey}", s.signedIn(s.serveRenamePasskey))
	mux.Handle("DELETE /api/me/passkeys/{passkey}", s.signedIn(s.serveRemovePasskey))
	mux.HandleFunc("POST /api/passkey/begin", s.serveBeginPasskeySignIn)
	mux.HandleFunc("POST /api/passkey/finish", s.servePasskeySignIn)
	mux.Handle("PUT /api/me/profile", s.signedIn(s.serveUpdateProfile))
	mux.Handle("POST /api/me/picture", s.signedIn(s.serveSetPicture))
	mux.Handle("DELETE /api/me/picture", s.signedIn(s.serveRemoveMyPicture))
	mux.Handle("DELETE /api/rooms/{room}/members/{user}/picture", s.inRoom(s.serveRemoveMemberPicture))
	mux.Handle("GET /api/me/devices", s.signedIn(s.serveMyDevices))
	mux.Handle("DELETE /api/me/devices/{device}", s.signedIn(s.serveRevokeMyDevice))
	mux.Handle("DELETE /api/users/{user}/devices/{device}", s.signedIn(s.serveRevokeUserDevice))
	mux.Handle("GET /api/rooms/{room}/invites", s.inRoom(s.serveListInvites))
	mux.Handle("POST /api/rooms/{room}/invites", s.inRoom(s.serveCreateInvite))
	mux.Handle("DELETE /api/rooms/{room}/invites/{invite}", s.inRoom(s.serveRevokeInvite))
	mux.Handle("GET /api/rooms/{room}/members", s.roomRoute(true, s.serveListMembers))
	mux.Handle("PUT /api/rooms/{room}/members/{user}", s.inRoom(s.serveSetMember))
	mux.Handle("DELETE /api/rooms/{room}/members/{user}", s.inRoom(s.serveRemoveMember))
	mux.Handle("POST /api/rooms/{room}/stream-key", s.inRoom(s.serveRotateStreamKey))
	if s.cfg.DevAuth {
		mux.HandleFunc("POST /api/dev/session", s.serveDevSignIn)
	}
	return http.NewCrossOriginProtection().Handler(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		if (r.Method == http.MethodPost || r.Method == http.MethodPut) && !isJSON(r) {
			writeError(w, http.StatusUnsupportedMediaType, "want application/json")
			return
		}
		mux.ServeHTTP(w, r)
	}))
}

func isJSON(r *http.Request) bool {
	mt, _, _ := mime.ParseMediaType(r.Header.Get("Content-Type"))
	return mt == "application/json"
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

func writeError(w http.ResponseWriter, status int, msg string) {
	writeJSON(w, status, map[string]string{"error": msg})
}

func (s *Service) fail(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, ErrUnauthenticated):
		writeError(w, http.StatusUnauthorized, "sign in first")
	case errors.Is(err, ErrRateLimited):
		writeError(w, http.StatusTooManyRequests, "too many attempts; try again shortly")
	case errors.Is(err, ErrForbidden):
		writeError(w, http.StatusForbidden, "not allowed")
	case errors.Is(err, ErrNotFound):
		writeError(w, http.StatusNotFound, "not found")
	case errors.Is(err, ErrInvalid):
		writeError(w, http.StatusBadRequest, "invalid request")
	case errors.Is(err, ErrInviteInvalid):
		writeError(w, http.StatusGone, "this link has expired, been used up or been revoked")
	case errors.Is(err, ErrPasskeyInvalid):
		writeError(w, http.StatusBadRequest, "passkey not recognised; try again")
	case errors.Is(err, ErrConflict):
		writeError(w, http.StatusConflict, "this has changed in the meantime; reload")
	default:
		s.cfg.Logger.Error("auth request failed", "err", err)
		writeError(w, http.StatusInternalServerError, "internal error")
	}
}

func decode(w http.ResponseWriter, r *http.Request, v any) error {
	r.Body = http.MaxBytesReader(w, r.Body, maxBody)
	if err := json.NewDecoder(r.Body).Decode(v); err != nil {
		return ErrInvalid
	}
	return nil
}

type principalHandler func(w http.ResponseWriter, r *http.Request, p Principal)

type roomHandler func(w http.ResponseWriter, r *http.Request, p Principal, roomID int64)

func (s *Service) signedIn(h principalHandler) http.Handler { return s.authed(false, h) }

// authed admits a signed-in caller; display sessions only when display is set.
func (s *Service) authed(display bool, h principalHandler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		p, err := s.Authenticate(w, r)
		if err != nil {
			s.fail(w, err)
			return
		}
		if p.Display != 0 && !display {
			s.fail(w, ErrForbidden)
			return
		}
		if r.Method != http.MethodGet && !s.actions.allow("user:"+p.UserID, s.now()) {
			s.fail(w, ErrRateLimited)
			return
		}
		h(w, r, p)
	})
}

func (s *Service) inRoom(h roomHandler) http.Handler { return s.roomRoute(false, h) }

// MemberGate admits signed-in devices, displays included, whose user still belongs to some room.
// Responses are no-store unless h says otherwise.
func (s *Service) MemberGate(h http.Handler) http.Handler {
	gate := s.authed(true, func(w http.ResponseWriter, r *http.Request, p Principal) {
		if !s.access.InAnyRoom(p.UserID) {
			s.fail(w, ErrForbidden)
			return
		}
		h.ServeHTTP(w, r)
	})
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		gate.ServeHTTP(w, r)
	})
}

func (s *Service) roomRoute(display bool, h roomHandler) http.Handler {
	return s.authed(display, func(w http.ResponseWriter, r *http.Request, p Principal) {
		id, err := s.RoomID(r.Context(), r.PathValue("room"))
		if err != nil {
			s.fail(w, err)
			return
		}
		h(w, r, p, id)
	})
}

// RoomID resolves a room slug.
func (s *Service) RoomID(ctx context.Context, slug string) (int64, error) {
	row, err := s.st.GetRoomBySlug(ctx, slug)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, ErrNotFound
	}
	return row.ID, err
}

func (s *Service) optional(w http.ResponseWriter, r *http.Request) (*Principal, error) {
	if !hasSessionCookie(r) {
		return nil, nil
	}
	p, err := s.cookieSession(w, r, s.now())
	if errors.Is(err, ErrUnauthenticated) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &p, nil
}

func (s *Service) serveJoin(w http.ResponseWriter, r *http.Request) {
	if !s.joins.allow("ip:"+ClientIP(r, s.cfg.TrustedProxies), s.now()) {
		s.fail(w, ErrRateLimited)
		return
	}
	var body struct {
		Token  string `json:"token"`
		Name   string `json:"name"`
		Label  string `json:"label"`
		As     string `json:"as"`
		Avatar string `json:"avatar"`
	}
	if err := decode(w, r, &body); err != nil {
		s.fail(w, err)
		return
	}
	who, err := s.optional(w, r)
	if err != nil {
		s.fail(w, err)
		return
	}
	if who != nil && who.Display != 0 {
		s.fail(w, ErrForbidden)
		return
	}
	if signedInAs(who) != body.As {
		writeError(w, http.StatusConflict, "you are signed in as someone else now; reload the link")
		return
	}
	j, err := s.Redeem(r.Context(), Redemption{Token: body.Token, Name: body.Name, Label: body.Label, Avatar: body.Avatar, Existing: who})
	if err != nil {
		s.fail(w, err)
		return
	}
	if j.Token != "" {
		s.setCookie(w, r, j.Token, int(sessionTTL.Seconds()))
	}
	slug, err := s.st.GetRoomSlug(r.Context(), j.RoomID)
	if err != nil {
		s.cfg.Logger.Warn("room slug lookup failed", "room", j.RoomID, "err", err)
	}
	var avatar *string
	if a := s.access.Avatar(j.Principal.UserID); a != "" {
		avatar = &a
	}
	writeJSON(w, http.StatusOK, map[string]any{"userId": j.Principal.UserID, "name": j.Principal.Name, "avatar": avatar, "room": slug, "pending": j.Pending})
}

func signedInAs(p *Principal) string {
	if p == nil {
		return ""
	}
	return p.UserID
}

func (s *Service) serveMe(w http.ResponseWriter, r *http.Request) {
	p, err := s.Authenticate(w, r)
	if errors.Is(err, ErrUnauthenticated) {
		body := map[string]any{"error": "sign in first", "devAuth": s.cfg.DevAuth, "passkeys": s.passkeysAt(r)}
		if s.cfg.HTTPSName != nil {
			if u := s.cfg.HTTPSName(); u != "" && s.absURL("") == strings.TrimSuffix(u, "/") {
				body["https"] = u
			}
		}
		writeJSON(w, http.StatusUnauthorized, body)
		return
	}
	if err != nil {
		s.fail(w, err)
		return
	}
	me, err := s.Me(r.Context(), p)
	if err != nil {
		s.fail(w, err)
		return
	}
	if rp := s.passkeys.at(r.Host); me.Passkeys && rp != nil {
		if me.PasskeyCount, err = s.countConfirmedPasskeys(r.Context(), s.st.Queries, p.UserID, rp); err != nil {
			s.fail(w, err)
			return
		}
	} else {
		me.Passkeys = false
	}
	writeJSON(w, http.StatusOK, me)
}

func (s *Service) serveSignOut(w http.ResponseWriter, r *http.Request, p Principal) {
	if p.DeviceID != "" {
		if err := s.RevokeDevice(r.Context(), p, p.UserID, p.DeviceID); err != nil && !errors.Is(err, ErrNotFound) {
			s.fail(w, err)
			return
		}
	}
	s.setCookie(w, r, "", -1)
	w.WriteHeader(http.StatusNoContent)
}

func (s *Service) serveMyDevices(w http.ResponseWriter, r *http.Request, p Principal) {
	ds, err := s.MyDevices(r.Context(), p)
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"devices": ds})
}

func (s *Service) serveRevokeMyDevice(w http.ResponseWriter, r *http.Request, p Principal) {
	s.revokeDevice(w, r, p, p.UserID)
}

func (s *Service) serveRevokeUserDevice(w http.ResponseWriter, r *http.Request, p Principal) {
	s.revokeDevice(w, r, p, r.PathValue("user"))
}

func (s *Service) revokeDevice(w http.ResponseWriter, r *http.Request, p Principal, owner string) {
	id := r.PathValue("device")
	if err := s.RevokeDevice(r.Context(), p, owner, id); err != nil {
		s.fail(w, err)
		return
	}
	if id == p.DeviceID {
		s.setCookie(w, r, "", -1)
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Service) serveListInvites(w http.ResponseWriter, r *http.Request, p Principal, room int64) {
	invs, err := s.ListInvites(r.Context(), p, room)
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"invites": invs})
}

func (s *Service) serveCreateInvite(w http.ResponseWriter, r *http.Request, p Principal, room int64) {
	var body struct {
		Role       string `json:"role"`
		TTLSeconds int64  `json:"ttlSeconds"`
		MaxUses    *int64 `json:"maxUses"`
	}
	if err := decode(w, r, &body); err != nil {
		s.fail(w, err)
		return
	}
	role, ok := rules.ParseRole(body.Role)
	if !ok {
		s.fail(w, ErrInvalid)
		return
	}
	inv, err := s.CreateInvite(r.Context(), p, room, role, time.Duration(body.TTLSeconds)*time.Second, body.MaxUses)
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, map[string]any{"invite": inv, "path": JoinPath(inv.Token)})
}

// JoinPath is the client path that redeems an invite token; the token stays in the fragment.
func JoinPath(token string) string { return "/join#t=" + token }

func (s *Service) serveRevokeInvite(w http.ResponseWriter, r *http.Request, p Principal, room int64) {
	if err := s.RevokeInvite(r.Context(), p, room, r.PathValue("invite")); err != nil {
		s.fail(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Service) serveListMembers(w http.ResponseWriter, r *http.Request, p Principal, room int64) {
	ms, err := s.ListMembers(r.Context(), p, room)
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"members": ms})
}

func (s *Service) serveSetMember(w http.ResponseWriter, r *http.Request, p Principal, room int64) {
	var body struct {
		Role      *string          `json:"role"`
		Overrides map[string]*bool `json:"overrides"`
	}
	if err := decode(w, r, &body); err != nil {
		s.fail(w, err)
		return
	}
	var ch MemberChange
	if body.Role != nil {
		role, ok := rules.ParseRole(*body.Role)
		if !ok {
			s.fail(w, ErrInvalid)
			return
		}
		ch.Role = &role
	}
	for name, v := range body.Overrides {
		perm, ok := rules.ParsePermission(name)
		if !ok {
			s.fail(w, ErrInvalid)
			return
		}
		if ch.Overrides == nil {
			ch.Overrides = map[rules.Permission]*bool{}
		}
		ch.Overrides[perm] = v
	}
	if err := s.SetMember(r.Context(), p, room, r.PathValue("user"), ch); err != nil {
		s.fail(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Service) serveRemoveMember(w http.ResponseWriter, r *http.Request, p Principal, room int64) {
	if err := s.RemoveMember(r.Context(), p, room, r.PathValue("user")); err != nil {
		s.fail(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Service) serveRotateStreamKey(w http.ResponseWriter, r *http.Request, p Principal, room int64) {
	key, err := s.RotateStreamKey(r.Context(), p, room)
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{
		"key": key,
		"url": s.absURL("/rooms/" + url.PathEscape(r.PathValue("room")) + "/stream.mp3?k=" + key),
	})
}

func (s *Service) serveDevSignIn(w http.ResponseWriter, r *http.Request) {
	if !s.joins.allow("ip:"+ClientIP(r, s.cfg.TrustedProxies), s.now()) {
		s.fail(w, ErrRateLimited)
		return
	}
	var body struct {
		Name string `json:"name"`
	}
	if err := decode(w, r, &body); err != nil {
		s.fail(w, err)
		return
	}
	p, token, err := s.DevSignIn(r.Context(), body.Name)
	if err != nil {
		s.fail(w, err)
		return
	}
	s.setCookie(w, r, token, int(sessionTTL.Seconds()))
	writeJSON(w, http.StatusOK, map[string]string{"userId": p.UserID, "name": p.Name})
}

// DevSignIn creates a dev device session for name.
func (s *Service) DevSignIn(ctx context.Context, name string) (Principal, string, error) {
	name, ok := validName(name)
	if !ok || !s.cfg.DevAuth {
		return Principal{}, "", ErrInvalid
	}
	p := Principal{UserID: devPrefix + strings.ToLower(name), Name: name}
	s.mu.Lock()
	defer s.mu.Unlock()
	var token string
	err := s.st.InTx(ctx, func(q *db.Queries) error {
		if err := q.UpsertUser(ctx, db.UpsertUserParams{ID: p.UserID, Name: name, CreatedAt: s.now().UnixMilli()}); err != nil {
			return err
		}
		var err error
		p.DeviceID, token, err = s.newDevice(ctx, q, p.UserID, "Dev sign-in", true)
		return err
	})
	if err != nil {
		return Principal{}, "", err
	}
	s.access.setUser(p.UserID, name, false)
	return p, token, nil
}
