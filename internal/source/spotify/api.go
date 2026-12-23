package spotify

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
)

const (
	maxRetries    = 3
	maxRetryAfter = 30 * time.Second
	maxBody       = 4 << 20
)

// APIError is a Web API failure without a more specific meaning.
type APIError struct {
	Status     int
	Reason     string
	Message    string
	RetryAfter time.Duration
}

func (e *APIError) Error() string {
	msg := fmt.Sprintf("spotify api %d", e.Status)
	if e.Reason != "" {
		msg += " " + e.Reason
	}
	if e.Message != "" {
		msg += ": " + e.Message
	}
	return msg
}

func (a *Account) call(ctx context.Context, method, path string, query url.Values, body, out any) (int, error) {
	for attempt := 0; ; attempt++ {
		status, wait, err := a.once(ctx, method, path, query, body, out)
		if status != http.StatusTooManyRequests || errors.Is(err, ErrQuota) || attempt == maxRetries {
			return status, err
		}
		if d, ok := ctx.Deadline(); ok && time.Until(d) < wait {
			return status, err
		}
		t := time.NewTimer(wait)
		select {
		case <-ctx.Done():
			t.Stop()
			return status, ctx.Err()
		case <-t.C:
		}
	}
}

func (a *Account) once(ctx context.Context, method, path string, query url.Values, body, out any) (int, time.Duration, error) {
	for refreshed := false; ; refreshed = true {
		access, generation, err := a.token(ctx)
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
		u := a.cfg.APIURL + path
		if len(query) > 0 {
			u += "?" + query.Encode()
		}
		req, err := http.NewRequestWithContext(ctx, method, u, rd)
		if err != nil {
			return 0, 0, err
		}
		req.Header.Set("Authorization", "Bearer "+access)
		if body != nil {
			req.Header.Set("Content-Type", "application/json")
		} else if method == http.MethodPut || method == http.MethodPost {
			req.ContentLength = 0
		}
		resp, err := a.http.Do(req)
		if err != nil {
			return 0, 0, fmt.Errorf("spotify api: %w", redactURLError(err))
		}
		raw, rerr := io.ReadAll(io.LimitReader(resp.Body, maxBody))
		resp.Body.Close()
		if rerr != nil {
			return resp.StatusCode, 0, fmt.Errorf("spotify api: %w", rerr)
		}
		if resp.StatusCode == http.StatusUnauthorized && !refreshed {
			a.invalidate(access)
			continue
		}
		if resp.StatusCode >= 300 {
			err := a.apiError(ctx, generation, resp.StatusCode, query.Has("device_id"), raw)
			wait := a.retryAfter(resp.Header.Get("Retry-After"))
			if ae := (*APIError)(nil); errors.As(err, &ae) && resp.StatusCode == http.StatusTooManyRequests {
				ae.RetryAfter = max(wait, retryAfterHeader(resp.Header.Get("Retry-After")))
			}
			return resp.StatusCode, min(wait, maxRetryAfter), err
		}
		if out != nil && resp.StatusCode != http.StatusNoContent && len(bytes.TrimSpace(raw)) > 0 {
			if err := json.Unmarshal(raw, out); err != nil {
				return resp.StatusCode, 0, fmt.Errorf("spotify api: decoding %s: %w", path, err)
			}
		}
		return resp.StatusCode, 0, nil
	}
}

func (a *Account) apiError(ctx context.Context, generation int64, status int, onDevice bool, raw []byte) error {
	var body struct {
		Error struct {
			Reason  string `json:"reason"`
			Message string `json:"message"`
		} `json:"error"`
	}
	_ = json.Unmarshal(raw, &body)
	reason := safeReason(body.Error.Reason)
	switch {
	case reason == "QUOTA_EXCEEDED":
		a.quotaExceeded(ctx, generation)
		return ErrQuota
	case reason == "PREMIUM_REQUIRED":
		return ErrPremiumRequired
	case reason == "NO_ACTIVE_DEVICE":
		return ErrNoActiveDevice
	case status == http.StatusNotFound && onDevice:
		return fmt.Errorf("%w: %w", ErrNoActiveDevice, &APIError{Status: status, Reason: reason, Message: safeMessage(body.Error.Message)})
	case status == http.StatusNotFound:
		return source.ErrNotFound
	}
	return &APIError{Status: status, Reason: reason, Message: safeMessage(body.Error.Message)}
}

