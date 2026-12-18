package main

import (
	"context"
	"database/sql"
	"errors"
	"path/filepath"
	"strconv"
	"testing"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type ratedLib struct {
	st                    *store.Store
	artist, album         int64
	t1, t2, spot, pending int64
}

func seedRated(t *testing.T) ratedLib {
	t.Helper()
	ctx := t.Context()
	st, err := store.Open(ctx, filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	for _, u := range []string{"amy", "ben"} {
		if err := st.UpsertUser(ctx, db.UpsertUserParams{ID: u, Name: u, CreatedAt: 1}); err != nil {
			t.Fatal(err)
		}
	}
	l := ratedLib{st: st}
	l.artist, _ = store.PutArtist(ctx, st.Queries, "ABBA")
	l.album, _ = store.PutAlbum(ctx, st.Queries, sql.NullInt64{Int64: l.artist, Valid: true}, "Gold", sql.NullInt64{})
	track := func(src, ref string) int64 {
		id, err := st.UpsertTrack(ctx, db.UpsertTrackParams{
			Source: src, SourceRef: ref, Title: ref, Now: 1,
			ArtistID: sql.NullInt64{Int64: l.artist, Valid: true}, AlbumID: sql.NullInt64{Int64: l.album, Valid: true},
		})
		if err != nil {
			t.Fatal(err)
		}
		return id
	}
	l.t1, l.t2 = track("local", "a.mp3"), track("local", "b.mp3")
	l.spot = track("spotify", "spotify:track:1")
	l.pending = track("spotify", "spotify:track:2")
	if _, err := st.DB.ExecContext(ctx, `UPDATE tracks SET admitted = 0 WHERE id = ?`, l.pending); err != nil {
		t.Fatal(err)
	}
	return l
}

func newRater(st *store.Store) *rater {
	return &rater{st: st, log: discard(), now: func() time.Time { return time.UnixMilli(5) }}
}

func localRef(id int64) *kookboxv1.TrackRef {
	return &kookboxv1.TrackRef{Source: "local", Id: strconv.FormatInt(id, 10)}
}

func TestRaterRate(t *testing.T) {
	l := seedRated(t)
	r := newRater(l.st)
	amy := auth.Principal{UserID: "amy"}
	ctx := t.Context()

	res, e := r.Rate(ctx, amy, "main", &kookboxv1.Rate{Stars: 2, Target: &kookboxv1.Rate_Track{Track: localRef(l.t1)}, NowPlaying: localRef(l.t1)})
	if e != nil || res.GetTracks() != 1 || res.GetNowPlayingRating() != 2 || res.NowPlayingRating == nil {
		t.Fatalf("rate track = %v, %v", res, e)
	}
	res, e = r.Rate(ctx, amy, "main", &kookboxv1.Rate{
		Stars: 3, Target: &kookboxv1.Rate_Node{Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ALBUM, Id: strconv.FormatInt(l.album, 10)}},
		NowPlaying: &kookboxv1.TrackRef{Source: "spotify", Id: "spotify:track:1"},
	})
	if e != nil || res.GetTracks() != 3 || res.GetNowPlayingRating() != 3 {
		t.Fatalf("rate album = %v, %v", res, e)
	}
	res, e = r.Rate(ctx, amy, "", &kookboxv1.Rate{Stars: 0, Target: &kookboxv1.Rate_Track{Track: localRef(l.t2)}, NowPlaying: localRef(l.t2)})
	if e != nil || res.NowPlayingRating == nil || res.GetNowPlayingRating() != 0 {
		t.Fatalf("clear = %v, %v", res, e)
	}
	if res, _ := r.Rate(ctx, amy, "", &kookboxv1.Rate{Stars: 1, Target: &kookboxv1.Rate_Track{Track: localRef(l.t1)}}); res.NowPlayingRating != nil {
		t.Error("now-playing rating without now_playing")
	}

	for name, q := range map[string]*kookboxv1.Rate{
		"too many stars": {Stars: 4, Target: &kookboxv1.Rate_Track{Track: localRef(l.t1)}},
		"no target":      {Stars: 1},
		"pending track":  {Stars: 1, Target: &kookboxv1.Rate_Track{Track: &kookboxv1.TrackRef{Source: "spotify", Id: "spotify:track:2"}}},
		"remote by id":   {Stars: 1, Target: &kookboxv1.Rate_Track{Track: localRef(l.spot)}},
		"unknown artist": {Stars: 1, Target: &kookboxv1.Rate_Node{Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ARTIST}}},
		"empty album":    {Stars: 1, Target: &kookboxv1.Rate_Node{Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ALBUM, Id: "999"}}},
	} {
		if _, e := r.Rate(ctx, amy, "", q); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
			t.Errorf("%s: %v", name, e)
		}
	}
	if _, e := r.Rate(ctx, auth.Principal{UserID: "amy", Display: 1}, "", &kookboxv1.Rate{Stars: 1, Target: &kookboxv1.Rate_Track{Track: localRef(l.t1)}}); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_DENIED {
		t.Errorf("display: %v", e)
	}
}

