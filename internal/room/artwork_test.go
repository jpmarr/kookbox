package room

import (
	"database/sql"
	"fmt"
	"strings"
	"sync/atomic"
	"testing"
	"testing/synctest"
	"time"

	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func TestRemoteTrackArtSurvivesRequestFillerAndReload(t *testing.T) {
	st := openStore(t)
	ctx := t.Context()
	room := createRoom(t, st, "r")
	s := NewSQLStore(st)
	id, err := st.UpsertPendingTrack(ctx, db.UpsertPendingTrackParams{
		Source: "subsonic:home", SourceRef: "s1", Title: "Song", DurationMs: 1000,
		ArtRef: sql.NullString{String: "al-1", Valid: true}, Now: 1,
	})
	if err != nil {
		t.Fatal(err)
	}
	tr, err := s.Track(ctx, id)
	if err != nil || tr.ArtID != "al-1" {
		t.Fatalf("requested track = %+v %v", tr, err)
	}
	entry := &Entry{Track: tr, Kind: Request, CreatedAt: time.UnixMilli(2)}
	c := Change{Order: []*Entry{entry}, Admitted: []Admission{{TrackID: id, Autoplay: true}}}
	if err := s.Commit(ctx, room, c, time.UnixMilli(3)); err != nil {
		t.Fatal(err)
	}
	q, _, err := s.Load(ctx, room)
	if err != nil || len(q) != 1 || q[0].Track.ArtID != "al-1" {
		t.Fatalf("reloaded queue = %v %v", q, err)
	}
	if got := q[0].proto().GetTrack().GetArtUrl(); got != "/art/subsonic:home/al-1" {
		t.Fatalf("art url %q", got)
	}
	if err := s.Commit(ctx, room, Change{Removed: q}, time.UnixMilli(4)); err != nil {
		t.Fatal(err)
	}
	filler, ok, err := s.Draw(ctx, room, DrawOpts{}, time.UnixMilli(5))
	if err != nil || !ok || filler.ID != id || filler.ArtID != "al-1" {
		t.Fatalf("filler = %+v %v %v", filler, ok, err)
	}
	if _, err := st.UpsertPendingTrack(ctx, db.UpsertPendingTrackParams{
		Source: "subsonic:home", SourceRef: "s1", Title: "Song", DurationMs: 1000, Now: 6,
	}); err != nil {
		t.Fatal(err)
	}
	if tr, err := s.Track(ctx, id); err != nil || tr.ArtID != "" {
		t.Fatalf("art kept after the source dropped it: %+v %v", tr, err)
	}
}

func TestLocalTrackArtComesFromItsAlbum(t *testing.T) {
	st := openStore(t)
	ctx := t.Context()
	s := NewSQLStore(st)
	album, err := store.PutAlbum(ctx, st.Queries, sql.NullInt64{}, "Homogenic", sql.NullInt64{})
	if err != nil {
		t.Fatal(err)
	}
	ids := make([]int64, 2)
	for i, ref := range []string{"/music/a.mp3", "/music/b.mp3"} {
		if ids[i], err = st.UpsertTrack(ctx, db.UpsertTrackParams{
			Source: "local", SourceRef: ref, Title: ref, AlbumID: sql.NullInt64{Int64: album, Valid: i == 0}, Now: 1,
		}); err != nil {
			t.Fatal(err)
		}
	}
	artURL := func(id int64) string {
		tr, err := s.Track(ctx, id)
		if err != nil {
			t.Fatal(err)
		}
		return (&Entry{Track: tr}).proto().GetTrack().GetArtUrl()
	}
	if got := artURL(ids[0]); got != "" {
		t.Fatalf("album without art gave art %q", got)
	}
	if _, err := st.SetAlbumArt(ctx, db.SetAlbumArtParams{ArtPath: sql.NullString{String: "/music/cover.jpg", Valid: true}, ArtRev: "r1", ID: album}); err != nil {
		t.Fatal(err)
	}
	want := "/art/local/" + entryKey(album) + "?v=r1"
	if got := artURL(ids[0]); got != want {
		t.Fatalf("art url %q, want %q", got, want)
	}
	if got := artURL(ids[1]); got != "" {
		t.Fatalf("track without an album has art %q", got)
	}
	tracks, err := s.AlbumTracks(ctx, "local", album)
	if err != nil || len(tracks) != 1 || tracks[0].ArtID != entryKey(album) || tracks[0].ArtRev != "r1" {
		t.Fatalf("album tracks = %+v %v", tracks, err)
	}
}

func TestArtURLEscapesIDs(t *testing.T) {
	e := &Entry{ID: 1, Track: Track{Source: "subsonic:home", SourceRef: "s1", ArtID: "al 1/x"}}
	if got := e.proto().GetTrack().GetArtUrl(); got != "/art/subsonic:home/al%201%2Fx" {
		t.Fatalf("art url %q", got)
	}
}

func TestArtURLCarriesRev(t *testing.T) {
	e := &Entry{ID: 1, Track: Track{Source: "local", ArtID: "7", ArtRev: "a b"}}
	if got := e.proto().GetTrack().GetArtUrl(); got != "/art/local/7?v=a+b" {
		t.Fatalf("art url %q", got)
	}
}

func TestArtOnlyRefreshKeepsCue(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, store, sub := scripted(t, 5, 3)
		startCued(t, r, p)
		cued := p.lastCue()
		var e *Entry
		r.do(func() {
			for _, u := range r.upcoming {
				if u.key() == cued {
					e = u
				}
			}
		})
		if e == nil {
			t.Fatal("nothing cued in the upcoming queue")
		}
		cues := len(p.cues)
		updated := e.Track
		updated.ArtID = "cover"
		store.add(updated)
		r.LibraryChanged()
		stateOf(t, r)
		if len(p.cues) != cues {
			t.Fatalf("an art change re-cued %v", p.cues[cues:])
		}
		var art string
		for _, ev := range sub.events {
			for _, op := range ev.GetQueueChanged().GetOps() {
				if u := op.GetUpdate(); u.GetEntry().GetId() == e.key() {
					art = u.GetEntry().GetTrack().GetArtUrl()
				}
			}
		}
		if art == "" {
			t.Fatal("no queue update carried the new art")
		}
		checkModel(t, r, sub)
	})
}

