package main

import (
	"context"
	"log"
	"net/http"
	"os"
	"strconv"
	"time"
)

// StreamOpts selects the response shape served to the speaker.
type StreamOpts struct {
	Kbps       int
	ICY        bool
	FakeLength bool
}

// LiveStream loops an MP3 file at its bitrate, so it looks like an endless radio stream.
func LiveStream(file string, o StreamOpts) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		log.Printf("stream %s %s from %s ua=%q icy-metadata=%q range=%q",
			r.Proto, r.Method, r.RemoteAddr, r.UserAgent(), r.Header.Get("Icy-MetaData"), r.Header.Get("Range"))
		h := w.Header()
		h.Set("Content-Type", "audio/mpeg")
		h.Set("Cache-Control", "no-store")
		if o.ICY {
			h.Set("icy-name", "Kookbox spike")
			h.Set("icy-br", strconv.Itoa(o.Kbps))
		}
		if o.FakeLength {
			h.Set("Content-Length", strconv.FormatInt(1<<40, 10))
		}
		if r.Method == http.MethodHead {
			return
		}
		start := time.Now()
		n, err := pace(r.Context(), w, file, o.Kbps)
		log.Printf("stream ended after %s, %d bytes: %v", time.Since(start).Round(time.Millisecond), n, err)
	})
}

func pace(ctx context.Context, w http.ResponseWriter, file string, kbps int) (int64, error) {
	data, err := os.ReadFile(file)
	if err != nil {
		return 0, err
	}
	const tick = 100 * time.Millisecond
	chunk := kbps * 1000 / 8 / int(time.Second/tick)
	rc := http.NewResponseController(w)
	t := time.NewTicker(tick)
	defer t.Stop()
	var sent int64
	pos := 0
	for {
		end := min(pos+chunk, len(data))
		if _, err := w.Write(data[pos:end]); err != nil {
			return sent, err
		}
		sent += int64(end - pos)
		if err := rc.Flush(); err != nil {
			return sent, err
		}
		pos = end
		if pos == len(data) {
			pos = 0
		}
		select {
		case <-ctx.Done():
			return sent, ctx.Err()
		case <-t.C:
		}
	}
}
