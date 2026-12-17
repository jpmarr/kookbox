package main

import (
	"cmp"
	"fmt"
	"net"
	"net/url"
	"strings"
	"time"

	"github.com/jpmarr/kookbox/internal/seal"
)

const (
	spotifyCallbackPath = "/api/spotify/callback"
	defaultHandover     = 1500 * time.Millisecond
	maxHandover         = 10 * time.Second
)

type spotifyEnv struct {
	clientID string
	redirect *url.URL
	key      seal.Key
	handover time.Duration
	// Tests point these at a fake Spotify.
	accountsURL, apiURL, imageURL string
}

// spotifyFromEnv reads the Spotify settings. Spotify is off (nil) without KOOKBOX_SPOTIFY_CLIENT_ID.
// The secret key variables are removed from the environment afterwards.
func spotifyFromEnv(e env, addr string) (*spotifyEnv, error) {
	defer e.scrubSecretKey()
	clientID := e.get("KOOKBOX_SPOTIFY_CLIENT_ID")
	if clientID == "" {
		return nil, nil
	}
	key, err := secretKeyFromEnv(e)
	if err != nil {
		return nil, err
	}
	_, port, _ := net.SplitHostPort(addr)
	raw := cmp.Or(e.get("KOOKBOX_SPOTIFY_REDIRECT_URI"), "http://127.0.0.1:"+cmp.Or(port, "8080")+spotifyCallbackPath)
	redirect, err := url.Parse(raw)
	if err != nil || !validRedirect(redirect) {
		return nil, fmt.Errorf("KOOKBOX_SPOTIFY_REDIRECT_URI: want https://host%s or http://127.0.0.1:port%s (Spotify refuses http://localhost), got %q",
			spotifyCallbackPath, spotifyCallbackPath, raw)
	}
	handover := defaultHandover
	if v := e.get("KOOKBOX_SPOTIFY_HANDOVER"); v != "" {
		d, err := time.ParseDuration(v)
		if err != nil || d < 0 || d > maxHandover {
			return nil, fmt.Errorf("KOOKBOX_SPOTIFY_HANDOVER: want a duration from 0s to %v, got %q", maxHandover, v)
		}
		handover = d
	}
	return &spotifyEnv{clientID: clientID, redirect: redirect, key: key, handover: handover}, nil
}

// validRedirect accepts what Spotify accepts: https, or http on a loopback IP.
func validRedirect(u *url.URL) bool {
	if u.Path != spotifyCallbackPath || u.User != nil || u.RawQuery != "" || u.Fragment != "" {
		return false
	}
	switch u.Scheme {
	case "https":
		return u.Hostname() != ""
	case "http":
		return isLoopbackIP(u.Hostname())
	}
	return false
}

func secretKeyFromEnv(e env) (seal.Key, error) {
	const name = "KOOKBOX_SECRET_KEY"
	file, raw := e.get(name+"_FILE"), e.get(name)
	switch {
	case raw != "" && file != "":
		return seal.Key{}, fmt.Errorf("set %s or %s_FILE, not both", name, name)
	case file != "":
		b, err := e.readFile(file)
		if err != nil {
			return seal.Key{}, fmt.Errorf("%s_FILE: %w", name, err)
		}
		raw = strings.TrimSpace(string(b))
	case raw == "":
		return seal.Key{}, fmt.Errorf("%s (or %s_FILE) is required for Spotify; generate one with `kookbox admin genkey`", name, name)
	}
	key, err := seal.ParseKey(raw)
	if err != nil {
		return seal.Key{}, fmt.Errorf("%s: %w", name, err)
	}
	return key, nil
}

func (e env) scrubSecretKey() {
	_ = e.unset("KOOKBOX_SECRET_KEY")
	_ = e.unset("KOOKBOX_SECRET_KEY_FILE")
}

func isLoopbackIP(host string) bool {
	ip := net.ParseIP(host)
	return ip != nil && ip.IsLoopback()
}
