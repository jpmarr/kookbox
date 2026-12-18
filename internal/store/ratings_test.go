package store

import (
	"database/sql"
	"errors"
	"slices"
	"testing"

	"github.com/jpmarr/kookbox/internal/store/db"
)

type ratingLib struct {
	s                               *Store
	abba, various                   int64
	gold, hits                      int64
	g1, g2, abbaOnComp, guestOnGold int64
	loose, pending, gone, remote    int64
}

func seedRatingLib(t *testing.T) ratingLib {
	t.Helper()
	s := openTemp(t)
	ctx := t.Context()
	q := s.Queries
	for _, u := range []string{"amy", "ben"} {
		if err := q.UpsertUser(ctx, db.UpsertUserParams{ID: u, Name: u, CreatedAt: 1}); err != nil {
			t.Fatal(err)
		}
	}
	l := ratingLib{s: s}
	l.abba, _ = PutArtist(ctx, q, "ABBA")
	l.various, _ = PutArtist(ctx, q, "Various Artists")
	guest, _ := PutArtist(ctx, q, "Guest")
	l.gold, _ = PutAlbum(ctx, q, valid(l.abba), "Gold", sql.NullInt64{})
	l.hits, _ = PutAlbum(ctx, q, valid(l.various), "Hits", sql.NullInt64{})
	track := func(src, ref, title string, artist, album int64) int64 {
		t.Helper()
		p := db.UpsertTrackParams{Source: src, SourceRef: ref, Title: title, ArtistID: valid(artist), Now: 1}
		if album != 0 {
			p.AlbumID = valid(album)
		}
		id, err := q.UpsertTrack(ctx, p)
		if err != nil {
			t.Fatal(err)
		}
		return id
	}
	l.g1 = track("local", "g1", "Dancing Queen", l.abba, l.gold)
	l.g2 = track("local", "g2", "SOS", l.abba, l.gold)
	l.guestOnGold = track("local", "g3", "Guest Spot", guest, l.gold)
	l.abbaOnComp = track("local", "h1", "Waterloo", l.abba, l.hits)
	l.loose = track("local", "z1", "Ring Ring", l.abba, 0)
	l.pending = track("spotify", "spotify:track:p", "Pending", l.abba, l.gold)
	l.gone = track("local", "x1", "Gone", l.abba, l.gold)
	l.remote = track("subsonic:home", "nd-1", "Mamma Mia", l.abba, l.gold)
	if _, err := s.DB.ExecContext(ctx, `UPDATE tracks SET admitted = 0 WHERE id = ?`, l.pending); err != nil {
		t.Fatal(err)
	}
	if err := q.RemoveTrack(ctx, db.RemoveTrackParams{ID: l.gone, Now: 2}); err != nil {
		t.Fatal(err)
	}
	return l
}

func (l ratingLib) rate(t *testing.T, user string, target RateTarget, stars int) int {
	t.Helper()
	n, err := l.s.Rate(t.Context(), 0, user, target, stars, 10)
	if err != nil {
		t.Fatalf("Rate(%s, %+v, %d): %v", user, target, stars, err)
	}
	return n
}

func (l ratingLib) rated(t *testing.T, user string) map[int64]int {
	t.Helper()
	rows, err := l.s.DB.QueryContext(t.Context(), `SELECT track_id, stars FROM ratings WHERE user_id = ?`, user)
	if err != nil {
		t.Fatal(err)
	}
	defer rows.Close()
	out := map[int64]int{}
	for rows.Next() {
		var id int64
		var stars int
		if err := rows.Scan(&id, &stars); err != nil {
			t.Fatal(err)
		}
		out[id] = stars
	}
	return out
}

func local(id int64) RateTarget { return RateTarget{TrackSource: "local", TrackID: id} }

