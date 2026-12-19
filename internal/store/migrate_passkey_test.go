package store

import (
	"database/sql"
	"path/filepath"
	"testing"
)

func TestExistingPasskeysHaveAnUnknownRelyingParty(t *testing.T) {
	ctx := t.Context()
	path := filepath.Join(t.TempDir(), "k.db")
	old, err := open(ctx, path, migrationsUpTo(t, 26))
	if err != nil {
		t.Fatal(err)
	}
	for _, q := range []string{
		`INSERT INTO users (id, name, created_at) VALUES ('u1', 'Olive', 1)`,
		`INSERT INTO passkeys (id, user_id, credential_id, public_key, attestation_type, attestation_format, flags, name, created_at)
			VALUES ('pk1', 'u1', x'01', x'02', 'none', 'none', 0, 'Laptop', 1)`,
	} {
		if _, err := old.DB.ExecContext(ctx, q); err != nil {
			t.Fatal(err)
		}
	}
	if err := old.Close(); err != nil {
		t.Fatal(err)
	}
	s, err := Open(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	var rp sql.NullString
	if err := s.DB.QueryRowContext(ctx, `SELECT rp_id FROM passkeys WHERE id = 'pk1'`).Scan(&rp); err != nil || rp.Valid {
		t.Fatalf("rp_id %+v %v", rp, err)
	}
}
