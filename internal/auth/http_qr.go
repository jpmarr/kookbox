package auth

import (
	"context"
	"errors"
	"net/http"
	"time"

	"github.com/jpmarr/kookbox/internal/store/db"
)

// Me is what /api/me reports about the caller.
type Me struct {
	UserID        string       `json:"userId"`
	Name          string       `json:"name"`
	Avatar        *string      `json:"avatar"`
	Description   string       `json:"description"`
	PublicRatings bool         `json:"publicRatings"`
	DeviceID      string       `json:"deviceId"`
	ServerOwner   bool         `json:"serverOwner"`
	DevAuth       bool         `json:"devAuth"`
	CanHandoff    bool         `json:"canHandoff"`
	Passkeys      bool         `json:"passkeys"`
	PasskeyCount  int64        `json:"passkeyCount"`
	Display       *DisplayOf   `json:"display"`
	Rooms         []RoomAccess `json:"rooms"`
	Pending       []string     `json:"pending"`
}

// DisplayOf names the room a display session shows.
type DisplayOf struct {
	Room string `json:"room"`
}

// Me describes the caller: profile, rooms with permissions, and rooms awaiting approval.
func (s *Service) Me(ctx context.Context, p Principal) (Me, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	rooms, err := s.Rooms(ctx, p)
	if err != nil {
		return Me{}, err
	}
	u, err := s.st.GetUser(ctx, p.UserID)
	if err != nil {
		return Me{}, err
	}
	pending, err := s.st.PendingRoomsForUser(ctx, db.PendingRoomsForUserParams{UserID: p.UserID, Since: s.now().Add(-joinRequestTTL).UnixMilli()})
	if err != nil {
		return Me{}, err
	}
	me := Me{
		UserID: p.UserID, Name: u.Name, Avatar: avatarJSON(u.Avatar), Description: u.Description, PublicRatings: u.PublicRatings == 1, DeviceID: p.DeviceID, ServerOwner: s.access.serverOwner(p.UserID),
		DevAuth: s.cfg.DevAuth, Rooms: rooms, Pending: pending,
	}
	if me.Rooms == nil {
		me.Rooms = []RoomAccess{}
	}
	if p.Display == 0 && p.DeviceID != "" {
		d, err := s.st.GetDevice(ctx, p.DeviceID)
		if err != nil {
			return Me{}, err
		}
		me.CanHandoff = d.Dev == 0 && !d.DisplayRoomID.Valid
		me.Passkeys = me.CanHandoff && s.PasskeysEnabled()
		if me.Passkeys {
			if me.PasskeyCount, err = s.countConfirmedPasskeys(ctx, s.st.Queries, p.UserID); err != nil {
				return Me{}, err
			}
		}
	}
	if p.Display != 0 {
		slug, err := s.st.GetRoomSlug(ctx, p.Display)
		if err != nil {
			return Me{}, err
		}
		me.Display = &DisplayOf{Room: slug}
	}
	return me, nil
}

func serveAvatars(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, map[string][]string{"icons": AvatarIcons, "colours": AvatarColours})
}

// openRoute rate limits an unauthenticated route per IP and refuses display sessions.
func (s *Service) openRoute(w http.ResponseWriter, r *http.Request, l *limiter) (*Principal, bool) {
	if !l.allow("ip:"+ClientIP(r, s.cfg.TrustedProxies), s.now()) {
		s.fail(w, ErrRateLimited)
		return nil, false
	}
	who, err := s.optional(w, r)
	if err == nil && who != nil && who.Display != 0 {
		err = ErrForbidden
	}
	if err != nil {
		s.fail(w, err)
		return nil, false
	}
	return who, true
}

func (s *Service) serveCreateHandoff(w http.ResponseWriter, r *http.Request, p Principal) {
	h, err := s.CreateHandoff(r.Context(), p)
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, h)
}

func (s *Service) servePreviewHandoff(w http.ResponseWriter, r *http.Request) {
	if _, ok := s.openRoute(w, r, s.handoffs); !ok {
		return
	}
	var body struct {
		Token string `json:"token"`
	}
	if err := decode(w, r, &body); err != nil {
		s.fail(w, err)
		return
	}
	pv, err := s.PreviewHandoff(r.Context(), body.Token)
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, pv)
}

func (s *Service) serveRedeemHandoff(w http.ResponseWriter, r *http.Request) {
	who, ok := s.openRoute(w, r, s.handoffs)
	if !ok {
		return
	}
	var body struct {
		Token   string `json:"token"`
		Label   string `json:"label"`
		As      string `json:"as"`
		Replace bool   `json:"replace"`
	}
	if err := decode(w, r, &body); err != nil {
		s.fail(w, err)
		return
	}
	if signedInAs(who) != body.As {
		writeError(w, http.StatusConflict, "you are signed in as someone else now; reload the link")
		return
	}
	j, err := s.RedeemHandoff(r.Context(), body.Token, body.Label, body.Replace, who)
	if errors.Is(err, ErrConflict) {
		writeError(w, http.StatusConflict, "you are signed in as someone else on this device")
		return
	}
	if err != nil {
		s.fail(w, err)
		return
	}
	if j.Token != "" {
		s.setCookie(w, j.Token, int(sessionTTL.Seconds()))
	}
	writeJSON(w, http.StatusOK, map[string]string{"userId": j.Principal.UserID, "name": j.Principal.Name})
}