func TestArtRevChangeUpdatesEntryWithoutRecue(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, store, sub := scripted(t, 5, 3)
		startCued(t, r, p)
		cued := p.lastCue()
		var e *Entry
		r.do(func() {
			for _, u := range r.upcoming {
				if u.key() == cued {
					e = u
				}
			}
		})
		if e == nil {
			t.Fatal("nothing cued in the upcoming queue")
		}
		tr := e.Track
		tr.ArtID = "cover"
		store.add(tr)
		r.LibraryChanged()
		stateOf(t, r)
		cues := len(p.cues)
		tr.ArtRev = "r2"
		store.add(tr)
		r.LibraryChanged()
		stateOf(t, r)
		if len(p.cues) != cues {
			t.Fatalf("an art revision re-cued %v", p.cues[cues:])
		}
		var art string
		for _, ev := range sub.events {
			for _, op := range ev.GetQueueChanged().GetOps() {
				if u := op.GetUpdate(); u.GetEntry().GetId() == e.key() {
					art = u.GetEntry().GetTrack().GetArtUrl()
				}
			}
		}
		if !strings.HasSuffix(art, "?v=r2") {
			t.Fatalf("queue update art %q", art)
		}
		checkModel(t, r, sub)
	})
}

func TestStoredArtReachesHeadAndQueue(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		p := &scriptedPlayer{}
		store := newMemStore(0, song)
		for i := range 4 {
			store.add(Track{ID: int64(i + 1), Source: "spotify", SourceRef: fmt.Sprintf("s%d", i+1), Title: "T", Duration: song})
		}
		var wakes atomic.Int32
		r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: 3, MissingArt: func() { wakes.Add(1) }})
		sub := &subscriber{}
		join(t, r, sub, "", 0)
		head := startCued(t, r, p)
		if wakes.Load() == 0 {
			t.Fatal("queued tracks without art did not ask for artwork")
		}
		st := stateOf(t, r)
		for i := range 4 {
			tr, _ := store.Track(t.Context(), int64(i+1))
			tr.ArtID = fmt.Sprintf("img%d", i+1)
			store.add(tr)
		}
		cues := len(p.cues)
		r.ArtChanged()
		stateOf(t, r)
		if len(p.cues) != cues {
			t.Fatalf("an art change re-cued %v", p.cues[cues:])
		}
		updated := map[string]string{}
		for _, ev := range sub.events {
			for _, op := range ev.GetQueueChanged().GetOps() {
				if u := op.GetUpdate(); u != nil {
					updated[u.GetEntry().GetId()] = u.GetEntry().GetTrack().GetArtUrl()
				}
			}
		}
		for _, id := range append([]string{head}, st.upcoming...) {
			if !strings.HasPrefix(updated[id], "/art/spotify/img") {
				t.Fatalf("entry %s art update %q; updates %v", id, updated[id], updated)
			}
		}
		var nowArt string
		r.do(func() { nowArt = r.render(r.head).GetTrack().GetArtUrl() })
		if nowArt == "" {
			t.Fatal("head kept no art")
		}
		before := wakes.Load()
		r.ArtChanged()
		r.LibraryChanged()
		stateOf(t, r)
		if wakes.Load() != before {
			t.Fatal("asked for artwork with none missing")
		}
		checkModel(t, r, sub)
	})
}

func TestLocalTracksNeverAskForArt(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		var wakes atomic.Int32
		r, _ := startRoom(t, Config{Store: newMemStore(5, song), Players: (&scriptedPlayer{}).factory(), Upcoming: 3,
			MissingArt: func() { wakes.Add(1) }})
		stateOf(t, r)
		if wakes.Load() != 0 {
			t.Fatal("local tracks asked for artwork")
		}
	})
}