func TestRaterProjectsOwnRating(t *testing.T) {
	l := seedRated(t)
	r := newRater(l.st)
	if _, e := r.Rate(t.Context(), auth.Principal{UserID: "amy"}, "", &kookboxv1.Rate{Stars: 3, Target: &kookboxv1.Rate_Track{Track: localRef(l.t1)}}); e != nil {
		t.Fatal(e)
	}
	entry := &kookboxv1.QueueEntry{Id: "e1", Track: &kookboxv1.Track{Ref: localRef(l.t1)}}
	changed := &kookboxv1.Event{Seq: 4, Body: &kookboxv1.Event_TrackChanged{TrackChanged: &kookboxv1.TrackChanged{Entry: entry}}}
	snap := &kookboxv1.Event{Seq: 4, Body: &kookboxv1.Event_Snapshot{Snapshot: &kookboxv1.Snapshot{NowPlaying: entry}}}

	got := r.projector(auth.Principal{UserID: "amy"}, changed)
	if got == changed || got.GetTrackChanged().MyRating == nil || got.GetTrackChanged().GetMyRating() != 3 || got.GetSeq() != 4 {
		t.Errorf("amy's TrackChanged = %v", got)
	}
	if changed.GetTrackChanged().MyRating != nil {
		t.Error("shared event mutated")
	}
	if got := r.projector(auth.Principal{UserID: "amy"}, snap); got.GetSnapshot().GetNowPlayingMyRating() != 3 {
		t.Errorf("amy's Snapshot = %v", got)
	}
	mine := &kookboxv1.Event{Body: &kookboxv1.Event_MyRating{MyRating: &kookboxv1.MyRating{EntryId: "e1", Track: localRef(l.t1)}}}
	if got := r.projector(auth.Principal{UserID: "amy"}, mine); got.GetMyRating().GetStars() != 3 || got.GetMyRating().GetEntryId() != "e1" {
		t.Errorf("amy's MyRating = %v", got)
	}
	for name, p := range map[string]auth.Principal{"unrated": {UserID: "ben"}, "display": {UserID: "amy", Display: 1}} {
		if got := r.projector(p, changed); got != changed {
			t.Errorf("%s: event changed: %v", name, got)
		}
	}
	idle := &kookboxv1.Event{Body: &kookboxv1.Event_TrackChanged{TrackChanged: &kookboxv1.TrackChanged{}}}
	if got := r.projector(auth.Principal{UserID: "amy"}, idle); got != idle {
		t.Errorf("idle TrackChanged changed: %v", got)
	}
}

func TestEffectiveFilter(t *testing.T) {
	recent, two, rated := kookboxv1.SearchFilter_SEARCH_FILTER_RECENTLY_ADDED, kookboxv1.SearchFilter_SEARCH_FILTER_TWO_STARS, kookboxv1.SearchFilter_SEARCH_FILTER_RATED
	for _, c := range []struct {
		f       kookboxv1.SearchFilter
		ratedBy string
		want    kookboxv1.SearchFilter
	}{{recent, "", recent}, {recent, "ben", rated}, {kookboxv1.SearchFilter_SEARCH_FILTER_UNSPECIFIED, "ben", rated}, {two, "ben", two}} {
		if got := effectiveFilter(c.f, c.ratedBy); got != c.want {
			t.Errorf("effectiveFilter(%v, %q) = %v", c.f, c.ratedBy, got)
		}
	}
}

