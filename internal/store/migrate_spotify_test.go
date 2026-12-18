package store

import (
	"path/filepath"
	"testing"
)

func TestSpotifyTracksJoinBackgroundPlay(t *testing.T) {
	ctx := t.Context()
	path := filepath.Join(t.TempDir(), "k.db")
	old, err := open(ctx, path, migrationsUpTo(t, 21))
	if err != nil {
		t.Fatal(err)
	}
	if _, err := old.DB.ExecContext(ctx, `INSERT INTO tracks (source, source_ref, title, duration_ms, added_at, updated_at, admitted, autoplay) VALUES
		('spotify', 'a', 'Admitted', 1000, 1, 1, 1, 0),
		('spotify', 'p', 'Pending', 1000, 1, 1, 0, 0),
		('subsonic:home', 's', 'Other', 1000, 1, 1, 1, 0),
		('spotify', 'q', 'Queued opt-out', 1000, 1, 1, 1, 0)`); err != nil {
		t.Fatal(err)
	}
	if _, err := old.DB.ExecContext(ctx, `INSERT INTO rooms (slug, name, created_at) VALUES ('r', 'R', 1)`); err != nil {
		t.Fatal(err)
	}
	if _, err := old.DB.ExecContext(ctx, `INSERT INTO queue_entries (room_id, position, track_id, kind, created_at, non_autoplay)
		SELECT 1, 1, id, 'request', 1, 1 FROM tracks WHERE source_ref = 'q'`); err != nil {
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
	rows, err := s.DB.QueryContext(ctx, `SELECT source_ref, autoplay FROM tracks ORDER BY source_ref`)
	if err != nil {
		t.Fatal(err)
	}
	defer rows.Close()
	got := map[string]int{}
	for rows.Next() {
		var ref string
		var autoplay int
		if err := rows.Scan(&ref, &autoplay); err != nil {
			t.Fatal(err)
		}
		got[ref] = autoplay
	}
	if got["a"] != 1 || got["p"] != 0 || got["s"] != 0 || got["q"] != 0 {
		t.Fatalf("autoplay %v, want only the admitted Spotify track turned on", got)
	}
}
