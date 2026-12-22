// Package store owns the SQLite database: connection setup, embedded migrations and generated queries.
package store

import (
	"context"
	"database/sql"
	"embed"
	"errors"
	"fmt"
	"io/fs"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"time"

	"modernc.org/sqlite"
	sqlite3 "modernc.org/sqlite/lib"

	"github.com/jpmarr/kookbox/internal/store/db"
)

//go:embed migrations/*.sql
var embedded embed.FS

const walTimeout = 5 * time.Second

var connPragmas = []string{
	"busy_timeout(5000)",
	"foreign_keys(1)",
	"synchronous(NORMAL)",
	"recursive_triggers(1)",
}

// Store is an open, migrated kookbox database.
type Store struct {
	*db.Queries
	DB            *sql.DB
	SchemaVersion int
	Path          string
}

// Open opens (creating if needed) the database at path, enables WAL and applies pending migrations.
func Open(ctx context.Context, path string) (*Store, error) {
	migrations, err := fs.Sub(embedded, "migrations")
	if err != nil {
		return nil, err
	}
	return open(ctx, path, migrations)
}

func open(ctx context.Context, path string, migrations fs.FS) (*Store, error) {
	path, err := filepath.Abs(path)
	if err != nil {
		return nil, err
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return nil, err
	}
	sqlDB, err := sql.Open("sqlite", dsn(path))
	if err != nil {
		return nil, err
	}
	s, err := setup(ctx, sqlDB, migrations)
	if err != nil {
		return nil, errors.Join(fmt.Errorf("open %s: %w", path, err), sqlDB.Close())
	}
	s.Path = path
	return s, nil
}

// OpenExisting opens the database at path without creating or migrating it. It refuses a missing file
// or a schema version other than this binary's.
func OpenExisting(ctx context.Context, path string) (*Store, error) {
	migrations, err := fs.Sub(embedded, "migrations")
	if err != nil {
		return nil, err
	}
	ms, err := loadMigrations(migrations)
	if err != nil {
		return nil, err
	}
	if path, err = filepath.Abs(path); err != nil {
		return nil, err
	}
	if fi, err := os.Stat(path); err != nil {
		return nil, err
	} else if fi.IsDir() {
		return nil, fmt.Errorf("%s is a directory", path)
	}
	sqlDB, err := sql.Open("sqlite", dsn(path))
	if err != nil {
		return nil, err
	}
	v, err := userVersion(ctx, sqlDB)
	if err == nil && v != len(ms) {
		err = fmt.Errorf("database schema version %d, this binary wants %d", v, len(ms))
	}
	if err != nil {
		return nil, errors.Join(fmt.Errorf("open %s: %w", path, err), sqlDB.Close())
	}
	return &Store{Queries: db.New(sqlDB), DB: sqlDB, SchemaVersion: v, Path: path}, nil
}

func setup(ctx context.Context, sqlDB *sql.DB, migrations fs.FS) (*Store, error) {
	if err := enableWAL(ctx, sqlDB); err != nil {
		return nil, err
	}
	version, err := migrate(ctx, sqlDB, migrations)
	if err != nil {
		return nil, err
	}
	return &Store{Queries: db.New(sqlDB), DB: sqlDB, SchemaVersion: version}, nil
}

// enableWAL retries because switching journal mode returns SQLITE_BUSY without consulting busy_timeout.
func enableWAL(ctx context.Context, sqlDB *sql.DB) error {
	deadline := time.Now().Add(walTimeout)
	for {
		var mode string
		err := sqlDB.QueryRowContext(ctx, "PRAGMA journal_mode = WAL").Scan(&mode)
		var se *sqlite.Error
		if errors.As(err, &se) && se.Code()&0xff == sqlite3.SQLITE_BUSY && time.Now().Before(deadline) {
			select {
			case <-ctx.Done():
				return ctx.Err()
			case <-time.After(10 * time.Millisecond):
			}
			continue
		}
		if err != nil {
			return fmt.Errorf("enable wal: %w", err)
		}
		if !strings.EqualFold(mode, "wal") {
			return fmt.Errorf("journal_mode is %q, want wal", mode)
		}
		return nil
	}
}

func dsn(path string) string {
	q := url.Values{"_txlock": {"immediate"}}
	for _, p := range connPragmas {
		q.Add("_pragma", p)
	}
	p := filepath.ToSlash(path)
	if filepath.VolumeName(path) != "" && !strings.HasPrefix(p, "/") {
		p = "/" + p
	}
	return (&url.URL{Scheme: "file", Path: p, RawQuery: q.Encode()}).String()
}

// Close closes the database.
func (s *Store) Close() error {
	return s.DB.Close()
}
