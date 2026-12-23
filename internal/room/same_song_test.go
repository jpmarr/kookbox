package room

import (
	"context"
	"database/sql"
	"slices"
	"strings"
	"testing"
	"testing/synctest"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/store"
)

const isrc = "GBAAA0000001"

// releaseRoom is artistRoom with the given tracks as releases of one song.
func releaseRoom(t *testing.T, artists string, upcoming int, releases ...int64) (*Room, *scriptedPlayer, *memStore, *subscriber) {
	t.Helper()
	store := newMemStore(len(artists), song)
	for i, a := range artists {
		store.setArtist(int64(a-'A')+1, int64(i+1))
	}
	store.setISRC(isrc, releases...)
	p := &scriptedPlayer{}
	r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: upcoming})
	sub := &subscriber{}
	join(t, r, sub, "", 0)
	startCued(t, r, p)
	return r, p, store, sub
}

func TestRequestReplacesFillerOfAnotherRelease(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, store, sub := releaseRoom(t, "ABCDEFCH", 3, 3, 7)
		wantQueue(t, r, sub, "fB2 fC3 fD4")
		var filler string
		r.do(func() { filler = r.upcoming[1].key() })
		ids := mustAsk(t, r, trackReq(7))
		wantQueue(t, r, sub, "rC7 fB2 fD4")
		if ids[0] == filler || p.lastCue() != ids[0] {
			t.Fatalf("request entry %s, replaced %s, cue %s", ids[0], filler, p.lastCue())
		}
		store.mu.Lock()
		defer store.mu.Unlock()
		if store.reserve[3] != 0 || store.drawn[3] {
			t.Fatalf("replaced filler: reserved=%d drawn=%v", store.reserve[3], store.drawn[3])
		}
	})
}

func TestRequestReplacesCuedFillerOfAnotherRelease(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, _, sub := releaseRoom(t, "ABCDEFBH", 3, 2, 7)
		cued := p.lastCue()
		ids := mustAsk(t, r, trackReq(7))
		wantQueue(t, r, sub, "rB7 fC3 fD4")
		if ids[0] == cued || p.lastCue() != ids[0] {
			t.Fatalf("request entry %s, cue %s, cued filler was %s", ids[0], p.lastCue(), cued)
		}
		startCued(t, r, p)
		r.do(func() {
			if r.head.Track.ID != 7 || r.head.key() != ids[0] {
				t.Errorf("playing track %d entry %s, want 7 entry %s", r.head.Track.ID, r.head.key(), ids[0])
			}
		})
	})
}

func TestRequestReplacesFillersOfEveryRelease(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, store, sub := releaseRoom(t, "ABBDEFGH", 3)
		store.setISRC(isrc, 2, 3)
		var same string
		r.do(func() {
			r.upcoming[0].Track.ISRC, r.upcoming[1].Track.ISRC = isrc, isrc
			same = r.upcoming[1].key()
		})
		ids := mustAsk(t, r, trackReq(3))
		wantQueue(t, r, sub, "rB3 fD4 fE5")
		if ids[0] != same {
			t.Fatalf("request entry %s, want its own filler's entry %s", ids[0], same)
		}
	})
}

func TestRequestReplacingASeparatorOfAnotherReleaseRefillsTheGap(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := releaseRoom(t, "XBCAAB", 4, 2, 6)
		mustAsk(t, r, trackReq(4))
		mustAsk(t, r, trackReq(5))
		wantQueue(t, r, sub, "rA4 fB2 rA5 fC3")
		mustAsk(t, r, trackReq(6))
		wantQueue(t, r, sub, "rA4 fC3 rA5 rB6")
	})
}

func TestRequestRejectsAnotherReleaseOfAPlayingOrRequestedSong(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, store, sub := releaseRoom(t, "ABCDAFFH", 3, 1, 5)
		store.setISRC("GBAAA0000002", 6, 7)
		if _, e := ask(r, trackReq(5)); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_CONFLICT || !strings.Contains(e.GetDetail(), "playing") {
			t.Fatalf("requesting the playing song: %v", e)
		}
		mustAsk(t, r, trackReq(6))
		if _, e := ask(r, trackReq(7)); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_CONFLICT || !strings.Contains(e.GetDetail(), "already requested") {
			t.Fatalf("requesting the song twice: %v", e)
		}
		wantQueue(t, r, sub, "rF6 fB2 fC3")
	})
}

func TestRequestKeepsFillerWhenAnISRCIsMissing(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, sub := releaseRoom(t, "ABCDEFCH", 3, 3)
		mustAsk(t, r, trackReq(7))
		wantQueue(t, r, sub, "rC7 fB2 fC3")
	})
}

func TestRequestAlbumQueuesASongOnce(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, store, sub := releaseRoom(t, "ABCDEEEH", 3, 5, 7)
		store.setAlbum(9, 5, 6, 7)
		if ids := mustAsk(t, r, albumReq(9)); len(ids) != 2 {
			t.Fatalf("entry ids %v, want 2", ids)
		}
		wantQueue(t, r, sub, "rE5 rE6 fB2")
	})
}

