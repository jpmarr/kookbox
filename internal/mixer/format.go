// Package mixer turns a room's sequence of items into one continuous, paced MP3 stream (ADR-0008).
package mixer

import "time"

const (
	// SampleRate is the PCM rate items must produce and the unit of StreamPos.
	SampleRate = 48000
	channels   = 2
	frameBytes = channels * 2

	blockFrames = SampleRate / 50
	blockPeriod = 20 * time.Millisecond
	skipFade    = SampleRate / 100
	ringSeconds = 2
	maxDecoders = 7

	// MaxCrossfade bounds Config.Crossfade.
	MaxCrossfade = 12 * time.Second
)

// StreamPos counts sample frames since the mixer started.
type StreamPos int64

// Duration converts the position to elapsed stream time.
func (p StreamPos) Duration() time.Duration {
	return framesDuration(int64(p))
}

// Millis converts the position to the protocol's milliseconds.
func (p StreamPos) Millis() int64 { return int64(p) * 1000 / SampleRate }

func framesFor(d time.Duration) int { return int(d * SampleRate / time.Second) }