func TestRateTrackSetsAndClears(t *testing.T) {
	l := seedRatingLib(t)
	if n := l.rate(t, "amy", local(l.g1), 2); n != 1 {
		t.Errorf("tracks = %d", n)
	}
	l.rate(t, "amy", local(l.g1), 3)
	l.rate(t, "amy", RateTarget{TrackSource: "subsonic:home", TrackRef: "nd-1"}, 1)
	if got := l.rated(t, "amy"); len(got) != 2 || got[l.g1] != 3 || got[l.remote] != 1 {
		t.Errorf("ratings = %v", got)
	}
	stars, err := l.s.TrackRating(t.Context(), "amy", "local", "", l.g1)
	if err != nil || stars != 3 {
		t.Errorf("TrackRating = %d, %v", stars, err)
	}
	if stars, _ := l.s.TrackRating(t.Context(), "ben", "local", "", l.g1); stars != 0 {
		t.Errorf("ben's rating = %d", stars)
	}
	l.rate(t, "amy", local(l.g1), 0)
	l.rate(t, "amy", local(l.g1), 0)
	if got := l.rated(t, "amy"); len(got) != 1 {
		t.Errorf("after clear = %v", got)
	}
}

func TestRateRefusesTracksOutsideTheLibrary(t *testing.T) {
	l := seedRatingLib(t)
	for name, target := range map[string]RateTarget{
		"pending":          {TrackSource: "spotify", TrackRef: "spotify:track:p"},
		"removed":          local(l.gone),
		"remote by number": local(l.remote),
		"unknown":          local(9999),
	} {
		if _, err := l.s.Rate(t.Context(), 0, "amy", target, 2, 10); !errors.Is(err, ErrNoTracks) {
			t.Errorf("%s: %v", name, err)
		}
	}
	if got := l.rated(t, "amy"); len(got) != 0 {
		t.Errorf("ratings = %v", got)
	}
}

func TestRateCascades(t *testing.T) {
	l := seedRatingLib(t)
	if n := l.rate(t, "amy", RateTarget{AlbumID: l.gold}, 2); n != 4 {
		t.Errorf("album tracks = %d", n)
	}
	want := map[int64]int{l.g1: 2, l.g2: 2, l.guestOnGold: 2, l.remote: 2}
	if got := l.rated(t, "amy"); !mapsEqual(got, want) {
		t.Errorf("album cascade = %v, want %v", got, want)
	}

	l.rate(t, "ben", RateTarget{ArtistID: l.abba}, 3)
	want = map[int64]int{l.g1: 3, l.g2: 3, l.guestOnGold: 3, l.remote: 3, l.loose: 3}
	if got := l.rated(t, "ben"); !mapsEqual(got, want) {
		t.Errorf("artist cascade = %v, want %v (no compilation appearance)", got, want)
	}

	l.rate(t, "ben", RateTarget{ArtistID: l.abba, Loose: true}, 1)
	if got := l.rated(t, "ben"); got[l.loose] != 1 || got[l.g1] != 3 {
		t.Errorf("loose cascade = %v", got)
	}

	l.rate(t, "ben", RateTarget{AlbumID: l.gold}, 0)
	if got := l.rated(t, "ben"); !mapsEqual(got, map[int64]int{l.loose: 1}) {
		t.Errorf("album clear = %v", got)
	}
}

func hitIDs(hits []SearchHit) []int64 {
	out := make([]int64, len(hits))
	for i, h := range hits {
		out[i] = h.ID
	}
	return out
}

