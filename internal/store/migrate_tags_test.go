package store

import (
	"maps"
	"path/filepath"
	"slices"
	"testing"
)

func TestSeasonalTrackTagsBecomeSeasonalLibraryTags(t *testing.T) {
	ctx := t.Context()
	path := filepath.Join(t.TempDir(), "k.db")
	old, err := open(ctx, path, migrationsUpTo(t, 24))
	if err != nil {
		t.Fatal(err)
	}
	for _, q := range []string{
		`INSERT INTO tracks (source, source_ref, title, duration_ms, added_at, updated_at) VALUES
			('local', 'a', 'A', 1000, 1, 1), ('local', 'b', 'B', 1000, 1, 1)`,
		`INSERT INTO rooms (slug, name, created_at) VALUES ('r', 'R', 1), ('o', 'O', 1)`,
		`INSERT INTO room_track_seasons (room_id, track_id, tag, start_md, end_md) VALUES
			(1, 1, 'xmas', NULL, NULL), (2, 1, 'xmas', NULL, NULL), (1, 2, 'party', NULL, NULL), (1, 2, NULL, 1201, 1231)`,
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
	tags, err := s.Tags(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if len(tags) != 2 || tags[0] != (Tag{"party", true, 1}) || tags[1] != (Tag{"xmas", true, 1}) {
		t.Fatalf("tags %+v", tags)
	}
	got, err := s.TrackTags(ctx, []int64{1, 2})
	if err != nil || !maps.EqualFunc(got, map[int64][]string{1: {"xmas"}, 2: {"party"}}, slices.Equal) {
		t.Fatalf("track tags %v %v", got, err)
	}
	var left int
	if err := s.DB.QueryRowContext(ctx, `SELECT count(*) FROM sqlite_schema WHERE name = 'room_track_seasons'`).Scan(&left); err != nil || left != 0 {
		t.Fatalf("old table left: %d %v", left, err)
	}
}
