package room

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func addAlbum(t *testing.T, st *store.Store, artist, album string, trackNos ...int64) (artistID, albumID int64, ids []int64) {
	t.Helper()
	ctx := context.Background()
	artistID, err := st.UpsertArtist(ctx, db.UpsertArtistParams{Name: artist, NameKey: strings.ToLower(artist)})
	if err != nil {
		t.Fatal(err)
	}
	albumID, err = st.UpsertAlbum(ctx, db.UpsertAlbumParams{
		ArtistID: sql.NullInt64{Int64: artistID, Valid: true}, Title: album, TitleKey: strings.ToLower(album),
	})
	if err != nil {
		t.Fatal(err)
	}
	for _, n := range trackNos {
		id, err := st.UpsertTrack(ctx, db.UpsertTrackParams{
			Source: "local", SourceRef: fmt.Sprintf("/music/%s/%s/%d.mp3", artist, album, n),
			Title: fmt.Sprintf("%s %d", album, n), ArtistID: sql.NullInt64{Int64: artistID, Valid: true},
			AlbumID: sql.NullInt64{Int64: albumID, Valid: true}, TrackNo: sql.NullInt64{Int64: n, Valid: true},
			DurationMs: song.Milliseconds(), Now: 1,
		})
		if err != nil {
			t.Fatal(err)
		}
		ids = append(ids, id)
	}
	return artistID, albumID, ids
}

func TestSQLDrawExclusionsNeverRollTheCycle(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	a, _, _ := addAlbum(t, st, "A", "One", 1, 2, 3)
	_, _, bs := addAlbum(t, st, "B", "Two", 1)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	tr, ok, err := s.Draw(ctx, roomID, DrawOpts{ExcludeArtist: a}, time.Now())
	if err != nil || !ok || tr.ID != bs[0] {
		t.Fatalf("draw excluding A: %+v ok=%v err=%v", tr, ok, err)
	}
	before, _ := st.GetRoomCycle(ctx, roomID)
	if _, ok, err := s.Draw(ctx, roomID, DrawOpts{ExcludeArtist: a, ExcludeTracks: bs}, time.Now()); ok || err != nil {
		t.Fatalf("draw with nothing eligible: ok=%v err=%v", ok, err)
	}
	if after, _ := st.GetRoomCycle(ctx, roomID); after != before {
		t.Fatalf("cycle rolled %d -> %d", before, after)
	}
	if _, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now()); !ok || err != nil {
		t.Fatalf("plain draw afterwards: ok=%v err=%v", ok, err)
	}
}

func TestSQLAlbumTracks(t *testing.T) {
	st := openStore(t)
	artist, album, ids := addAlbum(t, st, "A", "One", 3, 1, 2)
	ctx := context.Background()
	if err := st.RemoveTrack(ctx, db.RemoveTrackParams{ID: ids[2], Now: 2}); err != nil {
		t.Fatal(err)
	}
	got, err := NewSQLStore(st).AlbumTracks(ctx, "local", album)
	if err != nil {
		t.Fatal(err)
	}
	if len(got) != 2 || got[0].ID != ids[1] || got[1].ID != ids[0] {
		t.Fatalf("album tracks %+v", got)
	}
	if got[0].ArtistID != artist || got[0].Album != "One" || got[0].Artist != "A" {
		t.Fatalf("metadata %+v", got[0])
	}
	if other, _ := NewSQLStore(st).AlbumTracks(ctx, "spotify", album); len(other) != 0 {
		t.Fatalf("other source %+v", other)
	}
}

