package main

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"strings"
	"time"

	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/library"
	"github.com/jpmarr/kookbox/internal/source/spotify"
	"github.com/jpmarr/kookbox/internal/source/subsonic"
)

const (
	statusReady       = "ready"
	statusConfigured  = "configured"
	statusUnavailable = "unavailable"
	statusChecking    = "checking"
	statusOff         = "off"
)

type sourceStatusJSON struct {
	ID     string `json:"id"`
	Label  string `json:"label"`
	Status string `json:"status"`
	Detail string `json:"detail"`
}

type sourceStatuses struct {
	auth     spotifyAuth
	roots    []string
	subsonic []*subsonic.Source
	spotify  func(context.Context) (spotify.Status, error)
	log      *slog.Logger
}

func (s *sourceStatuses) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store")
	p, ok := apiPrincipal(s.auth, w, r)
	if !ok {
		return
	}
	if !p.ServerOwner {
		writeAPIError(w, http.StatusForbidden, "only the server owner can see music sources")
		return
	}
	out := []sourceStatusJSON{s.local()}
	for _, src := range s.subsonic {
		out = append(out, subsonicStatus(src))
	}
	if len(s.subsonic) == 0 {
		out = append(out, sourceStatusJSON{ID: strings.TrimSuffix(subsonic.Prefix, ":"), Label: "Subsonic / Navidrome", Status: statusOff, Detail: "Set " + subsonicEnv})
	}
	sp, err := s.spotify(r.Context())
	if err != nil {
		s.log.Error("spotify status", "err", err)
		writeAPIError(w, http.StatusInternalServerError, "something went wrong")
		return
	}
	writeAPI(w, http.StatusOK, map[string]any{"sources": append(out, spotifyStatus(sp))})
}

func (s *sourceStatuses) local() sourceStatusJSON {
	st := sourceStatusJSON{ID: library.Source, Label: sourceLabel(library.Source), Status: statusOff, Detail: "Set " + musicEnv}
	if len(s.roots) > 0 {
		st.Status, st.Detail = statusConfigured, strings.Join(s.roots, ", ")
	}
	return st
}

func subsonicStatus(src *subsonic.Source) sourceStatusJSON {
	st := sourceStatusJSON{ID: src.ID(), Label: sourceLabel(src.ID()), Detail: src.BaseURL()}
	ready, problem := src.Health()
	switch {
	case ready:
		st.Status = statusReady
	case problem != "":
		st.Status, st.Detail = statusUnavailable, problem
	default:
		st.Status = statusChecking
	}
	return st
}

func spotifyStatus(sp spotify.Status) sourceStatusJSON {
	st := sourceStatusJSON{ID: spotify.ID, Label: sourceLabel(spotify.ID), Status: statusUnavailable}
	switch {
	case !sp.Configured:
		st.Status, st.Detail = statusOff, "Add a client ID under Spotify account"
	case !sp.Linked:
		st.Detail = "Not linked"
	case sp.RelinkNeeded, !sp.ExpiresAt.IsZero() && time.Now().After(sp.ExpiresAt):
		st.Detail = "Needs linking again"
	case !sp.QuotaUntil.IsZero():
		st.Detail = "Rate-limited by Spotify for now"
	default:
		st.Status = statusReady
	}
	return st
}

func apiPrincipal(a spotifyAuth, w http.ResponseWriter, r *http.Request) (auth.Principal, bool) {
	p, err := a.Authenticate(w, r)
	switch {
	case errors.Is(err, auth.ErrUnauthenticated):
		writeAPIError(w, http.StatusUnauthorized, "sign in first")
		return p, false
	case err != nil, p.Display != 0:
		writeAPIError(w, http.StatusForbidden, "not allowed")
		return p, false
	}
	return p, true
}
