// Package subsonic is the MusicSource for Navidrome and other OpenSubsonic servers, authenticated by API key.
package subsonic

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"mime"
	"net"
	"net/http"
	"net/url"
	"strings"
	"sync/atomic"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
)

const (
	apiVersion   = "1.16.1"
	clientName   = "kookbox"
	maxJSON      = 32 << 20
	maxErrorBody = 64 << 10
	sniffLen     = 512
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
	Code    int    `json:"code" xml:"code,attr"`
	Message string `json:"message" xml:"message,attr"`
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
	form   atomic.Bool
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
func (c *client) LogValue() slog.Value { return slog.StringValue(c.String()) }

// String keeps the key out of formatted output; fmt cannot reach Secret's methods through an unexported field.
func (c *client) String() string { return c.base.Redacted() }

// GoString keeps the key out of %#v.
func (c *client) GoString() string { return c.String() }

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
	if auth && c.form.Load() {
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
		return nil, fmt.Errorf("%w: subsonic %s: %w", source.ErrUnavailable, name, c.redact(err))
	}
	if resp.StatusCode != http.StatusOK {
		defer resp.Body.Close()
		env := c.statusEnvelope(resp)
		if errors.Is(env, ErrAuth) || errors.Is(env, source.ErrNotFound) {
			return nil, fmt.Errorf("subsonic %s: HTTP %d: %w", name, resp.StatusCode, env)
		}
		if badRequest(resp.StatusCode) {
			return nil, fmt.Errorf("subsonic %s: request rejected with HTTP %d", name, resp.StatusCode)
		}
		kind := source.ErrUnavailable
		if resp.StatusCode == http.StatusNotFound {
			kind = source.ErrNotFound
		}
		if env != nil {
			return nil, fmt.Errorf("%w: subsonic %s: HTTP %d: %w", kind, name, resp.StatusCode, env)
		}
		return nil, fmt.Errorf("%w: subsonic %s: HTTP %d", kind, name, resp.StatusCode)
	}
	return resp, nil
}

// badRequest reports statuses about this request alone, which say nothing about the server's health.
func badRequest(code int) bool {
	switch code {
	case http.StatusBadRequest, http.StatusRequestEntityTooLarge, http.StatusRequestURITooLong,
		http.StatusUnsupportedMediaType, http.StatusUnprocessableEntity, http.StatusRequestHeaderFieldsTooLarge:
		return true
	}
	return false
}

// statusEnvelope returns the Subsonic error carried by a non-200 response, if any.
func (c *client) statusEnvelope(resp *http.Response) error {
	stop := time.AfterFunc(headerWait, func() { _ = resp.Body.Close() })
	defer stop.Stop()
	body, _ := io.ReadAll(io.LimitReader(resp.Body, maxErrorBody))
	var err error
	switch envelopeKind(resp.Header.Get("Content-Type"), body) {
	case "json":
		_, err = c.decodeEnvelope(bytes.NewReader(body))
	case "xml":
		err = c.decodeXMLError(bytes.NewReader(body))
	}
	var ae *APIError
	if errors.As(err, &ae) {
		return err
	}
	return nil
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
	if msg := c.scrub(err.Error()); msg != err.Error() {
		return &redacted{msg: msg, err: err}
	}
	return err
}