func TestSQLRequestRulesSurviveRestart(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	_, _, as := addAlbum(t, st, "A", "One", 1, 2, 3)
	addAlbum(t, st, "B", "Two", 1, 2, 3, 4)
	cfg := func(p *scriptedPlayer) Config {
		return Config{ID: roomID, Slug: "r", Store: NewSQLStore(st), Players: p.factory(), Upcoming: 3}
	}
	p1 := &scriptedPlayer{}
	r1, stop := startRoom(t, cfg(p1))
	startCued(t, r1, p1)
	var head int64
	r1.do(func() { head = r1.head.Track.ID })
	want := slices.DeleteFunc(slices.Clone(as), func(id int64) bool { return id == head })[:2]
	first, second := request(t, r1, want[0]), request(t, r1, want[1])
	s1 := stateOf(t, r1)
	i, j := slices.Index(s1.upcoming, first), slices.Index(s1.upcoming, second)
	if i != 0 || j < 2 || s1.kinds[1] != Filler {
		t.Fatalf("same-artist requests not separated: %v %v", s1.upcoming, s1.kinds)
	}
	stop()
	<-r1.Done()

	p2 := &scriptedPlayer{}
	r2, _ := startRoom(t, cfg(p2))
	s2 := stateOf(t, r2)
	if s2.head != s1.head || !slices.Equal(s2.upcoming, s1.upcoming) || !slices.Equal(s2.kinds, s1.kinds) {
		t.Fatalf("restored %v %v, want %v %v", s2.upcoming, s2.kinds, s1.upcoming, s1.kinds)
	}
	r2.do(func() {
		if a := r2.upcoming[0].Track.ArtistID; a == 0 || a != r2.upcoming[j].Track.ArtistID {
			t.Errorf("restored artist ids %d / %d", a, r2.upcoming[j].Track.ArtistID)
		}
	})
}

func TestSQLReplacedFillerReleasesReservation(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	addTracks(t, st, 8, song)
	p := &scriptedPlayer{}
	r, _ := startRoom(t, Config{ID: roomID, Slug: "r", Store: NewSQLStore(st), Players: p.factory(), Upcoming: 3})
	startCued(t, r, p)
	var filler int64
	var entry string
	r.do(func() { filler, entry = r.upcoming[1].Track.ID, r.upcoming[1].key() })
	if got := request(t, r, filler); got != entry {
		t.Fatalf("request entry %s, want the filler's entry %s", got, entry)
	}
	var kind, by string
	if err := st.DB.QueryRow(`SELECT kind, requested_by FROM queue_entries WHERE id = ?`, entry).Scan(&kind, &by); err != nil {
		t.Fatal(err)
	}
	if kind != "request" || by != "dev:amy" {
		t.Fatalf("converted entry kind=%s by=%s", kind, by)
	}
	var reserved sql.NullInt64
	var drawn sql.NullInt64
	if err := st.DB.QueryRow(`SELECT reserved_entry_id, drawn_at FROM shuffle_bag WHERE room_id = ? AND track_id = ?`,
		roomID, filler).Scan(&reserved, &drawn); err != nil {
		t.Fatal(err)
	}
	if reserved.Valid || drawn.Valid {
		t.Fatalf("replaced filler: reserved=%v drawn=%v", reserved, drawn)
	}
	var copies int
	if err := st.DB.QueryRow(`SELECT count(*) FROM queue_entries WHERE room_id = ? AND track_id = ?`, roomID, filler).Scan(&copies); err != nil {
		t.Fatal(err)
	}
	if copies != 1 {
		t.Fatalf("%d queue entries for the requested track", copies)
	}
	if st := stateOf(t, r); len(st.upcoming) != 3 || st.kinds[0] != Request {
		t.Fatalf("upcoming %v %v", st.upcoming, st.kinds)
	}
}

func TestSQLPromotingARemovedFillerIsGone(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	addTracks(t, st, 2, song)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	tr, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
	if err != nil || !ok {
		t.Fatalf("draw: ok=%v err=%v", ok, err)
	}
	f := &Entry{Track: tr, Kind: Filler, CreatedAt: time.Now()}
	if err := s.Commit(ctx, roomID, Change{Order: []*Entry{f}}, time.Now()); err != nil {
		t.Fatal(err)
	}
	if err := st.RemoveTrack(ctx, db.RemoveTrackParams{ID: tr.ID, Now: 2}); err != nil {
		t.Fatal(err)
	}
	req := &Entry{ID: f.ID, Track: tr, Kind: Request, RequestedBy: "dev:amy", CreatedAt: time.Now()}
	if err := s.Commit(ctx, roomID, Change{Requested: []*Entry{req}, Order: []*Entry{req}}, time.Now()); !errors.Is(err, ErrGone) {
		t.Fatalf("promoting a removed filler: %v", err)
	}
}

