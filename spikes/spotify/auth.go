package main

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/http"
	"net/url"
	"os/exec"
	"strings"
	"time"
)

const (
	authorizeURL = "https://accounts.spotify.com/authorize"
	tokenURL     = "https://accounts.spotify.com/api/token"
	redirectURI  = "http://127.0.0.1:8080/callback"
	scopes       = "user-read-playback-state user-modify-playback-state"
)

func newVerifier() string {
	b := make([]byte, 64)
	rand.Read(b)
	return base64.RawURLEncoding.EncodeToString(b)
}

func challenge(verifier string) string {
	sum := sha256.Sum256([]byte(verifier))
	return base64.RawURLEncoding.EncodeToString(sum[:])
}

func authorizeLink(clientID, verifier, state string) string {
	q := url.Values{
		"client_id":             {clientID},
		"response_type":         {"code"},
		"redirect_uri":          {redirectURI},
		"scope":                 {scopes},
		"state":                 {state},
		"code_challenge_method": {"S256"},
		"code_challenge":        {challenge(verifier)},
	}
	return authorizeURL + "?" + q.Encode()
}

// runAuth performs the one-time host consent and returns the first token.
func runAuth(ctx context.Context, clientID string, logf func(string, ...any)) (token, error) {
	verifier := newVerifier()
	state := newVerifier()[:16]
	codes := make(chan string, 1)
	errs := make(chan error, 1)

	mux := http.NewServeMux()
	mux.HandleFunc("/callback", func(w http.ResponseWriter, r *http.Request) {
		q := r.URL.Query()
		switch {
		case q.Get("state") != state:
			http.Error(w, "state mismatch", http.StatusBadRequest)
			errs <- errors.New("state mismatch")
		case q.Get("error") != "":
			http.Error(w, "denied: "+q.Get("error"), http.StatusBadRequest)
			errs <- fmt.Errorf("authorisation denied: %s", q.Get("error"))
		default:
			fmt.Fprintln(w, "Kookbox spike: authorised. You can close this tab.")
			codes <- q.Get("code")
		}
	})
	ln, err := net.Listen("tcp", "127.0.0.1:8080")
	if err != nil {
		return token{}, fmt.Errorf("listen for the callback (is kookbox running on :8080?): %w", err)
	}
	srv := &http.Server{Handler: mux, ReadHeaderTimeout: 5 * time.Second}
	go srv.Serve(ln)
	defer srv.Close()

	link := authorizeLink(clientID, verifier, state)
	logf("open this URL and click Allow:\n%s", link)
	_ = exec.Command("open", link).Start()

	select {
	case <-ctx.Done():
		return token{}, ctx.Err()
	case err := <-errs:
		return token{}, err
	case code := <-codes:
		return exchange(ctx, url.Values{
			"grant_type":    {"authorization_code"},
			"code":          {code},
			"redirect_uri":  {redirectURI},
			"client_id":     {clientID},
			"code_verifier": {verifier},
		}, "")
	}
}

func refresh(ctx context.Context, clientID string, t token) (token, error) {
	return exchange(ctx, url.Values{
		"grant_type":    {"refresh_token"},
		"refresh_token": {t.RefreshToken},
		"client_id":     {clientID},
	}, t.RefreshToken)
}

func exchange(ctx context.Context, form url.Values, prevRefresh string) (token, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, tokenURL, strings.NewReader(form.Encode()))
	if err != nil {
		return token{}, err
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return token{}, err
	}
	defer resp.Body.Close()
	var body struct {
		AccessToken  string `json:"access_token"`
		RefreshToken string `json:"refresh_token"`
		ExpiresIn    int    `json:"expires_in"`
		Scope        string `json:"scope"`
		Error        string `json:"error"`
		Description  string `json:"error_description"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&body); err != nil {
		return token{}, fmt.Errorf("token endpoint %d: %w", resp.StatusCode, err)
	}
	if resp.StatusCode != http.StatusOK {
		return token{}, fmt.Errorf("token endpoint %d: %s %s", resp.StatusCode, body.Error, body.Description)
	}
	return token{
		AccessToken:  body.AccessToken,
		RefreshToken: cmpOr(body.RefreshToken, prevRefresh),
		Scope:        body.Scope,
		Expiry:       time.Now().Add(time.Duration(body.ExpiresIn) * time.Second),
	}, nil
}

func cmpOr(a, b string) string {
	if a != "" {
		return a
	}
	return b
}
