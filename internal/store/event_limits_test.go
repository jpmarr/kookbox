package store

import (
	"errors"
	"fmt"
	"path/filepath"
	"slices"
	"testing"

	"github.com/jpmarr/kookbox/internal/store/db"
)

func TestWithinNarrowsBrowseAndSearch(t *testing.T) {
	l := seedRatingLib(t)
	ctx := t.Context()
	for tag, ids := range map[string][]int64{"disco": {l.g1, l.g2}, "loud": {l.g2}} {
		for _, id := range ids {
			if _, err := l.s.ApplyTags(ctx, []RateTarget{local(id)}, []string{tag}, nil, 1); err != nil {
				t.Fatal(err)
			}
		}
	}
	within := TagLimit{Only: []string{"disco"}, Never: []string{"loud"}}
	hits, err := l.s.SearchTracks(ctx, SearchOpts{Query: "a", Within: within, Limit: 10})
	if err != nil || slices.ContainsFunc(hits, func(h SearchHit) bool { return h.ID != l.g1 }) {
		t.Fatalf("search %v %v", hitIDs(hits), err)
	}
	hits, err = l.s.SearchTracks(ctx, SearchOpts{Tag: "disco", Within: within, Limit: 10})
	if err != nil || !slices.Equal(hitIDs(hits), []int64{l.g1}) {
		t.Fatalf("search by tag %v %v", hitIDs(hits), err)
	}
	opts := BrowseOpts{Within: within, Limit: 10}
	artists, err := l.s.BrowseArtists(ctx, opts)
	if err != nil || len(artists) != 1 || artists[0].ID != l.abba {
		t.Fatalf("artists %+v %v", artists, err)
	}
	albums, err := l.s.BrowseAlbums(ctx, l.abba, opts)
	if err != nil || len(albums) != 1 || albums[0].ID != l.gold {
		t.Fatalf("albums %+v %v", albums, err)
	}
	tracks, err := l.s.BrowseAlbumTracks(ctx, l.gold, opts)
	if err != nil || !slices.Equal(hitIDs(tracks), []int64{l.g1}) {
		t.Fatalf("album tracks %v %v", hitIDs(tracks), err)
	}
	if _, loose, err := l.s.LooseNewest(ctx, l.abba, opts); err != nil || loose {
		t.Fatalf("loose tracks %v %v", loose, err)
	}
	if _, matched, err := l.s.SeekArtist(ctx, opts, "abb"); err != nil || !matched {
		t.Fatalf("seek %v %v", matched, err)
	}
}

func TestTagEditsKeepEventFilters(t *testing.T) {
	l := seedRatingLib(t)
	ctx := t.Context()
	room, err := l.s.CreateRoom(ctx, db.CreateRoomParams{Slug: "main", Name: "Main", CreatedAt: 1})
	if err != nil {
		t.Fatal(err)
	}
	for _, n := range []string{"rock", "pop", "loud", "old"} {
		if err := l.s.CreateTag(ctx, n, false, 1); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := l.s.DB.ExecContext(ctx, `INSERT INTO room_events (room_id, id, name, priority, enabled, patch, fx, season_tags,
    season_share, only_tags, never_tags, limit_library, start_md, end_md, updated_at)
VALUES (?1, 'gig', 'Gig', 0, 0, '{}', '[]', '[]', 0, '["pop","rock"]', '["loud"]', 1, 1201, 101, 1),
    (?1, 'quiet', '', 0, 1, '{}', '[]', '[]', 0, '[]', '["old"]', 1, 1201, 101, 1)`, room.ID); err != nil {
		t.Fatal(err)
	}
	row := func(id string) string {
		t.Helper()
		var (
			only, never string
			library     int
		)
		if err := l.s.DB.QueryRowContext(ctx, `SELECT only_tags, never_tags, limit_library FROM room_events WHERE id = ?`, id).
			Scan(&only, &never, &library); err != nil {
			t.Fatal(err)
		}
		return fmt.Sprint(only, never, library)
	}
	var inFilter ErrTagInRoomFilter
	if _, err := l.s.RenameTag(ctx, "rock", "loud"); !errors.As(err, &inFilter) || inFilter.Event != "Gig" || inFilter.Room != "Main" {
		t.Fatalf("merging opposite tags: %v", err)
	}
	if err := l.s.DeleteTag(ctx, "pop"); err != nil {
		t.Fatal(err)
	}
	if err := l.s.DeleteTag(ctx, "rock"); !errors.As(err, &inFilter) || inFilter.Event != "Gig" {
		t.Fatalf("deleting the last only tag: %v", err)
	}
	if _, err := l.s.RenameTag(ctx, "rock", "guitar"); err != nil {
		t.Fatal(err)
	}
	if got := row("gig"); got != `["guitar"]["loud"]1` {
		t.Fatalf("gig %s", got)
	}
	if err := l.s.DeleteTag(ctx, "old"); err != nil {
		t.Fatal(err)
	}
	if got := row("quiet"); got != `[][]0` {
		t.Fatalf("an event with no tags left still limits the library: %s", got)
	}
}

func TestEventLimitsMigrationKeepsEvents(t *testing.T) {
	ctx := t.Context()
	path := filepath.Join(t.TempDir(), "k.db")
	old, err := open(ctx, path, migrationsUpTo(t, 27))
	if err != nil {
		t.Fatal(err)
	}
	if _, err := old.DB.ExecContext(ctx, `INSERT INTO rooms (slug, name, created_at) VALUES ('r', 'R', 1);
INSERT INTO room_events (room_id, id, name, priority, enabled, patch, fx, season_tags, season_share, start_md, end_md, updated_at)
VALUES (1, 'xmas', 'Xmas', 4, 1, '{}', '[]', '["xmas"]', 40, 1201, 101, 1)`); err != nil {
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
	got, err := s.ListRoomEvents(ctx, 1)
	if err != nil || len(got) != 1 || got[0].SeasonTags != `["xmas"]` || got[0].Priority != 4 ||
		got[0].OnlyTags != "[]" || got[0].NeverTags != "[]" || got[0].LimitLibrary != 0 || got[0].LibrarySearchOnly != 0 {
		t.Fatalf("events %+v %v", got, err)
	}
}