func TestSQLIneligibleLibraryNeverRollsTheCycle(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 3, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	tr, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
	if err != nil || !ok {
		t.Fatalf("first draw: ok=%v err=%v", ok, err)
	}
	playOut(t, s, roomID, tr)
	none := func(int64, time.Time) bool { return false }
	for range 3 {
		if _, ok, err := s.Draw(ctx, roomID, DrawOpts{Eligible: none}, time.Now()); ok || err != nil {
			t.Fatalf("nothing eligible: ok=%v err=%v", ok, err)
		}
	}
	if c := cycleOf(t, st, roomID); c != 1 {
		t.Fatalf("cycle %d, want 1", c)
	}
	only := ids[2]
	if tr.ID == only {
		only = ids[1]
	}
	tr, ok, err = s.Draw(ctx, roomID, DrawOpts{Eligible: func(id int64, _ time.Time) bool { return id == only }}, time.Now())
	if err != nil || !ok || tr.ID != only {
		t.Fatalf("draw after a burned roll: %+v ok=%v err=%v", tr, ok, err)
	}
	if c := cycleOf(t, st, roomID); c != 2 {
		t.Fatalf("cycle %d, want 2", c)
	}
}

func TestSQLBannedTracksAreNotDrawnOrMarkedPlayed(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 3, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	now := time.Now()
	ban := Ban{Target: BanTarget{TrackID: ids[0]}, Until: now.Add(time.Minute), By: "amy"}
	if err := s.Commit(ctx, roomID, Change{Bans: []Ban{ban}}, now); err != nil {
		t.Fatal(err)
	}
	for range 2 {
		tr, ok, err := s.Draw(ctx, roomID, DrawOpts{}, now)
		if err != nil || !ok || tr.ID == ids[0] {
			t.Fatalf("draw with one banned: %+v ok=%v err=%v", tr, ok, err)
		}
		playOut(t, s, roomID, tr)
	}
	tr, ok, err := s.Draw(ctx, roomID, DrawOpts{}, now.Add(time.Minute))
	if err != nil || !ok || tr.ID != ids[0] {
		t.Fatalf("draw after the ban lapsed: %+v ok=%v err=%v", tr, ok, err)
	}
	if c := cycleOf(t, st, roomID); c != 1 {
		t.Fatalf("cycle %d, want 1", c)
	}
}

func TestSQLWhollyBannedLibraryNeverRolls(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 2, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	var bans []Ban
	for _, id := range ids {
		bans = append(bans, Ban{Target: BanTarget{TrackID: id}, By: "amy"})
	}
	if err := s.Commit(ctx, roomID, Change{Bans: bans}, time.Now()); err != nil {
		t.Fatal(err)
	}
	for range 3 {
		if _, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now()); ok || err != nil {
			t.Fatalf("all banned: ok=%v err=%v", ok, err)
		}
	}
	if c := cycleOf(t, st, roomID); c != 1 {
		t.Fatalf("cycle %d, want 1", c)
	}
}

func TestSQLBansAndVolumeRoundTrip(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 1, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if v, err := s.Volume(ctx, roomID); err != nil || v != 50 {
		t.Fatalf("default volume %d err=%v", v, err)
	}
	if err := s.SetVolume(ctx, roomID, 0); err != nil {
		t.Fatal(err)
	}
	if v, _ := s.Volume(ctx, roomID); v != 0 {
		t.Fatalf("volume %d, want 0", v)
	}
	until := time.UnixMilli(time.Now().Add(time.Hour).UnixMilli())
	user := Ban{Target: BanTarget{UserID: "bob"}, By: "amy"}
	track := Ban{Target: BanTarget{TrackID: ids[0]}, TrackSource: "local", Until: until, By: "amy"}
	if err := s.Commit(ctx, roomID, Change{Bans: []Ban{user, track}}, time.Now()); err != nil {
		t.Fatal(err)
	}
	user.By = "cat"
	if err := s.Commit(ctx, roomID, Change{Bans: []Ban{user}}, time.Now()); err != nil {
		t.Fatal(err)
	}
	got, err := s.Bans(ctx, roomID)
	if err != nil || !slices.Equal(got, []Ban{user, track}) {
		t.Fatalf("bans %+v err=%v", got, err)
	}
	if err := s.Commit(ctx, roomID, Change{Unbans: []BanTarget{user.Target, track.Target}}, time.Now()); err != nil {
		t.Fatal(err)
	}
	if got, _ := s.Bans(ctx, roomID); len(got) != 0 {
		t.Fatalf("bans after unban %+v", got)
	}
}