func TestSearchRatingFilterAndRatedBy(t *testing.T) {
	l := seedRated(t)
	lib := &fakeLibrary{res: source.Results{Tracks: []source.Track{{Ref: source.TrackRef{Source: "local", ID: "1"}, Title: "T", Rating: 2, AddedAt: time.UnixMilli(1)}}}}
	s := testSearcher(lib, &fakeSource{id: "subsonic:home"})
	s.users = l.st
	amy := auth.Principal{UserID: "amy"}
	ctx := t.Context()

	res, e := s.Search(ctx, amy, "main", &kookboxv1.Search{Merged: true, Filter: kookboxv1.SearchFilter_SEARCH_FILTER_TWO_STARS})
	if e != nil || len(res.GetGroups()) != 1 || res.GetGroups()[0].GetTracks()[0].GetRating() != 2 {
		t.Fatalf("2-star search = %v, %v", res, e)
	}
	if got := lib.q[0].Ratings; got.Viewer != "amy" || got.RatedBy != "" || got.Min != 2 || got.Max != 2 {
		t.Errorf("ratings = %+v", got)
	}

	if _, e := s.Search(ctx, amy, "main", &kookboxv1.Search{Merged: true, RatedBy: "ben"}); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_DENIED {
		t.Errorf("ben's private ratings: %v", e)
	}
	if _, e := s.Search(ctx, amy, "main", &kookboxv1.Search{Merged: true, RatedBy: "nobody"}); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
		t.Errorf("unknown user: %v", e)
	}
	if err := l.st.SetPublicRatings(ctx, db.SetPublicRatingsParams{ID: "ben", PublicRatings: 1}); err != nil {
		t.Fatal(err)
	}
	if _, e := s.Search(ctx, amy, "main", &kookboxv1.Search{Merged: true, RatedBy: "ben"}); e != nil {
		t.Fatalf("ben's public ratings: %v", e)
	}
	if got := lib.q[len(lib.q)-1].Ratings; got.RatedBy != "ben" || got.Min != 1 || got.Max != 3 {
		t.Errorf("rated_by alone means rated: %+v", got)
	}
	if _, e := s.Search(ctx, auth.Principal{UserID: "ben"}, "main", &kookboxv1.Search{Merged: true, RatedBy: "ben", Filter: kookboxv1.SearchFilter_SEARCH_FILTER_THREE_STARS}); e != nil {
		t.Errorf("own rated_by: %v", e)
	}

	if _, e := s.Browse(ctx, amy, "main", &kookboxv1.Browse{Filter: kookboxv1.SearchFilter_SEARCH_FILTER_RATED}); e != nil {
		t.Fatal(e)
	}
	if got := lib.browsed[0].Ratings; got.Viewer != "amy" || got.Min != 1 || got.Max != 3 {
		t.Errorf("browse ratings = %+v", got)
	}
	if err := l.st.SetPublicRatings(ctx, db.SetPublicRatingsParams{ID: "ben", PublicRatings: 0}); err != nil {
		t.Fatal(err)
	}
	if _, e := s.Browse(ctx, amy, "main", &kookboxv1.Browse{RatedBy: "ben"}); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_DENIED {
		t.Errorf("browse ben's private ratings: %v", e)
	}
}

func TestRaterLogsRatingsInTheJoinedRoom(t *testing.T) {
	l := seedRated(t)
	ctx := t.Context()
	room, err := l.st.CreateRoom(ctx, db.CreateRoomParams{Slug: "main", Name: "Main", CreatedAt: 1})
	if err != nil {
		t.Fatal(err)
	}
	r := newRater(l.st)
	r.roomID = func(_ context.Context, slug string) (int64, error) {
		if slug == "main" {
			return room.ID, nil
		}
		return 0, errors.New("no such room")
	}
	amy := auth.Principal{UserID: "amy"}
	album := &kookboxv1.Rate_Node{Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ALBUM, Id: strconv.FormatInt(l.album, 10)}}
	if _, e := r.Rate(ctx, amy, "main", &kookboxv1.Rate{Stars: 2, Target: album}); e != nil {
		t.Fatal(e)
	}
	if _, e := r.Rate(ctx, amy, "", &kookboxv1.Rate{Stars: 1, Target: &kookboxv1.Rate_Track{Track: localRef(l.t1)}}); e != nil {
		t.Fatal(e)
	}
	if _, e := r.Rate(ctx, amy, "gone", &kookboxv1.Rate{Stars: 1, Target: &kookboxv1.Rate_Track{Track: localRef(l.t1)}}); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INTERNAL {
		t.Fatalf("unknown room: %v", e)
	}
	events, err := l.st.ListPlayEvents(ctx, db.ListPlayEventsParams{RoomID: room.ID, Lim: 10})
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 3 {
		t.Fatalf("logged %d events, want one per album track: %+v", len(events), events)
	}
	for _, ev := range events {
		if ev.Kind != "rated" || ev.UserID.String != "amy" || ev.Data.String != `{"stars":2}` || ev.At != 5 {
			t.Errorf("event %+v", ev)
		}
	}
}
