package main

import (
	"context"
	"fmt"
	"io"
	"os"
	"strings"
	"time"

	"github.com/jpmarr/kookbox/internal/mixer"
	"github.com/jpmarr/kookbox/internal/source/decode"
)

type captureSpec struct {
	format string
	device string
}

type roomCaptures map[string]captureSpec

func capturesFromEnv() (roomCaptures, error) {
	c, err := parseCaptures(os.Getenv("KOOKBOX_CAPTURE"))
	if err != nil {
		return nil, fmt.Errorf("KOOKBOX_CAPTURE: %w", err)
	}
	return c, nil
}

func parseCaptures(v string) (roomCaptures, error) {
	out := roomCaptures{}
	for entry := range strings.FieldsFuncSeq(v, func(r rune) bool { return r == ';' || r == '\n' }) {
		entry = strings.TrimSpace(entry)
		if entry == "" {
			continue
		}
		slug, input, _ := strings.Cut(entry, "=")
		format, device, _ := strings.Cut(input, ":")
		slug, format = strings.TrimSpace(slug), strings.TrimSpace(format)
		if slug == "" || format == "" || device == "" {
			return nil, fmt.Errorf("want <room>=<format>:<device>, e.g. main=avfoundation::1, got %q", entry)
		}
		if _, dup := out[slug]; dup {
			return nil, fmt.Errorf("room %s has more than one capture input", slug)
		}
		out[slug] = captureSpec{format: format, device: device}
	}
	return out, nil
}

func (c captureSpec) item(ffmpeg string) *mixer.Item {
	return &mixer.Item{ID: "capture", Open: func(ctx context.Context, _ time.Duration) (io.ReadCloser, error) {
		return decode.Start(ctx, ffmpeg, decode.Input{Device: c.device, DeviceFormat: c.format}, 0)
	}}
}
