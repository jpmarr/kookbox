package store

import (
	"errors"
	"fmt"
	"maps"
	"slices"
	"testing"

	"github.com/jpmarr/kookbox/internal/store/db"
)

func (l ratingLib) tags(t *testing.T) map[string]Tag {
	t.Helper()
	tags, err := l.s.Tags(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	out := map[string]Tag{}
	for _, g := range tags {
		out[g.Name] = g
	}
	return out
}

func (l ratingLib) trackTags(t *testing.T, ids ...int64) map[int64][]string {
	t.Helper()
	got, err := l.s.TrackTags(t.Context(), ids)
	if err != nil {
		t.Fatal(err)
	}
	return got
}

func TestApplyTagsExpandsNodesAndSkipsDeadTracks(t *testing.T) {
	l := seedRatingLib(t)
	ctx := t.Context()
	n, err := l.s.ApplyTags(ctx, []RateTarget{{AlbumID: l.gold}, local(l.loose)}, []string{"80s", "party"}, nil, 1)
	if err != nil || n != 5 {
		t.Fatalf("tagged %d %v, want gold's 4 live admitted tracks and the loose one", n, err)
	}
	got := l.trackTags(t, l.g1, l.loose, l.pending, l.gone, l.abbaOnComp)
	want := map[int64][]string{l.g1: {"80s", "party"}, l.loose: {"80s", "party"}}
	if !maps.EqualFunc(got, want, slices.Equal) {
		t.Fatalf("tags %v, want %v", got, want)
	}
	if n, err := l.s.ApplyTags(ctx, []RateTarget{{AlbumID: l.gold}}, []string{"party"}, []string{"80s"}, 1); err != nil || n != 4 {
		t.Fatalf("re-apply %d %v", n, err)
	}
	tags := l.tags(t)
	if tags["80s"].Tracks != 1 || tags["party"].Tracks != 5 || tags["party"].Seasonal {
		t.Fatalf("counts %+v", tags)
	}
	if _, err := l.s.ApplyTags(ctx, []RateTarget{local(l.gone)}, []string{"x"}, nil, 1); !errors.Is(err, ErrNoTracks) {
		t.Fatalf("removed track: %v", err)
	}
}

func TestTrackTagsSurviveRemovalAndCountOnlyLiveTracks(t *testing.T) {
	l := seedRatingLib(t)
	ctx := t.Context()
	if _, err := l.s.ApplyTags(ctx, []RateTarget{local(l.g1), local(l.g2)}, []string{"chill"}, nil, 1); err != nil {
		t.Fatal(err)
	}
	if err := l.s.RemoveTrack(ctx, db.RemoveTrackParams{ID: l.g1, Now: 3}); err != nil {
		t.Fatal(err)
	}
	if got := l.tags(t)["chill"].Tracks; got != 1 {
		t.Fatalf("count %d with one track removed", got)
	}
	if _, err := l.s.UpsertTrack(ctx, db.UpsertTrackParams{Source: "local", SourceRef: "g1", Title: "Dancing Queen",
		ArtistID: valid(l.abba), AlbumID: valid(l.gold), Now: 4}); err != nil {
		t.Fatal(err)
	}
	if got := l.trackTags(t, l.g1)[l.g1]; !slices.Equal(got, []string{"chill"}) {
		t.Fatalf("restored track's tags %v", got)
	}
}

func TestTagSummaryCountsTheSelection(t *testing.T) {
	l := seedRatingLib(t)
	ctx := t.Context()
	if _, err := l.s.ApplyTags(ctx, []RateTarget{local(l.g1)}, []string{"xmas"}, nil, 1); err != nil {
		t.Fatal(err)
	}
	if _, err := l.s.ApplyTags(ctx, []RateTarget{local(l.g1), local(l.loose)}, []string{"80s"}, nil, 1); err != nil {
		t.Fatal(err)
	}
	n, counts, err := l.s.TagSummary(ctx, []RateTarget{{ArtistID: l.abba}, local(l.g1)})
	if err != nil || n != 5 {
		t.Fatalf("summary %d %v, want ABBA's 5 live tracks counted once", n, err)
	}
	if !slices.Equal(counts, []TagCount{{"80s", 2}, {"xmas", 1}}) {
		t.Fatalf("counts %v", counts)
	}
}

func TestApplyTagsLimits(t *testing.T) {
	l := seedRatingLib(t)
	ctx := t.Context()
	many := make([]string, MaxTrackTags+1)
	for i := range many {
		many[i] = "t" + string(rune('a'+i%26)) + string(rune('a'+i/26))
	}
	if _, err := l.s.ApplyTags(ctx, []RateTarget{local(l.g1)}, many, nil, 1); !errors.Is(err, ErrTooManyTags) {
		t.Fatalf("33 tags: %v", err)
	}
	if got := l.trackTags(t, l.g1); len(got) != 0 {
		t.Fatalf("a refused apply left tags %v", got)
	}
}

func TestRenameMergeAndDeleteRewriteEvents(t *testing.T) {
	l := seedRatingLib(t)
	ctx := t.Context()
	room, err := l.s.CreateRoom(ctx, db.CreateRoomParams{Slug: "main", Name: "Main", CreatedAt: 1})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := l.s.DB.ExecContext(ctx, `INSERT INTO room_events (room_id, id, name, priority, enabled, patch, fx, season_tags,
    season_share, start_md, end_md, updated_at) VALUES (?, 'xmas', 'Xmas', 0, 1, '{}', '[]', '["party","xmas"]', 40, 1201, 101, 1)`, room.ID); err != nil {
		t.Fatal(err)
	}
	eventTags := func() string {
		t.Helper()
		var (
			tags  string
			share int
		)
		if err := l.s.DB.QueryRowContext(ctx, `SELECT season_tags, season_share FROM room_events WHERE id = 'xmas'`).Scan(&tags, &share); err != nil {
			t.Fatal(err)
		}
		return fmt.Sprintf("%s %d", tags, share)
	}
	if err := l.s.CreateTag(ctx, "xmas", true, 1); err != nil {
		t.Fatal(err)
	}
	if err := l.s.CreateTag(ctx, "xmas", false, 1); !errors.Is(err, ErrTagExists) {
		t.Fatalf("duplicate: %v", err)
	}
	if _, err := l.s.ApplyTags(ctx, []RateTarget{local(l.g1), local(l.g2)}, []string{"xmas"}, nil, 1); err != nil {
		t.Fatal(err)
	}
	if _, err := l.s.ApplyTags(ctx, []RateTarget{local(l.g2), local(l.loose)}, []string{"festive"}, nil, 1); err != nil {
		t.Fatal(err)
	}

	if merged, err := l.s.RenameTag(ctx, "xmas", "christmas"); merged || err != nil {
		t.Fatalf("rename %v %v", merged, err)
	}
	if got := eventTags(); got != `["christmas","party"] 40` {
		t.Fatalf("after rename %s", got)
	}
	if merged, err := l.s.RenameTag(ctx, "festive", "christmas"); !merged || err != nil {
		t.Fatalf("merge %v %v", merged, err)
	}
	tags := l.tags(t)
	if _, ok := tags["festive"]; ok || tags["christmas"].Tracks != 3 || !tags["christmas"].Seasonal {
		t.Fatalf("after merge %+v", tags)
	}
	if err := l.s.DeleteTag(ctx, "party"); !errors.Is(err, ErrNoTag) {
		t.Fatalf("deleting a tag no track has: %v", err)
	}
	if err := l.s.CreateTag(ctx, "party", false, 1); err != nil {
		t.Fatal(err)
	}
	if err := l.s.DeleteTag(ctx, "party"); err != nil {
		t.Fatal(err)
	}
	if got := eventTags(); got != `["christmas"] 40` {
		t.Fatalf("after delete %s", got)
	}
	if err := l.s.DeleteTag(ctx, "christmas"); err != nil {
		t.Fatal(err)
	}
	if got := eventTags(); got != `[] 0` {
		t.Fatalf("after deleting the last tag %s", got)
	}
	if _, err := l.s.RenameTag(ctx, "nope", "x"); !errors.Is(err, ErrNoTag) {
		t.Fatalf("unknown rename: %v", err)
	}
	if err := l.s.CreateTag(ctx, "christmas", true, 1); err != nil {
		t.Fatal(err)
	}
	if err := l.s.SetTagSeasonal(ctx, "christmas", false); err != nil || l.tags(t)["christmas"].Seasonal {
		t.Fatalf("seasonal off: %v", err)
	}
}

func TestTagFilterNarrowsBrowseAndSearch(t *testing.T) {
	l := seedRatingLib(t)
	ctx := t.Context()
	if _, err := l.s.ApplyTags(ctx, []RateTarget{local(l.g1)}, []string{"disco"}, nil, 1); err != nil {
		t.Fatal(err)
	}
	hits, err := l.s.SearchTracks(ctx, SearchOpts{Tag: "disco", Limit: 10})
	if err != nil || !slices.Equal(hitIDs(hits), []int64{l.g1}) {
		t.Fatalf("tag-only search %v %v", hitIDs(hits), err)
	}
	hits, err = l.s.SearchTracks(ctx, SearchOpts{Query: "SOS", Tag: "disco", Limit: 10})
	if err != nil || len(hits) != 0 {
		t.Fatalf("query and tag %v %v", hitIDs(hits), err)
	}
	artists, err := l.s.BrowseArtists(ctx, BrowseOpts{Tag: "disco", Limit: 10})
	if err != nil || len(artists) != 1 || artists[0].ID != l.abba {
		t.Fatalf("artists %+v %v", artists, err)
	}
	tracks, err := l.s.BrowseAlbumTracks(ctx, l.gold, BrowseOpts{Tag: "disco", Limit: 10})
	if err != nil || !slices.Equal(hitIDs(tracks), []int64{l.g1}) {
		t.Fatalf("album tracks %v %v", hitIDs(tracks), err)
	}
}

func TestTagEditsKeepRoomFilters(t *testing.T) {
	l := seedRatingLib(t)
	ctx := t.Context()
	room := func(slug, name string) int64 {
		t.Helper()
		r, err := l.s.CreateRoom(ctx, db.CreateRoomParams{Slug: slug, Name: name, CreatedAt: 1})
		if err != nil {
			t.Fatal(err)
		}
		return r.ID
	}
	main, kids := room("main", "Main"), room("kids", "Kids")
	for _, n := range []string{"rock", "pop", "loud", "kid", "old"} {
		if err := l.s.CreateTag(ctx, n, false, 1); err != nil {
			t.Fatal(err)
		}
	}
	filter := func(roomID int64, rows ...string) {
		t.Helper()
		for i := 0; i < len(rows); i += 2 {
			if _, err := l.s.DB.ExecContext(ctx, `INSERT INTO room_tag_filters (room_id, tag_id, exclude)
SELECT ?, id, ? FROM tags WHERE name = ?`, roomID, rows[i+1] == "never", rows[i]); err != nil {
				t.Fatal(err)
			}
		}
	}
	rows := func(roomID int64) string {
		t.Helper()
		r, err := l.s.DB.QueryContext(ctx, `SELECT g.name, f.exclude FROM room_tag_filters f JOIN tags g ON g.id = f.tag_id
WHERE f.room_id = ? ORDER BY g.name`, roomID)
		if err != nil {
			t.Fatal(err)
		}
		defer r.Close()
		var out []string
		for r.Next() {
			var (
				n string
				x int
			)
			if err := r.Scan(&n, &x); err != nil {
				t.Fatal(err)
			}
			out = append(out, fmt.Sprintf("%s:%d", n, x))
		}
		return fmt.Sprint(out)
	}
	filter(main, "rock", "only", "pop", "only", "loud", "never")
	filter(kids, "kid", "only", "loud", "never", "old", "never")

	var inFilter ErrTagInRoomFilter
	if err := l.s.DeleteTag(ctx, "kid"); !errors.As(err, &inFilter) || inFilter.Room != "Kids" {
		t.Fatalf("deleting a room's last only tag: %v", err)
	}
	if _, err := l.s.RenameTag(ctx, "kid", "loud"); !errors.As(err, &inFilter) || inFilter.Room != "Kids" {
		t.Fatalf("merging opposite filter tags: %v", err)
	}
	if got := rows(kids); got != "[kid:0 loud:1 old:1]" {
		t.Fatalf("refused edits changed the filter: %s", got)
	}
	if err := l.s.DeleteTag(ctx, "pop"); err != nil {
		t.Fatal(err)
	}
	if merged, err := l.s.RenameTag(ctx, "old", "loud"); !merged || err != nil {
		t.Fatalf("merge %v %v", merged, err)
	}
	if merged, err := l.s.RenameTag(ctx, "rock", "guitar"); merged || err != nil {
		t.Fatalf("rename %v %v", merged, err)
	}
	if got := rows(main); got != "[guitar:0 loud:1]" {
		t.Fatalf("main filter %s", got)
	}
	if got := rows(kids); got != "[kid:0 loud:1]" {
		t.Fatalf("kids filter %s", got)
	}
}
