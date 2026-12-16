package library

import (
	"errors"
	"io/fs"
	"os"
	"path/filepath"
)

// canonical resolves symlinks like filepath.EvalSymlinks, but tolerates a missing tail,
// so a root on an offline disk keeps the path it was indexed under.
func canonical(path string) (string, error) {
	return resolve(filepath.Clean(path), 0)
}

func resolve(path string, depth int) (string, error) {
	if depth > 255 {
		return "", errors.New("too many levels of symbolic links")
	}
	resolved, err := filepath.EvalSymlinks(path)
	if err == nil {
		return resolved, nil
	}
	if !errors.Is(err, fs.ErrNotExist) {
		return "", err
	}
	parent := filepath.Dir(path)
	if parent == path {
		return path, nil
	}
	dir, err := resolve(parent, depth+1)
	if err != nil {
		return "", err
	}
	joined := filepath.Join(dir, filepath.Base(path))
	info, err := os.Lstat(joined)
	switch {
	case errors.Is(err, fs.ErrNotExist):
		return joined, nil
	case err != nil:
		return "", err
	case info.Mode()&fs.ModeSymlink == 0:
		return joined, nil
	}
	target, err := os.Readlink(joined)
	if err != nil {
		return "", err
	}
	if !filepath.IsAbs(target) {
		target = filepath.Join(dir, target)
	}
	return resolve(target, depth+1)
}
