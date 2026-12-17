package local

import (
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/decode"
)

// Open decodes the track to source.PCM via an ffmpeg subprocess, starting offset into the track.
func (s *Source) Open(ctx context.Context, ref source.TrackRef, offset time.Duration) (io.ReadCloser, error) {
	if s.ffmpeg == "" {
		return nil, fmt.Errorf("%w: ffmpeg not configured", source.ErrUnavailable)
	}
	v, err := s.lookup(ctx, ref)
	if err != nil {
		return nil, err
	}
	if _, err := os.Stat(v.SourceRef); err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return nil, source.ErrNotFound
		}
		return nil, err
	}
	return decode.Start(ctx, s.ffmpeg, decode.Input{Path: v.SourceRef}, offset)
}
