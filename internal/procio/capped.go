// Package procio holds small helpers for running external processes.
package procio

import (
	"bytes"
	"sync"
)

// StderrLimit is the usual cap for a subprocess's captured stderr.
const StderrLimit = 4 << 10

// CappedBuffer keeps the first Limit bytes written to it and discards the rest. It is safe for concurrent use.
type CappedBuffer struct {
	Limit int

	mu  sync.Mutex
	buf bytes.Buffer
}

// NewStderr returns a buffer capped at StderrLimit.
func NewStderr() *CappedBuffer { return &CappedBuffer{Limit: StderrLimit} }

// Write implements io.Writer and never fails.
func (c *CappedBuffer) Write(p []byte) (int, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if room := c.Limit - c.buf.Len(); room > 0 {
		c.buf.Write(p[:min(len(p), room)])
	}
	return len(p), nil
}

// Bytes returns a copy of what was kept.
func (c *CappedBuffer) Bytes() []byte {
	c.mu.Lock()
	defer c.mu.Unlock()
	return bytes.Clone(c.buf.Bytes())
}

// Text returns what was kept, trimmed of surrounding whitespace.
func (c *CappedBuffer) Text() string { return string(bytes.TrimSpace(c.Bytes())) }
