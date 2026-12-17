package auth

import (
	"encoding/json"
	"errors"
	"net/http"
)

const maxPasskeyBody = 64 << 10

type passkeyResponse struct {
	Ceremony   string          `json:"ceremony"`
	Credential json.RawMessage `json:"credential"`
}

func decodePasskey(w http.ResponseWriter, r *http.Request, v any) error {
	r.Body = http.MaxBytesReader(w, r.Body, maxPasskeyBody)
	if err := json.NewDecoder(r.Body).Decode(v); err != nil {
		return ErrInvalid
	}
	return nil
}

func (s *Service) serveBeginPasskeyRegistration(w http.ResponseWriter, r *http.Request, p Principal) {
	if !s.PasskeyOrigin(r.Header.Get("Origin")) {
		s.fail(w, ErrNotFound)
		return
	}
	c, err := s.BeginPasskeyRegistration(r.Context(), p)
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, c)
}

func (s *Service) serveFinishPasskeyRegistration(w http.ResponseWriter, r *http.Request, p Principal) {
	var body struct {
		passkeyResponse
		Name string `json:"name"`
	}
	if err := decodePasskey(w, r, &body); err != nil {
		s.fail(w, err)
		return
	}
	pk, err := s.FinishPasskeyRegistration(r.Context(), p, body.Ceremony, body.Credential, body.Name)
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, pk)
}

func (s *Service) serveListPasskeys(w http.ResponseWriter, r *http.Request, p Principal) {
	pks, err := s.ListPasskeys(r.Context(), p)
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"passkeys": pks})
}

func (s *Service) serveRenamePasskey(w http.ResponseWriter, r *http.Request, p Principal) {
	var body struct {
		Name string `json:"name"`
	}
	if err := decode(w, r, &body); err != nil {
		s.fail(w, err)
		return
	}
	if err := s.RenamePasskey(r.Context(), p, r.PathValue("passkey"), body.Name); err != nil {
		s.fail(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Service) serveRemovePasskey(w http.ResponseWriter, r *http.Request, p Principal) {
	if err := s.RemovePasskey(r.Context(), p, r.PathValue("passkey")); err != nil {
		s.fail(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Service) serveBeginPasskeySignIn(w http.ResponseWriter, r *http.Request) {
	if _, ok := s.openRoute(w, r, s.passkeyLogins); !ok {
		return
	}
	if !s.PasskeyOrigin(r.Header.Get("Origin")) {
		s.fail(w, ErrNotFound)
		return
	}
	c, err := s.BeginPasskeySignIn()
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, c)
}

func (s *Service) servePasskeySignIn(w http.ResponseWriter, r *http.Request) {
	who, ok := s.openRoute(w, r, s.passkeyLogins)
	if !ok {
		return
	}
	var body struct {
		passkeyResponse
		Label   string `json:"label"`
		As      string `json:"as"`
		Replace bool   `json:"replace"`
	}
	if err := decodePasskey(w, r, &body); err != nil {
		s.fail(w, err)
		return
	}
	if signedInAs(who) != body.As {
		writeError(w, http.StatusConflict, "you are signed in as someone else now; reload and try again")
		return
	}
	j, err := s.PasskeySignIn(r.Context(), body.Ceremony, body.Credential, body.Label, body.Replace, who)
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
