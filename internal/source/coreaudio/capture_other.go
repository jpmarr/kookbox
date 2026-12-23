//go:build !darwin

package coreaudio

import (
	"errors"
	"io"
)

// Open always fails: there is no CoreAudio on this platform.
func Open(string) (io.ReadCloser, error) {
	return nil, errors.New("coreaudio: only available on macOS")
}