// safeMessage keeps Spotify's error text loggable: short and printable.
func safeMessage(s string) string {
	s = strings.Map(func(r rune) rune {
		if r < ' ' || r > '~' {
			return -1
		}
		return r
	}, s)
	if len(s) > 120 {
		s = s[:120]
	}
	return s
}

func safeReason(s string) string {
	if len(s) > 40 {
		return ""
	}
	for _, r := range s {
		if r != '_' && (r < 'A' || r > 'Z') {
			return ""
		}
	}
	return s
}

func (a *Account) retryAfter(h string) time.Duration {
	s, err := strconv.Atoi(h)
	if err != nil || s < 1 {
		return a.minRetry
	}
	return min(time.Duration(s)*time.Second, maxRetryAfter)
}

func retryAfterHeader(h string) time.Duration {
	s, err := strconv.Atoi(h)
	if err != nil || s < 1 {
		return 0
	}
	return time.Duration(s) * time.Second
}

// Device is a Spotify Connect device on the host's account.
type Device struct {
	ID             string `json:"id"`
	Name           string `json:"name"`
	Type           string `json:"type"`
	IsActive       bool   `json:"is_active"`
	Volume         *int   `json:"volume_percent"`
	SupportsVolume bool   `json:"supports_volume"`
}

// PlayerState is GET /me/player.
type PlayerState struct {
	Device     Device `json:"device"`
	IsPlaying  bool   `json:"is_playing"`
	ProgressMS int64  `json:"progress_ms"`
	Item       *struct {
		URI        string `json:"uri"`
		DurationMS int64  `json:"duration_ms"`
	} `json:"item"`
	noProgress bool
}

// UnmarshalJSON records whether Spotify sent a null progress.
func (s *PlayerState) UnmarshalJSON(b []byte) error {
	type plain PlayerState
	var raw struct {
		plain
		ProgressMS *int64 `json:"progress_ms"`
	}
	if err := json.Unmarshal(b, &raw); err != nil {
		return err
	}
	*s = PlayerState(raw.plain)
	s.noProgress = raw.ProgressMS == nil
	if raw.ProgressMS != nil {
		s.ProgressMS = *raw.ProgressMS
	}
	return nil
}

// Progress is how far into the item playback is, and whether Spotify said.
func (s *PlayerState) Progress() (time.Duration, bool) {
	return time.Duration(s.ProgressMS) * time.Millisecond, !s.noProgress
}

// Devices lists the host's Connect devices.
func (a *Account) Devices(ctx context.Context) ([]Device, error) {
	var out struct {
		Devices []Device `json:"devices"`
	}
	_, err := a.call(ctx, http.MethodGet, "/me/player/devices", nil, nil, &out)
	return out.Devices, err
}

// State returns the playback state, or nil when nothing is loaded.
func (a *Account) State(ctx context.Context) (*PlayerState, error) {
	var st PlayerState
	status, err := a.call(ctx, http.MethodGet, "/me/player", nil, nil, &st)
	if err != nil || status == http.StatusNoContent {
		return nil, err
	}
	return &st, nil
}

// Play starts one track on a device, from the given position.
func (a *Account) Play(ctx context.Context, deviceID, uri string, from time.Duration) error {
	body := map[string]any{"uris": []string{uri}}
	if from > 0 {
		body["position_ms"] = from.Milliseconds()
	}
	_, err := a.call(ctx, http.MethodPut, "/me/player/play", url.Values{"device_id": {deviceID}}, body, nil)
	return err
}

// Resume continues the current track on a device.
func (a *Account) Resume(ctx context.Context, deviceID string) error {
	_, err := a.call(ctx, http.MethodPut, "/me/player/play", url.Values{"device_id": {deviceID}}, nil, nil)
	return err
}

// Pause pauses a device.
func (a *Account) Pause(ctx context.Context, deviceID string) error {
	_, err := a.call(ctx, http.MethodPut, "/me/player/pause", url.Values{"device_id": {deviceID}}, nil, nil)
	return err
}

// RepeatOff turns repeat off on a device.
func (a *Account) RepeatOff(ctx context.Context, deviceID string) error {
	_, err := a.call(ctx, http.MethodPut, "/me/player/repeat", url.Values{"state": {"off"}, "device_id": {deviceID}}, nil, nil)
	return err
}

// SetVolume sets a device's volume, 0 to 100.
func (a *Account) SetVolume(ctx context.Context, deviceID string, volume int) error {
	q := url.Values{"volume_percent": {strconv.Itoa(max(0, min(100, volume)))}, "device_id": {deviceID}}
	_, err := a.call(ctx, http.MethodPut, "/me/player/volume", q, nil, nil)
	return err
}
