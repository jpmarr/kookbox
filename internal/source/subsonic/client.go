// Package subsonic is the MusicSource for Navidrome and other OpenSubsonic servers, authenticated by API key.
package subsonic

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"mime"
	"net"
	"net/http"
	"net/url"
	"strings"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
)

const (
	apiVersion   = "1.16.1"
	clientName   = "kookbox"
	maxJSON      = 32 << 20
	callTimeout  = 10 * time.Second
	headerWait   = 15 * time.Second
	extAPIKey    = "apiKeyAuthentication"
	extFormPost  = "formPost"
	codeNotFound = 70
)

// ErrAuth means the server rejected the API key or does not support API-key auth. It wraps source.ErrUnavailable.
var ErrAuth = fmt.Errorf("%w: subsonic authentication failed", source.ErrUnavailable)

// APIError is an error envelope returned by the server.
type APIError struct {
	Code    int    `json:"code"`
	Message string `json:"message"`
}

func (e *APIError) Error() string { return fmt.Sprintf("subsonic error %d: %s", e.Code, e.Message) }

func (e *APIError) mapped() error {
	switch e.Code {
	case codeNotFound:
		return fmt.Errorf("%w: %w", source.ErrNotFound, e)
	case 40, 41, 42, 43, 44:
		return fmt.Errorf("%w: %w", ErrAuth, e)
	}
	return e
}

// Secret is an API key. It formats as REDACTED so it can't reach logs by accident.
type Secret string

func (Secret) String() string { return "REDACTED" }

// GoString hides the key from %#v.
func (Secret) GoString() string { return "REDACTED" }

// LogValue hides the key from slog.
func (Secret) LogValue() slog.Value { return slog.StringValue("REDACTED") }

type client struct {
	base   *url.URL
	key    Secret
	form   bool
	api    *http.Client
	stream *http.Client
}

func newClient(base *url.URL, key Secret, transport http.RoundTripper) *client {
	if transport == nil {
		t := http.DefaultTransport.(*http.Transport).Clone()
		t.ResponseHeaderTimeout = headerWait
		transport = t
	}
	noRedirect := func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }
	return &client{
		base:   base,
		key:    key,
		api:    &http.Client{Transport: transport, Timeout: callTimeout, CheckRedirect: noRedirect},
		stream: &http.Client{Transport: transport, CheckRedirect: noRedirect},
	}
}

// LogValue keeps the key out of structured logs.
func (c client) LogValue() slog.Value { return slog.StringValue(c.String()) }

// String keeps the key out of formatted output; fmt cannot reach Secret's methods through an unexported field.
func (c client) String() string { return c.base.Redacted() }

// GoString keeps the key out of %#v.
func (c client) GoString() string { return c.String() }

func (c *client) endpoint(name string) string {
	return c.base.JoinPath("rest", name).String()
}

func (c *client) params(p url.Values, auth bool) url.Values {
	out := url.Values{"v": {apiVersion}, "c": {clientName}, "f": {"json"}}
	for k, v := range p {
		out[k] = v
	}
	if auth {
		out.Set("apiKey", string(c.key))
	}
	return out
}

func (c *client) newRequest(ctx context.Context, name string, p url.Values, auth bool) (*http.Request, error) {
	q := c.params(p, auth)
	if c.form && auth {
		req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.endpoint(name), strings.NewReader(q.Encode()))
		if err != nil {
			return nil, c.redact(err)
		}
		req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
		return req, nil
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, c.endpoint(name)+"?"+q.Encode(), nil)
	return req, c.redact(err)
}

func (c *client) do(hc *http.Client, req *http.Request, name string) (*http.Response, error) {
	resp, err := hc.Do(req)
	if err != nil {
		return nil, fmt.Errorf("subsonic %s: %w", name, c.redact(err))
	}
	if resp.StatusCode != http.StatusOK {
		resp.Body.Close()
		return nil, fmt.Errorf("%w: subsonic %s: HTTP %d", source.ErrUnavailable, name, resp.StatusCode)
	}
	return resp, nil
}

