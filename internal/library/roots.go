package library

import (
	"errors"
	"io/fs"
	"os"
	"path/filepath"
	"slices"
	"strings"
)

var errUnresolvable = errors.New("root can't be resolved")

// canonical resolves symlinks like filepath.EvalSymlinks, but follows dangling links through a missing tail,
// so a root on an offline disk keeps the path it was indexed under. verified is false when part of the path
// was missing, since a link inside the missing part can't be seen.
func canonical(path string) (resolved string, verified bool, err error) {
	if r, err := filepath.EvalSymlinks(path); err == nil {
		return r, true, nil
	} else if !errors.Is(err, fs.ErrNotExist) {
		return "", false, err
	}
	r, err := resolveMissing(filepath.Clean(path), 0)
	return r, false, err
}

func resolveMissing(path string, depth int) (string, error) {
	if depth > 255 {
		return "", errUnresolvable
	}
	if r, err := filepath.EvalSymlinks(path); err == nil {
		return r, nil
	} else if !errors.Is(err, fs.ErrNotExist) {
		return "", err
	}
	parent := filepath.Dir(path)
	if parent == path {
		return path, nil
	}
	dir, err := resolveMissing(parent, depth+1)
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
	if slices.Contains(strings.Split(filepath.ToSlash(target), "/"), "..") {
		return "", errUnresolvable
	}
	if !filepath.IsAbs(target) {
		target = filepath.Join(dir, target)
	}
	return resolveMissing(filepath.Clean(target), depth+1)
}
