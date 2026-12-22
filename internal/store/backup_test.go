package store

import (
	"errors"
	"io/fs"
	"os"
	"path/filepath"
	"runtime"
	"testing"
)

func TestBackupSnapshotsUncheckpointedWrites(t *testing.T) {
	s := openTemp(t)
	if _, err := s.EnsureRoom(t.Context(), "den", "Den"); err != nil {
		t.Fatal(err)
	}
	if fi, err := os.Stat(s.Path + "-wal"); err != nil || fi.Size() == 0 {
		t.Fatalf("want the write still in the WAL: %v", err)
	}

	dest := filepath.Join(t.TempDir(), "backups", "kookbox-1.db")
	if err := s.Backup(t.Context(), dest); err != nil {
		t.Fatal(err)
	}
	fi, err := os.Stat(dest)
	if err != nil {
		t.Fatal(err)
	}
	if runtime.GOOS != "windows" && fi.Mode().Perm() != 0o600 {
		t.Fatalf("mode %v, want 0600", fi.Mode().Perm())
	}
	entries, err := os.ReadDir(filepath.Dir(dest))
	if err != nil || len(entries) != 1 {
		t.Fatalf("backup dir holds %v (%v), want only the backup", entries, err)
	}

	b, err := OpenExisting(t.Context(), dest)
	if err != nil {
		t.Fatal(err)
	}
	defer b.Close()
	var check string
	if err := b.DB.QueryRowContext(t.Context(), "PRAGMA integrity_check").Scan(&check); err != nil || check != "ok" {
		t.Fatalf("integrity_check %q, %v", check, err)
	}
	if _, err := b.GetRoomBySlug(t.Context(), "den"); err != nil {
		t.Fatalf("room missing from backup: %v", err)
	}
}

func TestBackupRefusesExistingDest(t *testing.T) {
	s := openTemp(t)
	dest := filepath.Join(t.TempDir(), "kookbox.db")
	if err := os.WriteFile(dest, []byte("keep"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := s.Backup(t.Context(), dest); !errors.Is(err, fs.ErrExist) {
		t.Fatalf("err %v, want ErrExist", err)
	}
	if got, _ := os.ReadFile(dest); string(got) != "keep" {
		t.Fatalf("existing file overwritten: %q", got)
	}
	if err := s.Backup(t.Context(), s.Path); !errors.Is(err, fs.ErrExist) {
		t.Fatalf("backup onto the live db: err %v, want ErrExist", err)
	}
}
