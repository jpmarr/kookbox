package store

import (
	"context"
	"database/sql"
	"errors"
	"time"

	"modernc.org/sqlite"
	sqlite3 "modernc.org/sqlite/lib"

	"github.com/jpmarr/kookbox/internal/store/db"
)

var (
	// ErrEmptyName is returned when an artist name or album title has no identity key.
	ErrEmptyName = errors.New("store: empty name")
	// ErrConflict is returned when a rename would collide with an existing artist or album.
	ErrConflict = errors.New("store: name conflict")
)

// InTx runs fn in a write transaction, committing when it returns nil.
func (s *Store) InTx(ctx context.Context, fn func(q *db.Queries) error) (err error) {
	tx, err := s.DB.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	if err := fn(s.WithTx(tx)); err != nil {
		return errors.Join(err, tx.Rollback())
	}
	return tx.Commit()
}

// PutArtist returns the id of the artist whose NameKey matches name, creating it if needed.
func PutArtist(ctx context.Context, q *db.Queries, name string) (int64, error) {
	key := NameKey(name)
	if key == "" {
		return 0, ErrEmptyName
	}
	return q.UpsertArtist(ctx, db.UpsertArtistParams{Name: name, NameKey: key})
}

// PutAlbum returns the id of artistID's album whose NameKey matches title, creating it if needed.
func PutAlbum(ctx context.Context, q *db.Queries, artistID sql.NullInt64, title string, year sql.NullInt64) (int64, error) {
	key := NameKey(title)
	if key == "" {
		return 0, ErrEmptyName
	}
	return q.UpsertAlbum(ctx, db.UpsertAlbumParams{ArtistID: artistID, Title: title, TitleKey: key, Year: year})
}

// RenameArtist renames an artist, returning ErrConflict if another artist already has the new identity.
func RenameArtist(ctx context.Context, q *db.Queries, id int64, name string) error {
	key := NameKey(name)
	if key == "" {
		return ErrEmptyName
	}
	return conflict(q.RenameArtist(ctx, db.RenameArtistParams{Name: name, NameKey: key, ID: id}))
}

// RenameAlbum renames an album, returning ErrConflict if the artist already has an album with the new identity.
func RenameAlbum(ctx context.Context, q *db.Queries, id int64, title string) error {
	key := NameKey(title)
	if key == "" {
		return ErrEmptyName
	}
	return conflict(q.RenameAlbum(ctx, db.RenameAlbumParams{Title: title, TitleKey: key, ID: id}))
}

func conflict(err error) error {
	var se *sqlite.Error
	if errors.As(err, &se) && se.Code() == sqlite3.SQLITE_CONSTRAINT_UNIQUE {
		return ErrConflict
	}
	return err
}

// EnsureRoom creates a room with slug when there are no rooms, and returns the first room.
func (s *Store) EnsureRoom(ctx context.Context, slug, name string) (db.Room, error) {
	var room db.Room
	err := s.InTx(ctx, func(q *db.Queries) error {
		rows, err := q.ListRooms(ctx)
		if err != nil {
			return err
		}
		if len(rows) > 0 {
			room = rows[0]
			return nil
		}
		room, err = q.CreateRoom(ctx, db.CreateRoomParams{Slug: slug, Name: name, CreatedAt: time.Now().UnixMilli()})
		return err
	})
	return room, err
}