func (s *Service) serveStartPairing(w http.ResponseWriter, r *http.Request) {
	if !s.joins.allow("ip:"+ClientIP(r, s.cfg.TrustedProxies), s.now()) {
		s.fail(w, ErrRateLimited)
		return
	}
	p, err := s.StartPairing(r.Context())
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, p)
}

func (s *Service) servePreviewPairing(w http.ResponseWriter, r *http.Request, p Principal) {
	var body struct {
		Code string `json:"code"`
	}
	if err := decode(w, r, &body); err != nil {
		s.fail(w, err)
		return
	}
	exp, err := s.PreviewPairing(r.Context(), p, body.Code)
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]time.Time{"expiresAt": exp})
}

func (s *Service) serveApprovePairing(w http.ResponseWriter, r *http.Request, p Principal) {
	var body struct {
		Code string `json:"code"`
		Room string `json:"room"`
	}
	if err := decode(w, r, &body); err != nil {
		s.fail(w, err)
		return
	}
	room, err := s.RoomID(r.Context(), body.Room)
	if err == nil {
		err = s.ApprovePairing(r.Context(), p, body.Code, room)
	}
	if err != nil {
		s.fail(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Service) serveClaimPairing(w http.ResponseWriter, r *http.Request) {
	if !s.claims.allow("ip:"+ClientIP(r, s.cfg.TrustedProxies), s.now()) {
		s.fail(w, ErrRateLimited)
		return
	}
	var body struct {
		PollToken string `json:"pollToken"`
		Replace   bool   `json:"replace"`
		As        string `json:"as"`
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
	j, waiting, err := s.ClaimPairing(r.Context(), Claim{PollToken: body.PollToken, Replace: body.Replace, As: body.As, Existing: who})
	if errors.Is(err, ErrConflict) {
		msg := "this device is signed in to an account; confirm to replace that session"
		if errors.Is(err, errSignedInChanged) {
			msg = "you are signed in as someone else now"
		}
		slug, _ := s.st.GetRoomSlug(r.Context(), j.RoomID)
		var name string
		if who != nil {
			name = who.Name
		}
		writeJSON(w, http.StatusConflict, map[string]string{"error": msg, "room": slug, "name": name})
		return
	}
	if err != nil {
		s.fail(w, err)
		return
	}
	if waiting {
		writeJSON(w, http.StatusAccepted, map[string]string{"status": "waiting"})
		return
	}
	s.setCookie(w, j.Token, int(sessionTTL.Seconds()))
	slug, err := s.st.GetRoomSlug(r.Context(), j.RoomID)
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"room": slug})
}

func (s *Service) serveSelfPairDisplay(w http.ResponseWriter, r *http.Request, p Principal) {
	if !s.claims.allow("ip:"+ClientIP(r, s.cfg.TrustedProxies), s.now()) {
		s.fail(w, ErrRateLimited)
		return
	}
	var body struct {
		Room  string `json:"room"`
		As    string `json:"as"`
		Force bool   `json:"force"`
	}
	if err := decode(w, r, &body); err != nil {
		s.fail(w, err)
		return
	}
	room, err := s.RoomID(r.Context(), body.Room)
	if err != nil {
		s.fail(w, err)
		return
	}
	j, err := s.SelfPairDisplay(r.Context(), p, room, body.As, body.Force)
	switch {
	case errors.Is(err, errLastSignIn):
		writeJSON(w, http.StatusConflict, map[string]any{
			"error": "this is the last way to sign in to your account", "lastSignIn": true,
			"unconfirmedPasskeys": errors.Is(err, errLastSignInUnconfirmed),
		})
		return
	case errors.Is(err, errSignedInChanged):
		writeJSON(w, http.StatusConflict, map[string]any{"error": "you are signed in as someone else now"})
		return
	case err != nil:
		s.fail(w, err)
		return
	}
	s.setCookie(w, j.Token, int(sessionTTL.Seconds()))
	writeJSON(w, http.StatusOK, map[string]string{"room": body.Room})
}

func (s *Service) serveJoinCode(w http.ResponseWriter, r *http.Request, p Principal, room int64) {
	c, err := s.JoinCode(r.Context(), p, room)
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, c)
}

func (s *Service) serveGetJoinSettings(w http.ResponseWriter, r *http.Request, p Principal, room int64) {
	set, err := s.GetJoinSettings(r.Context(), p, room)
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, set)
}

func (s *Service) serveSetJoinSettings(w http.ResponseWriter, r *http.Request, p Principal, room int64) {
	var body JoinSettingsPatch
	if err := decode(w, r, &body); err != nil {
		s.fail(w, err)
		return
	}
	if err := s.UpdateJoinSettings(r.Context(), p, room, body); err != nil {
		s.fail(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Service) serveListJoinRequests(w http.ResponseWriter, r *http.Request, p Principal, room int64) {
	reqs, err := s.ListJoinRequests(r.Context(), p, room)
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"requests": reqs})
}

func (s *Service) serveDecideJoinRequest(w http.ResponseWriter, r *http.Request, p Principal, room int64) {
	var body struct {
		Approve *bool  `json:"approve"`
		ID      string `json:"id"`
	}
	if err := decode(w, r, &body); err != nil || body.Approve == nil {
		s.fail(w, ErrInvalid)
		return
	}
	if err := s.DecideJoinRequest(r.Context(), p, room, r.PathValue("user"), body.ID, *body.Approve); err != nil {
		s.fail(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