// redact strips the key from an error; *url.Error would otherwise print the full request URL.
func (c *client) redact(err error) error {
	if err == nil {
		return nil
	}
	var ue *url.Error
	if errors.As(err, &ue) {
		err = &url.Error{Op: ue.Op, URL: c.endpoint(""), Err: ue.Err}
	}
	if k := string(c.key); k != "" && strings.Contains(err.Error(), k) {
		return &redacted{msg: strings.ReplaceAll(err.Error(), k, "REDACTED"), err: err}
	}
	return err
}

type redacted struct {
	msg string
	err error
}

func (r *redacted) Error() string { return r.msg }

func (r *redacted) Timeout() bool {
	var t interface{ Timeout() bool }
	return errors.As(r.err, &t) && t.Timeout()
}

type response struct {
	Status        string         `json:"status"`
	Error         *APIError      `json:"error"`
	OpenSubsonic  bool           `json:"openSubsonic"`
	Extensions    []extension    `json:"openSubsonicExtensions"`
	SearchResult3 *searchResult3 `json:"searchResult3"`
	Artists       *artistIndexes `json:"artists"`
	Artist        *artistAlbums  `json:"artist"`
	Album         *albumSongs    `json:"album"`
	Song          *song          `json:"song"`
}

type extension struct {
	Name     string `json:"name"`
	Versions []int  `json:"versions"`
}

type searchResult3 struct {
	Song []song `json:"song"`
}

type artistIndexes struct {
	Index []struct {
		Artist []artist `json:"artist"`
	} `json:"index"`
}

type artist struct {
	ID   string `json:"id"`
	Name string `json:"name"`
}

type artistAlbums struct {
	artist
	Album []album `json:"album"`
}

type album struct {
	ID     string `json:"id"`
	Name   string `json:"name"`
	Artist string `json:"artist"`
	Year   int    `json:"year"`
}

type albumSongs struct {
	album
	Song []song `json:"song"`
}

type song struct {
	ID         string   `json:"id"`
	Title      string   `json:"title"`
	Artist     string   `json:"artist"`
	Album      string   `json:"album"`
	DiscNumber int      `json:"discNumber"`
	Track      int      `json:"track"`
	Duration   int      `json:"duration"`
	CoverArt   string   `json:"coverArt"`
	ISRC       []string `json:"isrc"`
}

func decodeEnvelope(r io.Reader) (*response, error) {
	var env struct {
		Resp *response `json:"subsonic-response"`
	}
	if err := json.NewDecoder(io.LimitReader(r, maxJSON)).Decode(&env); err != nil {
		return nil, fmt.Errorf("subsonic: bad response: %w", err)
	}
	if env.Resp == nil {
		return nil, errors.New("subsonic: response has no subsonic-response")
	}
	if env.Resp.Status != "ok" {
		if env.Resp.Error == nil {
			return nil, fmt.Errorf("subsonic: status %q", env.Resp.Status)
		}
		return nil, env.Resp.Error.mapped()
	}
	return env.Resp, nil
}

func (c *client) call(ctx context.Context, name string, p url.Values, auth bool) (*response, error) {
	req, err := c.newRequest(ctx, name, p, auth)
	if err != nil {
		return nil, err
	}
	resp, err := c.do(c.api, req, name)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	return decodeEnvelope(resp.Body)
}

// binary fetches a non-JSON endpoint, returning its body and content type.
// An error envelope in place of the payload is mapped like any other call.
func (c *client) binary(ctx context.Context, hc *http.Client, name string, p url.Values) (io.ReadCloser, string, error) {
	req, err := c.newRequest(ctx, name, p, true)
	if err != nil {
		return nil, "", err
	}
	resp, err := c.do(hc, req, name)
	if err != nil {
		return nil, "", err
	}
	typ := resp.Header.Get("Content-Type")
	if isEnvelope(typ) {
		defer resp.Body.Close()
		if _, err := decodeEnvelope(resp.Body); err != nil {
			return nil, "", err
		}
		return nil, "", fmt.Errorf("subsonic %s: got a response document instead of media", name)
	}
	return resp.Body, typ, nil
}

func isEnvelope(contentType string) bool {
	t, _, _ := mime.ParseMediaType(contentType)
	return t == "application/json" || t == "text/xml" || t == "application/xml"
}

func isPrivateHost(host string) bool {
	if host == "localhost" {
		return true
	}
	ip := net.ParseIP(host)
	return ip != nil && (ip.IsLoopback() || ip.IsPrivate() || ip.IsLinkLocalUnicast())
}
