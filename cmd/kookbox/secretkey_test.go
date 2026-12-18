package main

import (
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"testing"

	"github.com/jpmarr/kookbox/internal/seal"
)

func sameKey(t *testing.T, a, b seal.Key) bool {
	t.Helper()
	sealed, err := a.Seal([]byte("x"), "ad")
	if err != nil {
		t.Fatal(err)
	}
	_, err = b.Open(sealed, "ad")
	return err == nil
}

func TestSecretKeyIsCreatedOnceAndReused(t *testing.T) {
	dir := t.TempDir()
	if err := os.WriteFile(filepath.Join(dir, ".secret-left.tmp"), []byte("junk"), 0o600); err != nil {
		t.Fatal(err)
	}
	first, err := secretKeyFromDir(dir, discard())
	if err != nil {
		t.Fatal(err)
	}
	fi, err := os.Stat(filepath.Join(dir, secretKeyFile))
	if err != nil {
		t.Fatal(err)
	}
	if runtime.GOOS != "windows" && fi.Mode().Perm() != 0o600 {
		t.Fatalf("mode %v", fi.Mode())
	}
	again, err := secretKeyFromDir(dir, discard())
	if err != nil || !sameKey(t, first, again) {
		t.Fatalf("second start: %v", err)
	}
	entries, _ := os.ReadDir(dir)
	if len(entries) != 2 {
		t.Fatalf("files left behind: %v", entries)
	}
}

func TestSecretKeyRacingStartsAgree(t *testing.T) {
	dir := t.TempDir()
	keys := make([]seal.Key, 8)
	var wg sync.WaitGroup
	for i := range keys {
		wg.Go(func() {
			k, err := secretKeyFromDir(dir, discard())
			if err != nil {
				t.Error(err)
			}
			keys[i] = k
		})
	}
	wg.Wait()
	for _, k := range keys[1:] {
		if !sameKey(t, keys[0], k) {
			t.Fatal("racing starts generated different keys")
		}
	}
}

func TestSecretKeyRefusesUnsafeOrBrokenFiles(t *testing.T) {
	cases := map[string]func(dir, path string) error{
		"corrupt": func(_, path string) error { return os.WriteFile(path, []byte("not a key\n"), 0o600) },
		"empty":   func(_, path string) error { return os.WriteFile(path, nil, 0o600) },
		"symlink": func(dir, path string) error {
			target := filepath.Join(dir, "elsewhere")
			if err := os.WriteFile(target, []byte(seal.GenerateKey()), 0o600); err != nil {
				return err
			}
			return os.Symlink(target, path)
		},
	}
	if runtime.GOOS != "windows" {
		cases["world readable"] = func(_, path string) error {
			if err := os.WriteFile(path, []byte(seal.GenerateKey()), 0o600); err != nil {
				return err
			}
			return os.Chmod(path, 0o644)
		}
	}
	for name, setup := range cases {
		dir := t.TempDir()
		path := filepath.Join(dir, secretKeyFile)
		if err := setup(dir, path); err != nil {
			t.Fatal(err)
		}
		if _, err := secretKeyFromDir(dir, discard()); err == nil || !strings.Contains(err.Error(), secretKeyFile) {
			t.Errorf("%s: %v", name, err)
		}
	}
}

func TestEnvSecretKeyWinsOverTheFile(t *testing.T) {
	raw := seal.GenerateKey()
	want, _ := seal.ParseKey(raw)
	e := fakeEnv{"KOOKBOX_SECRET_KEY": raw}
	cfg, err := spotifyFromEnv(e.env(), ":8080")
	if err != nil || !sameKey(t, want, cfg.key) {
		t.Fatalf("env key: %v", err)
	}
	if _, ok := e["KOOKBOX_SECRET_KEY"]; ok {
		t.Fatal("secret key left in the environment")
	}
	keyFile := filepath.Join(t.TempDir(), "k")
	if err := os.WriteFile(keyFile, []byte(raw+"\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	fe := fakeEnv{"KOOKBOX_SECRET_KEY_FILE": keyFile}.env()
	fe.readFile = os.ReadFile
	cfg, err = spotifyFromEnv(fe, ":8080")
	if err != nil || !sameKey(t, want, cfg.key) {
		t.Fatalf("env key file: %v", err)
	}
}