func (c *client) scrub(s string) string {
	k := string(c.key)
	if k == "" {
		return s
	}
	return strings.NewReplacer(k, "REDACTED", url.QueryEscape(k), "REDACTED").Replace(s)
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

func (c *client) decodeEnvelope(r io.Reader) (*response, error) {
	var env struct {
		Resp *response `json:"subsonic-response"`
	}
	if err := json.NewDecoder(io.LimitReader(r, maxJSON)).Decode(&env); err != nil {
		return nil, fmt.Errorf("%w: subsonic: bad response: %w", source.ErrUnavailable, c.redact(err))
	}
	if env.Resp == nil {
		return nil, errors.New("subsonic: response has no subsonic-response")
	}
	if env.Resp.Status != "ok" {
		return nil, c.statusError(env.Resp.Status, env.Resp.Error)
	}
	return env.Resp, nil
}

func (c *client) decodeXMLError(r io.Reader) error {
	var env struct {
		Status string    `xml:"status,attr"`
		Error  *APIError `xml:"error"`
	}
	if err := xml.NewDecoder(io.LimitReader(r, maxJSON)).Decode(&env); err != nil {
		return fmt.Errorf("%w: subsonic: bad response: %w", source.ErrUnavailable, c.redact(err))
	}
	return c.statusError(env.Status, env.Error)
}

func (c *client) statusError(status string, e *APIError) error {
	if e == nil {
		return fmt.Errorf("subsonic: status %q", c.scrub(status))
	}
	e.Message = c.scrub(e.Message)
	return e.mapped()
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
	body := bufio.NewReader(resp.Body)
	head, _ := body.Peek(sniffLen)
	if envelopeKind(resp.Header.Get("Content-Type"), head) == "xml" {
		return nil, c.decodeXMLError(body)
	}
	return c.decodeEnvelope(body)
}

// binary fetches a non-JSON endpoint, returning its body and content type.
// An error envelope in place of the payload is mapped like any other call.
func (c *client) binary(ctx context.Context, hc *http.Client, name string, p url.Values, wait time.Duration) (io.ReadCloser, string, error) {
	req, err := c.newRequest(ctx, name, p, true)
	if err != nil {
		return nil, "", err
	}
	resp, err := c.do(hc, req, name)
	if err != nil {
		return nil, "", err
	}
	typ := resp.Header.Get("Content-Type")
	if media(typ) {
		return resp.Body, typ, nil
	}
	stop := time.AfterFunc(wait, func() { _ = resp.Body.Close() })
	body := bufio.NewReaderSize(resp.Body, sniffLen)
	head, _ := body.Peek(sniffLen)
	kind := envelopeKind(typ, head)
	if kind == "" && stop.Stop() {
		return readCloser{Reader: body, Closer: resp.Body}, typ, nil
	}
	defer resp.Body.Close()
	defer stop.Stop()
	if kind == "" {
		return nil, "", fmt.Errorf("%w: subsonic %s: no data within %v", source.ErrUnavailable, name, wait)
	}
	if kind == "xml" {
		err = c.decodeXMLError(body)
	} else if _, err = c.decodeEnvelope(body); err == nil {
		err = errors.New("got a response document instead of media")
	}
	return nil, "", fmt.Errorf("subsonic %s: %w", name, c.redact(err))
}

type readCloser struct {
	io.Reader
	io.Closer
}

func media(contentType string) bool {
	t, _, _ := mime.ParseMediaType(contentType)
	return strings.HasPrefix(t, "audio/") || strings.HasPrefix(t, "image/")
}

// envelopeKind reports a Subsonic document by media type or, when the type is missing or generic, by its opening bytes.
func envelopeKind(contentType string, head []byte) string {
	switch t, _, _ := mime.ParseMediaType(contentType); t {
	case "application/json":
		return "json"
	case "text/xml", "application/xml":
		return "xml"
	}
	if media(contentType) {
		return ""
	}
	h := bytes.TrimSpace(head)
	if !bytes.Contains(h, []byte("subsonic-response")) {
		return ""
	}
	switch {
	case bytes.HasPrefix(h, []byte("{")):
		return "json"
	case bytes.HasPrefix(h, []byte("<")):
		return "xml"
	}
	return ""
}

func isPrivateHost(host string) bool {
	if host == "localhost" {
		return true
	}
	ip := net.ParseIP(host)
	return ip != nil && (ip.IsLoopback() || ip.IsPrivate() || ip.IsLinkLocalUnicast())
}
