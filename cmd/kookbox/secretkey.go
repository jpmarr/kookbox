package main

import (
	"errors"
	"fmt"
	"io"
	"io/fs"
	"log/slog"
	"os"
	"path/filepath"
	"runtime"

	"github.com/jpmarr/kookbox/internal/seal"
)

const secretKeyFile = "secret.key"

// secretKeyFromDir reads the data directory's secret key, creating it on first use.
func secretKeyFromDir(dir string, logger *slog.Logger) (seal.Key, error) {
	path := filepath.Join(dir, secretKeyFile)
	key, err := readSecretKey(path)
	if !errors.Is(err, fs.ErrNotExist) {
		return key, err
	}
	created, err := createSecretKey(path)
	if err != nil {
		return seal.Key{}, err
	}
	if created {
		logger.Warn("generated a secret key for Spotify; back it up together with the database", "path", path)
	}
	return readSecretKey(path)
}

func readSecretKey(path string) (seal.Key, error) {
	fi, err := os.Lstat(path)
	if err != nil {
		return seal.Key{}, err
	}
	switch {
	case !fi.Mode().IsRegular():
		return seal.Key{}, fmt.Errorf("%s: not a regular file", path)
	case runtime.GOOS != "windows" && fi.Mode().Perm()&0o077 != 0:
		return seal.Key{}, fmt.Errorf("%s: readable by other users; run chmod 600 %s", path, path)
	}
	f, err := os.Open(path)
	if err != nil {
		return seal.Key{}, err
	}
	defer f.Close()
	if opened, err := f.Stat(); err != nil || !os.SameFile(fi, opened) {
		return seal.Key{}, fmt.Errorf("%s: changed while being read", path)
	}
	b, err := io.ReadAll(io.LimitReader(f, 1024))
	if err != nil {
		return seal.Key{}, fmt.Errorf("%s: %w", path, err)
	}
	key, err := seal.ParseKey(string(b))
	if err != nil {
		return seal.Key{}, fmt.Errorf("%s: %w (restore it from the backup taken with the database)", path, err)
	}
	return key, nil
}

// createSecretKey publishes a fully written key, or reports false if another process got there first.
func createSecretKey(path string) (bool, error) {
	tmp, err := os.CreateTemp(filepath.Dir(path), ".secret-*.tmp")
	if err != nil {
		return false, err
	}
	defer os.Remove(tmp.Name())
	_, err = tmp.WriteString(seal.GenerateKey() + "\n")
	if err == nil {
		err = tmp.Sync()
	}
	if cerr := tmp.Close(); err == nil {
		err = cerr
	}
	if err != nil {
		return false, err
	}
	if err := os.Link(tmp.Name(), path); errors.Is(err, fs.ErrExist) {
		return false, nil
	} else if err != nil {
		return false, err
	}
	if d, err := os.Open(filepath.Dir(path)); err == nil {
		_ = d.Sync()
		_ = d.Close()
	}
	return true, nil
}
