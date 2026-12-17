package library

import (
	"errors"
	"fmt"
	"os"
	"syscall"
)

// OpenRegular opens path for reading only if it is a regular file and not a symlink, without blocking on FIFOs or devices.
func OpenRegular(path string) (*os.File, error) {
	f, err := openNoFollow(path)
	if errors.Is(err, syscall.ELOOP) {
		err = fmt.Errorf("%s: %w: symlink", path, os.ErrNotExist)
	}
	if err != nil {
		return nil, err
	}
	info, err := f.Stat()
	if err == nil && !info.Mode().IsRegular() {
		err = fmt.Errorf("%s: %w: not a regular file", path, os.ErrNotExist)
	}
	if err != nil {
		_ = f.Close()
		return nil, err
	}
	return f, nil
}
