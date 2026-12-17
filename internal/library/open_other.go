//go:build !unix

package library

import (
	"fmt"
	"os"
)

func openNonblocking(path string) (*os.File, error) { return os.Open(path) }

func openNoFollow(path string) (*os.File, error) {
	if info, err := os.Lstat(path); err == nil && info.Mode()&os.ModeSymlink != 0 {
		return nil, fmt.Errorf("%s: %w: symlink", path, os.ErrNotExist)
	}
	return os.Open(path)
}
