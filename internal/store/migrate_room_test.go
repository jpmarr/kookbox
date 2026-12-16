package store

import (
	"io/fs"
	"path/filepath"
	"testing"
	"testing/fstest"

	"github.com/jpmarr/kookbox/internal/store/db"
)

func migrationsUpTo(t *testing.T, version int) fs.FS {
	t.Helper()
	sub, err := fs.Sub(embedded, "migrations")
	if err != nil {
		t.Fatal(err)
	}
	ms, err := loadMigrations(sub)
	if err != nil {
		t.Fatal(err)
	}
	out := fstest.MapFS{}
	for _, m := range ms[:version] {
		out[m.name] = &fstest.MapFile{Data: []byte(m.sql)}
	}
	return out
}

func TestRoomActorMigrationKeepsQueueIDsAndCycle(t *testing.T) {
	ctx := t.Context()
	path := filepath.Join(t.TempDir(), "k.db")
	old, err := open(ctx, path, migrationsUpTo(t, 3))
	if err != nil {
		t.Fatal(err)
	}
	res, err := old.DB.ExecContext(ctx, `INSERT INTO rooms (slug, name, created_at) VALUES ('r', 'R', 1)`)
	if err != nil {
		t.Fatal(err)
	}
	roomID, _ := res.LastInsertId()
	track := seedTrack(t, old, "a", "a", "X", "Y")
	for range 2 {
		if _, err := old.DB.ExecContext(ctx,
			`INSERT INTO queue_entries (room_id, position, track_id, kind, requested_by, created_at)
			 SELECT ?, coalesce(max(position), 0) + 1, ?, 'request', 7, 1 FROM queue_entries`, roomID, track); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := old.DB.ExecContext(ctx, `DELETE FROM queue_entries WHERE id = 2`); err != nil {
		t.Fatal(err)
	}
	if _, err := old.DB.ExecContext(ctx, `INSERT INTO shuffle_bag (room_id, track_id, cycle) VALUES (?, ?, 4)`, roomID, track); err != nil {
		t.Fatal(err)
	}
	if err := old.Close(); err != nil {
		t.Fatal(err)
	}

	s, err := Open(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	if c, err := s.GetRoomCycle(ctx, roomID); err != nil || c != 4 {
		t.Fatalf("cycle %d, %v; want 4", c, err)
	}
	q, err := s.ListQueue(ctx, roomID)
	if err != nil || len(q) != 1 || q[0].RequestedBy.String != "7" {
		t.Fatalf("queue %+v, %v", q, err)
	}
	id, err := s.InsertQueueEntry(ctx, db.InsertQueueEntryParams{RoomID: roomID, Position: 5, Kind: "filler", CreatedAt: 1, TrackID: track})
	if err != nil || id != 3 {
		t.Fatalf("new entry id %d, %v; want 3 (ids are never reused)", id, err)
	}
}