func setISRC(t *testing.T, st *store.Store, ids ...int64) {
	t.Helper()
	for _, id := range ids {
		if _, err := st.DB.Exec(`UPDATE tracks SET isrc = ? WHERE id = ?`, isrc, id); err != nil {
			t.Fatal(err)
		}
	}
}

func TestSQLRequestReplacesFillerOfAnotherRelease(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	tracks := addTracks(t, st, 8, song)
	p := &scriptedPlayer{}
	r, _ := startRoom(t, Config{ID: roomID, Slug: "r", Store: NewSQLStore(st), Players: p.factory(), Upcoming: 3})
	startCued(t, r, p)
	var filler, other int64
	r.do(func() {
		queued := []int64{r.head.Track.ID}
		for _, e := range r.upcoming {
			queued = append(queued, e.Track.ID)
		}
		filler = queued[2]
		other = tracks[slices.IndexFunc(tracks, func(id int64) bool { return !slices.Contains(queued, id) })]
		r.upcoming[1].Track.ISRC = isrc
	})
	setISRC(t, st, filler, other)
	entry := request(t, r, other)

	var copies int
	if err := st.DB.QueryRow(`SELECT count(*) FROM queue_entries WHERE track_id = ?`, filler).Scan(&copies); err != nil || copies != 0 {
		t.Fatalf("%d entries for the replaced filler, %v", copies, err)
	}
	var reserved, drawn sql.NullInt64
	if err := st.DB.QueryRow(`SELECT reserved_entry_id, drawn_at FROM shuffle_bag WHERE track_id = ?`, filler).Scan(&reserved, &drawn); err != nil {
		t.Fatal(err)
	}
	if reserved.Valid || drawn.Valid {
		t.Fatalf("replaced filler: reserved=%v drawn=%v", reserved, drawn)
	}
	var logged int64
	if err := st.DB.QueryRow(`SELECT track_id FROM play_events WHERE kind = 'requested' AND entry_id = ?`, entry).Scan(&logged); err != nil || logged != other {
		t.Fatalf("requested event for track %d, want %d (%v)", logged, other, err)
	}
	if st := stateOf(t, r); len(st.upcoming) != 3 || st.upcoming[0] != entry {
		t.Fatalf("upcoming %v, want %s first of 3", st.upcoming, entry)
	}
}

func TestSQLTracksCarryTheirISRC(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	_, album, ids := addAlbum(t, st, "A", "One", 1)
	setISRC(t, st, ids...)
	s := NewSQLStore(st)
	ctx := context.Background()
	tr, err := s.Track(ctx, ids[0])
	if err != nil || tr.ISRC != isrc {
		t.Fatalf("Track: isrc %q %v", tr.ISRC, err)
	}
	if ts, err := s.AlbumTracks(ctx, "local", album); err != nil || len(ts) != 1 || ts[0].ISRC != isrc {
		t.Fatalf("AlbumTracks: %+v %v", ts, err)
	}
	if err := s.Commit(ctx, roomID, Change{Order: []*Entry{{Track: tr, Kind: Request, CreatedAt: time.Now()}}}, time.Now()); err != nil {
		t.Fatal(err)
	}
	if es, _, err := s.Load(ctx, roomID); err != nil || len(es) != 1 || es[0].Track.ISRC != isrc {
		t.Fatalf("Load: %+v %v", es, err)
	}
}

func TestSQLDrawRollsPastAnotherReleaseOfAQueuedSong(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 3, song)
	setISRC(t, st, ids[1], ids[2])
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	queued := &Entry{Track: Track{ID: ids[1]}, Kind: Request, CreatedAt: time.Now()}
	if err := s.Commit(ctx, roomID, Change{Order: []*Entry{queued}, Drawn: ids[:1]}, time.Now()); err != nil {
		t.Fatal(err)
	}
	before := cycleOf(t, st, roomID)
	tr, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
	if err != nil || !ok || tr.ID != ids[0] {
		t.Fatalf("drew %d ok=%v err=%v, want the played track %d", tr.ID, ok, err, ids[0])
	}
	if after := cycleOf(t, st, roomID); after != before+1 {
		t.Fatalf("cycle %d -> %d, want one roll", before, after)
	}
}

func TestSQLDrawSkipsAnotherReleaseOfAnExcludedTrack(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 3, song)
	setISRC(t, st, ids[1], ids[2])
	s := NewSQLStore(st)
	for range 20 {
		tr, ok, err := s.Draw(context.Background(), roomID, DrawOpts{ExcludeTracks: ids[1:2]}, time.Now())
		if err != nil || !ok || tr.ID != ids[0] {
			t.Fatalf("drew %d ok=%v err=%v, want %d", tr.ID, ok, err, ids[0])
		}
	}
}
