package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"time"
)

const apiBase = "https://api.spotify.com/v1"

type recorder struct {
	mu  sync.Mutex
	enc *json.Encoder
	t0  time.Time
}

func (r *recorder) event(kind string, fields map[string]any) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if fields == nil {
		fields = map[string]any{}
	}
	fields["kind"] = kind
	fields["t_ms"] = time.Since(r.t0).Milliseconds()
	fields["at"] = time.Now().Format(time.RFC3339Nano)
	_ = r.enc.Encode(fields)
}

type client struct {
	clientID string
	store    tokenStore
	tok      token
	rec      *recorder
	calls    int
	limited  int
}

type apiError struct {
	Status int
	Body   string
}

func (e *apiError) Error() string { return fmt.Sprintf("spotify %d: %s", e.Status, e.Body) }

func (c *client) accessToken(ctx context.Context) (string, error) {
	if time.Until(c.tok.Expiry) > time.Minute {
		return c.tok.AccessToken, nil
	}
	prev := c.tok.RefreshToken
	t, err := refresh(ctx, c.clientID, c.tok)
	if err != nil {
		return "", err
	}
	c.rec.event("refresh", map[string]any{"rotated": t.RefreshToken != prev, "scope": t.Scope})
	c.tok = t
	if err := c.store.save(t); err != nil {
		return "", err
	}
	return t.AccessToken, nil
}

// do calls the Web API, honouring Retry-After on 429 up to three times.
func (c *client) do(ctx context.Context, method, path string, body, out any) (int, error) {
	for attempt := 0; ; attempt++ {
		status, retry, err := c.once(ctx, method, path, body, out)
		if status != http.StatusTooManyRequests || attempt == 3 || isQuotaExceeded(err) {
			return status, err
		}
		c.limited++
		c.rec.event("rate_limited", map[string]any{"path": path, "retry_after_s": retry.Seconds()})
		select {
		case <-ctx.Done():
			return status, ctx.Err()
		case <-time.After(retry):
		}
	}
}

func (c *client) once(ctx context.Context, method, path string, body, out any) (int, time.Duration, error) {
	at, err := c.accessToken(ctx)
	if err != nil {
		return 0, 0, err
	}
	var rd io.Reader
	if body != nil {
		b, err := json.Marshal(body)
		if err != nil {
			return 0, 0, err
		}
		rd = bytes.NewReader(b)
	}
	req, err := http.NewRequestWithContext(ctx, method, apiBase+path, rd)
	if err != nil {
		return 0, 0, err
	}
	req.Header.Set("Authorization", "Bearer "+at)
	if body != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	start := time.Now()
	resp, err := http.DefaultClient.Do(req)
	c.calls++
	if err != nil {
		c.rec.event("call", map[string]any{"method": method, "path": path, "error": err.Error()})
		return 0, 0, err
	}
	defer resp.Body.Close()
	raw, _ := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	c.rec.event("call", map[string]any{
		"method": method, "path": path, "status": resp.StatusCode,
		"latency_ms": time.Since(start).Milliseconds(),
	})
	if resp.StatusCode == http.StatusTooManyRequests {
		return resp.StatusCode, retryAfter(resp.Header.Get("Retry-After")), &apiError{resp.StatusCode, string(raw)}
	}
	if resp.StatusCode >= 300 {
		return resp.StatusCode, 0, &apiError{resp.StatusCode, string(raw)}
	}
	if out != nil && len(raw) > 0 {
		if err := json.Unmarshal(raw, out); err != nil {
			return resp.StatusCode, 0, err
		}
	}
	return resp.StatusCode, 0, nil
}

// isQuotaExceeded reports a quota 429, which must not be retried, as opposed to a rate-limit 429.
func isQuotaExceeded(err error) bool {
	var ae *apiError
	return errors.As(err, &ae) && ae.Status == http.StatusTooManyRequests && strings.Contains(ae.Body, "QUOTA_EXCEEDED")
}

func retryAfter(h string) time.Duration {
	s, err := strconv.Atoi(h)
	if err != nil || s < 1 {
		return time.Second
	}
	return time.Duration(s) * time.Second
}

type device struct {
	ID       string `json:"id"`
	Name     string `json:"name"`
	Type     string `json:"type"`
	IsActive bool   `json:"is_active"`
	Volume   *int   `json:"volume_percent"`
}

type playerState struct {
	Device     device `json:"device"`
	IsPlaying  bool   `json:"is_playing"`
	ProgressMS int    `json:"progress_ms"`
	Timestamp  int64  `json:"timestamp"`
	Item       *struct {
		URI        string `json:"uri"`
		Name       string `json:"name"`
		DurationMS int    `json:"duration_ms"`
	} `json:"item"`
	Context *struct {
		URI string `json:"uri"`
	} `json:"context"`
}

func (c *client) devices(ctx context.Context) ([]device, error) {
	var out struct {
		Devices []device `json:"devices"`
	}
	_, err := c.do(ctx, http.MethodGet, "/me/player/devices", nil, &out)
	return out.Devices, err
}

// state returns nil when nothing is playing (204).
func (c *client) state(ctx context.Context) (*playerState, error) {
	var st playerState
	status, err := c.do(ctx, http.MethodGet, "/me/player", nil, &st)
	if err != nil || status == http.StatusNoContent {
		return nil, err
	}
	return &st, nil
}

func (c *client) play(ctx context.Context, deviceID, uri string) error {
	_, err := c.do(ctx, http.MethodPut, "/me/player/play?device_id="+deviceID, map[string]any{"uris": []string{uri}}, nil)
	return err
}

func (c *client) pause(ctx context.Context, deviceID string) error {
	_, err := c.do(ctx, http.MethodPut, "/me/player/pause?device_id="+deviceID, nil, nil)
	return err
}

func (c *client) seek(ctx context.Context, deviceID string, positionMS int) error {
	_, err := c.do(ctx, http.MethodPut, fmt.Sprintf("/me/player/seek?position_ms=%d&device_id=%s", positionMS, deviceID), nil, nil)
	return err
}

func (c *client) repeatOff(ctx context.Context, deviceID string) error {
	_, err := c.do(ctx, http.MethodPut, "/me/player/repeat?state=off&device_id="+deviceID, nil, nil)
	return err
}
