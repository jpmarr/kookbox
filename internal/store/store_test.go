package store

import (
	"context"
	"database/sql"
	"errors"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"testing/fstest"

	"github.com/jpmarr/kookbox/internal/store/db"
)

func openTemp(t *testing.T) *Store {
	t.Helper()
	s, err := Open(t.Context(), filepath.Join(t.TempDir(), "nested", "kookbox.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = s.Close() })
	return s
}

func embeddedCount(t *testing.T) int {
	t.Helper()
	sub, err := fs.Sub(embedded, "migrations")
	if err != nil {
		t.Fatal(err)
	}
	ms, err := loadMigrations(sub)
	if err != nil {
		t.Fatal(err)
	}
	return len(ms)
}

func TestOpenMigratesToLatest(t *testing.T) {
	path := filepath.Join(t.TempDir(), "kookbox.db")
	s, err := Open(t.Context(), path)
	if err != nil {
		t.Fatal(err)
	}
	want := embeddedCount(t)
	if s.SchemaVersion != want || want == 0 {
		t.Fatalf("schema version %d, want %d", s.SchemaVersion, want)
	}
	if err := s.Close(); err != nil {
		t.Fatal(err)
	}

	s, err = Open(t.Context(), path)
	if err != nil {
		t.Fatalf("reopen: %v", err)
	}
	defer s.Close()
	if s.SchemaVersion != want {
		t.Fatalf("reopened schema version %d, want %d", s.SchemaVersion, want)
	}
}

func TestOpenRelativePath(t *testing.T) {
	t.Chdir(t.TempDir())
	s, err := Open(t.Context(), filepath.Join("data", "kookbox.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	if _, err := os.Stat(filepath.Join("data", "kookbox.db")); err != nil {
		t.Fatal(err)
	}
}

func TestConnectionPragmasOnEveryConnection(t *testing.T) {
	s := openTemp(t)
	ctx := t.Context()
	conns := make([]*sql.Conn, 2)
	for i := range conns {
		c, err := s.DB.Conn(ctx)
		if err != nil {
			t.Fatal(err)
		}
		defer c.Close()
		conns[i] = c
	}
	for i, c := range conns {
		for pragma, want := range map[string]string{
			"journal_mode":       "wal",
			"foreign_keys":       "1",
			"busy_timeout":       "5000",
			"synchronous":        "1",
			"recursive_triggers": "1",
		} {
			var got string
			if err := c.QueryRowContext(ctx, "PRAGMA "+pragma).Scan(&got); err != nil {
				t.Fatal(err)
			}
			if got != want {
				t.Errorf("conn %d: %s = %q, want %q", i, pragma, got, want)
			}
		}
	}
}

func TestConcurrentOpenMigratesOnce(t *testing.T) {
	path := filepath.Join(t.TempDir(), "kookbox.db")
	var wg sync.WaitGroup
	errs := make([]error, 4)
	for i := range errs {
		wg.Go(func() {
			s, err := Open(context.Background(), path)
			if err == nil {
				err = s.Close()
			}
			errs[i] = err
		})
	}
	wg.Wait()
	for _, err := range errs {
		if err != nil {
			t.Fatal(err)
		}
	}
}

func TestMigrateRejectsUnknownVersions(t *testing.T) {
	for version, want := range map[string]string{"999": "newer", "-1": "invalid"} {
		path := filepath.Join(t.TempDir(), "kookbox.db")
		s, err := Open(t.Context(), path)
		if err != nil {
			t.Fatal(err)
		}
		if _, err := s.DB.ExecContext(t.Context(), "PRAGMA user_version = "+version); err != nil {
			t.Fatal(err)
		}
		_ = s.Close()

		if _, err := Open(t.Context(), path); err == nil || !strings.Contains(err.Error(), want) {
			t.Errorf("user_version %s: got %v, want %q error", version, err, want)
		}
	}
}

func TestFailedMigrationRollsBack(t *testing.T) {
	migrations := fstest.MapFS{
		"0001_a.sql": {Data: []byte("CREATE TABLE a (x INTEGER);")},
		"0002_b.sql": {Data: []byte("CREATE TABLE b (x INTEGER);\nCREATE TABLE a (x INTEGER);")},
	}
	path := filepath.Join(t.TempDir(), "kookbox.db")
	if _, err := open(t.Context(), path, migrations); err == nil || !strings.Contains(err.Error(), "0002_b.sql") {
		t.Fatalf("got %v, want error naming 0002_b.sql", err)
	}

	delete(migrations, "0002_b.sql")
	s, err := open(t.Context(), path, migrations)
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	if s.SchemaVersion != 1 {
		t.Fatalf("schema version %d, want 1", s.SchemaVersion)
	}
	var n int
	if err := s.DB.QueryRowContext(t.Context(), "SELECT count(*) FROM sqlite_master WHERE name = 'b'").Scan(&n); err != nil {
		t.Fatal(err)
	}
	if n != 0 {
		t.Fatal("table b from the failed migration exists")
	}
}

func TestLoadMigrationsValidatesNames(t *testing.T) {
	for name, files := range map[string]fstest.MapFS{
		"gap":       {"0001_a.sql": {}, "0003_c.sql": {}},
		"duplicate": {"0001_a.sql": {}, "0001_b.sql": {}},
		"bad name":  {"0001_a.sql": {}, "two.sql": {}},
		"from zero": {"0000_a.sql": {}},
	} {
		if _, err := loadMigrations(files); err == nil {
			t.Errorf("%s: want error", name)
		}
	}
}

func seedTrack(t *testing.T, s *Store, ref, title, artist, album string) int64 {
	t.Helper()
	ctx := t.Context()
	artistID, err := PutArtist(ctx, s.Queries, artist)
	if err != nil {
		t.Fatal(err)
	}
	albumID, err := PutAlbum(ctx, s.Queries, valid(artistID), album, sql.NullInt64{})
	if err != nil {
		t.Fatal(err)
	}
	id, err := s.UpsertTrack(ctx, db.UpsertTrackParams{
		Source: "local", SourceRef: ref, Title: title,
		ArtistID: valid(artistID), AlbumID: valid(albumID), DurationMs: 180000, Now: 1,
	})
	if err != nil {
		t.Fatal(err)
	}
	return id
}

func valid(v int64) sql.NullInt64 { return sql.NullInt64{Int64: v, Valid: true} }

func searchIDs(t *testing.T, s *Store, q string) []int64 {
	t.Helper()
	hits, err := s.SearchTracks(t.Context(), SearchOpts{Query: q, Limit: 10})
	if err != nil {
		t.Fatal(err)
	}
	ids := make([]int64, len(hits))
	for i, h := range hits {
		ids[i] = h.ID
	}
	return ids
}

func TestSearchTracks(t *testing.T) {
	s := openTemp(t)
	ctx := t.Context()
	beyonce := seedTrack(t, s, "a.flac", "Halo", "Beyoncé", "I Am... Sasha Fierce")
	bowie := seedTrack(t, s, "b.flac", "Heroes", "David Bowie", "Heroes")

	for q, want := range map[string][]int64{
		"halo":        {beyonce},
		"beyonce":     {beyonce},
		"sasha":       {beyonce},
		"bow her":     {bowie},
		"\"unclosed":  {},
		"NEAR(x":      {},
		"- * :":       {},
		"Bowie-Her":   {bowie},
		"beyoncé's":   {beyonce},
		"   ":         {},
		"david halo":  {},
		"fierce halo": {beyonce},
	} {
		if got := searchIDs(t, s, q); !equal(got, want) {
			t.Errorf("search %q = %v, want %v", q, got, want)
		}
	}

	track, err := s.GetTrack(ctx, bowie)
	if err != nil {
		t.Fatal(err)
	}
	if err := RenameArtist(ctx, s.Queries, track.ArtistID.Int64, "Ziggy"); err != nil {
		t.Fatal(err)
	}
	if err := RenameAlbum(ctx, s.Queries, track.AlbumID.Int64, "Low"); err != nil {
		t.Fatal(err)
	}
	if got := searchIDs(t, s, "ziggy low"); !equal(got, []int64{bowie}) {
		t.Errorf("after rename: %v", got)
	}
	if got := searchIDs(t, s, "bowie"); len(got) != 0 {
		t.Errorf("old artist name still indexed: %v", got)
	}

	if _, err := s.UpsertTrack(ctx, db.UpsertTrackParams{Source: "local", SourceRef: "b.flac", Title: "Sound and Vision", Now: 2}); err != nil {
		t.Fatal(err)
	}
	if got := searchIDs(t, s, "vision"); !equal(got, []int64{bowie}) {
		t.Errorf("after retitle: %v", got)
	}

	if err := s.RemoveTrack(ctx, db.RemoveTrackParams{ID: bowie, Now: 3}); err != nil {
		t.Fatal(err)
	}
	if got := searchIDs(t, s, "vision"); len(got) != 0 {
		t.Errorf("removed track still searchable: %v", got)
	}
}

func equal(a, b []int64) bool {
	if len(a) != len(b) {
		return false
	}
	for i := range a {
		if a[i] != b[i] {
			return false
		}
	}
	return true
}

func TestUnchangedUpsertSkipsFTSRewrite(t *testing.T) {
	s := openTemp(t)
	ctx := t.Context()
	conn, err := s.DB.Conn(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	q := db.New(conn)
	params := db.UpsertTrackParams{Source: "local", SourceRef: "a.flac", Title: "Halo", Now: 1}
	if _, err := q.UpsertTrack(ctx, params); err != nil {
		t.Fatal(err)
	}
	changes := func() (n int64) {
		t.Helper()
		if err := conn.QueryRowContext(ctx, "SELECT total_changes()").Scan(&n); err != nil {
			t.Fatal(err)
		}
		return n
	}

	before := changes()
	params.Now = 2
	if _, err := q.UpsertTrack(ctx, params); err != nil {
		t.Fatal(err)
	}
	if got := changes() - before; got != 1 {
		t.Errorf("unchanged upsert made %d row changes, want 1 (no FTS rewrite)", got)
	}
}

func TestUpsertIdentity(t *testing.T) {
	s := openTemp(t)
	ctx := t.Context()
	first := seedTrack(t, s, "x.mp3", "One", "Artist", "Album")
	if again := seedTrack(t, s, "x.mp3", "One (remaster)", "ARTIST", "album"); again != first {
		t.Fatalf("same source ref gave new track %d, want %d", again, first)
	}

	if err := s.RemoveTrack(ctx, db.RemoveTrackParams{ID: first, Now: 5}); err != nil {
		t.Fatal(err)
	}
	seedTrack(t, s, "x.mp3", "One", "Artist", "Album")
	track, err := s.GetTrack(ctx, first)
	if err != nil {
		t.Fatal(err)
	}
	if track.RemovedAt.Valid {
		t.Fatal("re-upserting a removed track did not restore it")
	}

	a, err := PutAlbum(ctx, s.Queries, sql.NullInt64{}, "Compilation", sql.NullInt64{})
	if err != nil {
		t.Fatal(err)
	}
	b, err := PutAlbum(ctx, s.Queries, sql.NullInt64{}, "compilation", sql.NullInt64{})
	if err != nil {
		t.Fatal(err)
	}
	if a != b {
		t.Fatalf("artistless album duplicated: %d, %d", a, b)
	}
}

func TestPlayEventsAreAppendOnly(t *testing.T) {
	s := openTemp(t)
	ctx := t.Context()
	room, err := s.CreateRoom(ctx, db.CreateRoomParams{Slug: "lounge", Name: "Lounge", CreatedAt: 1})
	if err != nil {
		t.Fatal(err)
	}
	track := seedTrack(t, s, "a.mp3", "A", "B", "C")
	id, err := s.AppendPlayEvent(ctx, db.AppendPlayEventParams{RoomID: room.ID, TrackID: valid(track), Kind: "played", At: 10})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := s.AppendPlayEvent(ctx, db.AppendPlayEventParams{RoomID: room.ID, Kind: "exploded", At: 11}); err == nil {
		t.Error("unknown event kind accepted")
	}

	for name, stmt := range map[string]string{
		"update":  "UPDATE play_events SET at = 0 WHERE id = ?",
		"delete":  "DELETE FROM play_events WHERE id = ?",
		"replace": "INSERT OR REPLACE INTO play_events (id, room_id, kind, at) VALUES (?, 1, 'skipped', 0)",
	} {
		_, err := s.DB.ExecContext(ctx, stmt, id)
		if err == nil || !strings.Contains(err.Error(), "append-only") {
			t.Errorf("%s: got %v, want append-only error", name, err)
		}
	}

	events, err := s.ListPlayEvents(ctx, db.ListPlayEventsParams{RoomID: room.ID, Since: 0, Lim: 10})
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 1 || events[0].Kind != "played" || events[0].At != 10 {
		t.Fatalf("events = %+v", events)
	}
}

func TestQueue(t *testing.T) {
	s := openTemp(t)
	ctx := t.Context()
	room, err := s.CreateRoom(ctx, db.CreateRoomParams{Slug: "r", Name: "R", CreatedAt: 1})
	if err != nil {
		t.Fatal(err)
	}
	a := seedTrack(t, s, "a", "A", "X", "Y")
	b := seedTrack(t, s, "b", "B", "X", "Y")
	for _, tr := range []int64{a, b} {
		if _, err := s.AppendQueueEntry(ctx, db.AppendQueueEntryParams{RoomID: room.ID, TrackID: tr, Kind: "request", CreatedAt: 1}); err != nil {
			t.Fatal(err)
		}
	}
	q, err := s.ListQueue(ctx, room.ID)
	if err != nil {
		t.Fatal(err)
	}
	if len(q) != 2 || q[0].TrackID != a || q[1].TrackID != b || q[0].Position >= q[1].Position {
		t.Fatalf("queue = %+v", q)
	}
	if err := s.DeleteQueueEntry(ctx, q[0].ID); err != nil {
		t.Fatal(err)
	}
	if q, _ = s.ListQueue(ctx, room.ID); len(q) != 1 || q[0].TrackID != b {
		t.Fatalf("after delete queue = %+v", q)
	}
	if err := s.DeleteQueueEntry(ctx, q[0].ID); err != nil {
		t.Fatal(err)
	}
	next, err := s.AppendQueueEntry(ctx, db.AppendQueueEntryParams{RoomID: room.ID, TrackID: a, Kind: "filler", CreatedAt: 2})
	if err != nil {
		t.Fatal(err)
	}
	if next.ID <= q[0].ID {
		t.Errorf("queue entry id %d reused (last deleted %d)", next.ID, q[0].ID)
	}
	if _, err := s.AppendQueueEntry(ctx, db.AppendQueueEntryParams{RoomID: room.ID, TrackID: b, Kind: "request", CreatedAt: 3}); err != nil {
		t.Fatal(err)
	}
	if err := s.RemoveTrack(ctx, db.RemoveTrackParams{ID: b, Now: 3}); err != nil {
		t.Fatal(err)
	}
	if q, _ = s.ListQueue(ctx, room.ID); len(q) != 1 || q[0].TrackID != a {
		t.Fatalf("queue after removing a queued track = %+v", q)
	}
	for _, missing := range []int64{9999, b} {
		_, err := s.AppendQueueEntry(ctx, db.AppendQueueEntryParams{RoomID: room.ID, TrackID: missing, Kind: "request", CreatedAt: 1})
		if !errors.Is(err, sql.ErrNoRows) {
			t.Errorf("queueing unavailable track %d: got %v, want sql.ErrNoRows", missing, err)
		}
	}
}

func TestShuffleBagCycle(t *testing.T) {
	s := openTemp(t)
	ctx := t.Context()
	room, err := s.CreateRoom(ctx, db.CreateRoomParams{Slug: "r", Name: "R", CreatedAt: 1})
	if err != nil {
		t.Fatal(err)
	}
	tracks := map[int64]bool{}
	for _, ref := range []string{"a", "b", "c"} {
		tracks[seedTrack(t, s, ref, ref, "X", "Y")] = true
	}
	removedEarly := seedTrack(t, s, "gone", "gone", "X", "Y")
	if err := s.RemoveTrack(ctx, db.RemoveTrackParams{ID: removedEarly, Now: 1}); err != nil {
		t.Fatal(err)
	}
	removedLate := seedTrack(t, s, "late", "late", "X", "Y")

	draw := func(cycle int64) int64 {
		t.Helper()
		id, err := s.DrawRandomFromBag(ctx, db.DrawRandomFromBagParams{RoomID: room.ID, Cycle: cycle, Sources: "[]"})
		if err != nil {
			t.Fatal(err)
		}
		if err := s.MarkDrawn(ctx, db.MarkDrawnParams{DrawnAt: valid(cycle), RoomID: room.ID, TrackID: id}); err != nil {
			t.Fatal(err)
		}
		return id
	}
	fill := func(cycle int64) {
		t.Helper()
		if err := s.FillBag(ctx, db.FillBagParams{RoomID: room.ID, Cycle: cycle, Sources: "[]"}); err != nil {
			t.Fatal(err)
		}
	}

	for cycle := int64(1); cycle <= 2; cycle++ {
		fill(cycle)
		if cycle == 1 {
			if err := s.RemoveTrack(ctx, db.RemoveTrackParams{ID: removedLate, Now: 2}); err != nil {
				t.Fatal(err)
			}
		}
		drawn := map[int64]bool{}
		for range tracks {
			id := draw(cycle)
			if !tracks[id] || drawn[id] {
				t.Fatalf("cycle %d drew %d (drawn so far %v)", cycle, id, drawn)
			}
			drawn[id] = true
			fill(cycle)
		}
		if _, err := s.DrawRandomFromBag(ctx, db.DrawRandomFromBagParams{RoomID: room.ID, Cycle: cycle, Sources: "[]"}); !errors.Is(err, sql.ErrNoRows) {
			t.Fatalf("cycle %d: exhausted bag returned %v", cycle, err)
		}
		if n, err := s.CountUndrawn(ctx, db.CountUndrawnParams{RoomID: room.ID, Cycle: cycle, Sources: "[]", SkipSources: "[]"}); err != nil || n != 0 {
			t.Fatalf("undrawn = %d, %v", n, err)
		}
	}
}
