package main

import (
	"context"
	"fmt"
	"net/http"
	"net/url"
	"os/exec"
	"strings"
	"time"
)

// pollInterval spaces /me/player polls: slow mid-track, fast as the expected end approaches.
func pollInterval(remaining time.Duration) time.Duration {
	switch {
	case remaining > 20*time.Second:
		return 10 * time.Second
	case remaining > 5*time.Second:
		return 2 * time.Second
	default:
		return 500 * time.Millisecond
	}
}

func findDevice(ctx context.Context, c *client, want string) (device, error) {
	ds, err := c.devices(ctx)
	if err != nil {
		return device{}, err
	}
	for _, d := range ds {
		if want == "" && d.Type == "Computer" || d.ID == want || strings.EqualFold(d.Name, want) {
			return d, nil
		}
	}
	names := make([]string, len(ds))
	for i, d := range ds {
		names[i] = d.Name + " (" + d.Type + ")"
	}
	return device{}, fmt.Errorf("device %q not found; available: %s", want, strings.Join(names, ", "))
}

// startPlayback plays uri and returns how long until /me/player shows a fresh track progressing.
// The reported URI may differ from uri because Spotify relinks tracks per market.
func startPlayback(ctx context.Context, c *client, dev device, uri string) (*playerState, time.Duration, error) {
	t0 := time.Now()
	if err := c.play(ctx, dev.ID, uri); err != nil {
		return nil, 0, err
	}
	for time.Since(t0) < 10*time.Second {
		st, err := c.state(ctx)
		if err != nil {
			return nil, 0, err
		}
		fresh := st != nil && st.ProgressMS > 0 && time.Duration(st.ProgressMS)*time.Millisecond <= time.Since(t0)+time.Second
		if fresh && st.IsPlaying && st.Item != nil {
			if st.Item.URI != uri {
				c.rec.event("relinked", map[string]any{"requested": uri, "playing": st.Item.URI})
			}
			return st, time.Since(t0), nil
		}
		if st != nil {
			seen := map[string]any{"is_playing": st.IsPlaying, "progress_ms": st.ProgressMS, "device": st.Device.Name}
			if st.Item != nil {
				seen["uri"] = st.Item.URI
			}
			c.rec.event("waiting_start", seen)
		}
		time.Sleep(150 * time.Millisecond)
	}
	return nil, 0, fmt.Errorf("%s did not start within 10s", uri)
}

type watchResult struct {
	Strategy      string
	DurationMS    int
	DetectErrorMS int64
	Polls         int
	After         string
}

// watchTrack plays uri to its end and measures how accurately the end is detected.
// strategy "timer" pauses at the predicted end; "poll" waits until polling sees the track change or stop.
func watchTrack(ctx context.Context, c *client, rec *recorder, dev device, uri, strategy string, fromEnd, observeAfter time.Duration) (watchResult, error) {
	res := watchResult{Strategy: strategy}
	if err := c.repeatOff(ctx, dev.ID); err != nil {
		return res, err
	}
	st, startLag, err := startPlayback(ctx, c, dev, uri)
	if err != nil {
		return res, err
	}
	if pos := st.Item.DurationMS - int(fromEnd.Milliseconds()); fromEnd > 0 && pos > st.ProgressMS {
		if err := c.seek(ctx, dev.ID, pos); err != nil {
			return res, err
		}
		time.Sleep(time.Second)
		if st, err = c.state(ctx); err != nil || st == nil || st.Item == nil {
			return res, fmt.Errorf("state after seek: %w", err)
		}
		rec.event("seeked", map[string]any{"target_ms": pos, "progress_ms": st.ProgressMS})
	}
	uri = st.Item.URI
	res.DurationMS = st.Item.DurationMS
	end := time.Now().Add(time.Duration(st.Item.DurationMS-st.ProgressMS) * time.Millisecond)
	rec.event("started", map[string]any{"uri": uri, "start_lag_ms": startLag.Milliseconds(), "duration_ms": res.DurationMS, "progress_ms": st.ProgressMS})

	for {
		remaining := time.Until(end)
		if strategy == "timer" && remaining <= 0 {
			if err := c.pause(ctx, dev.ID); err != nil {
				return res, err
			}
			rec.event("timer_pause", map[string]any{"late_ms": -remaining.Milliseconds()})
			break
		}
		wait := pollInterval(remaining)
		if strategy == "timer" && wait > remaining {
			wait = remaining
		}
		time.Sleep(wait)
		if strategy == "timer" && time.Until(end) <= 0 {
			continue
		}
		st, err := c.state(ctx)
		res.Polls++
		if err != nil {
			return res, err
		}
		ended := st == nil || !st.IsPlaying || st.Item == nil || st.Item.URI != uri
		if st != nil && st.Item != nil && st.Item.URI == uri {
			predicted := time.Duration(st.Item.DurationMS-st.ProgressMS) * time.Millisecond
			drift := time.Until(end) - predicted
			rec.event("poll", map[string]any{"progress_ms": st.ProgressMS, "is_playing": st.IsPlaying, "drift_ms": drift.Milliseconds()})
			if st.IsPlaying {
				end = time.Now().Add(predicted)
			}
		}
		if ended {
			res.DetectErrorMS = -time.Until(end).Milliseconds()
			if st != nil && st.Item != nil {
				res.After = st.Item.URI
			}
			rec.event("end_detected", map[string]any{"error_ms": res.DetectErrorMS, "now_playing": res.After, "is_playing": st != nil && st.IsPlaying})
			break
		}
	}

	deadline := time.Now().Add(observeAfter)
	for time.Now().Before(deadline) {
		time.Sleep(2 * time.Second)
		st, err := c.state(ctx)
		if err != nil {
			return res, err
		}
		after := map[string]any{"is_playing": st != nil && st.IsPlaying}
		if st != nil && st.Item != nil {
			after["uri"] = st.Item.URI
			after["progress_ms"] = st.ProgressMS
			if st.IsPlaying && st.Item.URI != uri {
				res.After = st.Item.URI
			}
		}
		rec.event("after_end", after)
	}
	return res, nil
}