func TestSearchRatingFilters(t *testing.T) {
	l := seedRatingLib(t)
	ctx := t.Context()
	l.rate(t, "amy", local(l.g1), 1)
	l.rate(t, "amy", local(l.g2), 3)
	l.rate(t, "amy", local(l.loose), 3)
	l.rate(t, "ben", local(l.guestOnGold), 2)

	search := func(opts SearchOpts) []SearchHit {
		t.Helper()
		opts.Limit = 20
		hits, err := l.s.SearchTracks(ctx, opts)
		if err != nil {
			t.Fatal(err)
		}
		return hits
	}
	rated := search(SearchOpts{Ratings: Ratings{Viewer: "amy", Min: 1, Max: 3}})
	if got := hitIDs(rated); len(got) != 3 || got[2] != l.g1 {
		t.Errorf("rated, most stars first = %v", got)
	}
	if got := hitIDs(search(SearchOpts{Ratings: Ratings{Viewer: "amy", Min: 3, Max: 3}})); !sameIDs(got, []int64{l.g2, l.loose}) {
		t.Errorf("3 stars = %v", got)
	}
	if got := hitIDs(search(SearchOpts{Query: "queen", Ratings: Ratings{Viewer: "amy", Min: 1, Max: 1}})); !sameIDs(got, []int64{l.g1}) {
		t.Errorf("1 star with query = %v", got)
	}
	if got := search(SearchOpts{Query: "sos", Ratings: Ratings{Viewer: "amy"}}); len(got) != 1 || got[0].Rating != 3 {
		t.Errorf("own rating on an unfiltered hit = %+v", got)
	}

	private := search(SearchOpts{Ratings: Ratings{Viewer: "amy", RatedBy: "ben", Min: 1, Max: 3}})
	if len(private) != 0 {
		t.Errorf("ben's private ratings leaked: %v", hitIDs(private))
	}
	if got := search(SearchOpts{Query: "guest", Ratings: Ratings{Viewer: "amy", RatedBy: "ben"}}); len(got) != 1 || got[0].Rating != 0 {
		t.Errorf("ben's private stars shown: %+v", got)
	}
	if got := hitIDs(search(SearchOpts{Ratings: Ratings{Viewer: "ben", RatedBy: "ben", Min: 1, Max: 3}})); !sameIDs(got, []int64{l.guestOnGold}) {
		t.Errorf("own ratings via rated_by = %v", got)
	}
	if err := l.s.SetPublicRatings(ctx, db.SetPublicRatingsParams{ID: "ben", PublicRatings: 1}); err != nil {
		t.Fatal(err)
	}
	public := search(SearchOpts{Ratings: Ratings{Viewer: "amy", RatedBy: "ben", Min: 1, Max: 3}})
	if len(public) != 1 || public[0].ID != l.guestOnGold || public[0].Rating != 2 {
		t.Errorf("ben's public ratings = %+v", public)
	}
}

func TestBrowseRatingFilters(t *testing.T) {
	l := seedRatingLib(t)
	ctx := t.Context()
	l.rate(t, "amy", local(l.abbaOnComp), 2)
	r := Ratings{Viewer: "amy", Min: 2, Max: 2}

	artists, err := l.s.BrowseArtists(ctx, BrowseOpts{Ratings: r, Limit: 10})
	if err != nil {
		t.Fatal(err)
	}
	if len(artists) != 1 || artists[0].ID != l.various {
		t.Errorf("artists with a 2-star track = %+v", artists)
	}
	albums, err := l.s.BrowseAlbums(ctx, l.abba, BrowseOpts{Ratings: r, Limit: 10})
	if err != nil || len(albums) != 0 {
		t.Errorf("ABBA albums = %+v, %v", albums, err)
	}
	if _, loose, _ := l.s.LooseNewest(ctx, l.abba, BrowseOpts{Ratings: r}); loose {
		t.Error("unrated loose tracks kept")
	}
	tracks, err := l.s.BrowseAlbumTracks(ctx, l.hits, BrowseOpts{Ratings: r, Limit: 10})
	if err != nil || len(tracks) != 1 || tracks[0].Rating != 2 {
		t.Errorf("Hits tracks = %+v, %v", tracks, err)
	}
	pos, matched, err := l.s.SeekArtist(ctx, BrowseOpts{Ratings: r}, "var")
	if err != nil || pos != 0 || !matched {
		t.Errorf("seek = %d, %v, %v", pos, matched, err)
	}
	private, err := l.s.BrowseArtists(ctx, BrowseOpts{Ratings: Ratings{Viewer: "ben", RatedBy: "amy", Min: 1, Max: 3}, Limit: 10})
	if err != nil || len(private) != 0 {
		t.Errorf("amy's private ratings browsed by ben = %+v, %v", private, err)
	}
}

func mapsEqual(a, b map[int64]int) bool {
	if len(a) != len(b) {
		return false
	}
	for k, v := range a {
		if b[k] != v {
			return false
		}
	}
	return true
}

func sameIDs(a, b []int64) bool {
	a, b = slices.Clone(a), slices.Clone(b)
	slices.Sort(a)
	slices.Sort(b)
	return slices.Equal(a, b)
}