// localClip plays a sine tone on the Mac's default output through ffmpeg until ctx ends.
func localClip(ctx context.Context, ffmpeg string) *exec.Cmd {
	return exec.CommandContext(ctx, ffmpeg, "-hide_banner", "-loglevel", "error",
		"-re", "-f", "lavfi", "-i", "sine=frequency=330:sample_rate=48000",
		"-f", "audiotoolbox", "-")
}

type handbackResult struct {
	OursToSpotifyMS []int64
	SpotifyToOursMS []int64
}

// handback alternates our audio and Spotify, recording API-visible gaps at each edge.
func handback(ctx context.Context, c *client, rec *recorder, dev device, uri, ffmpeg string, rounds int, segment time.Duration) (handbackResult, error) {
	var res handbackResult
	for i := 0; i < rounds; i++ {
		lctx, stop := context.WithCancel(ctx)
		cmd := localClip(lctx, ffmpeg)
		if err := cmd.Start(); err != nil {
			stop()
			return res, fmt.Errorf("start ffmpeg: %w", err)
		}
		rec.event("ours_start", map[string]any{"round": i})
		time.Sleep(segment)
		stop()
		_ = cmd.Wait()
		ourStop := time.Now()
		rec.event("ours_stop", map[string]any{"round": i})

		_, lag, err := startPlayback(ctx, c, dev, uri)
		if err != nil {
			return res, err
		}
		res.OursToSpotifyMS = append(res.OursToSpotifyMS, time.Since(ourStop).Milliseconds())
		rec.event("spotify_audible", map[string]any{"round": i, "api_lag_ms": lag.Milliseconds(), "gap_ms": time.Since(ourStop).Milliseconds()})
		time.Sleep(segment)

		t0 := time.Now()
		if err := c.pause(ctx, dev.ID); err != nil {
			return res, err
		}
		for {
			st, err := c.state(ctx)
			if err != nil {
				return res, err
			}
			if st == nil || !st.IsPlaying {
				break
			}
			time.Sleep(100 * time.Millisecond)
		}
		res.SpotifyToOursMS = append(res.SpotifyToOursMS, time.Since(t0).Milliseconds())
		rec.event("spotify_paused", map[string]any{"round": i, "gap_ms": time.Since(t0).Milliseconds()})
	}
	return res, nil
}

type searchProbe struct {
	Query  string
	Limit  int
	Offset int
	Status int
	Items  int
	Total  int
	Error  string
}

func searchProbes(ctx context.Context, c *client, queries []string) []searchProbe {
	var out []searchProbe
	probe := func(q string, limit, offset int) {
		v := url.Values{"q": {q}, "type": {"track"}, "offset": {fmt.Sprint(offset)}}
		if limit > 0 {
			v.Set("limit", fmt.Sprint(limit))
		}
		var body struct {
			Tracks struct {
				Items []struct {
					Name    string `json:"name"`
					Artists []struct {
						Name string `json:"name"`
					} `json:"artists"`
				} `json:"items"`
				Total int `json:"total"`
			} `json:"tracks"`
		}
		status, err := c.do(ctx, http.MethodGet, "/search?"+v.Encode(), nil, &body)
		p := searchProbe{Query: q, Limit: limit, Offset: offset, Status: status, Items: len(body.Tracks.Items), Total: body.Tracks.Total}
		if err != nil {
			p.Error = err.Error()
		}
		out = append(out, p)
	}
	for _, limit := range []int{0, 10, 11, 20, 50} {
		probe(queries[0], limit, 0)
	}
	for _, q := range queries {
		for offset := 0; offset < 40; offset += 10 {
			probe(q, 10, offset)
		}
	}
	return out
}
