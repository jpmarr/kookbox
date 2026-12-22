package room

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func openStore(t *testing.T) *store.Store {
	t.Helper()
	st, err := store.Open(context.Background(), filepath.Join(t.TempDir(), "kookbox.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	return st
}

func createRoom(t *testing.T, st *store.Store, slug string) int64 {
	t.Helper()
	r, err := st.CreateRoom(context.Background(), db.CreateRoomParams{Slug: slug, Name: slug, CreatedAt: 1})
	if err != nil {
		t.Fatal(err)
	}
	return r.ID
}

func addTracks(t *testing.T, st *store.Store, n int, dur time.Duration) []int64 {
	t.Helper()
	ids := make([]int64, n)
	for i := range n {
		id, err := st.UpsertTrack(context.Background(), db.UpsertTrackParams{
			Source: "local", SourceRef: fmt.Sprintf("/music/%d-%d.mp3", time.Now().UnixNano(), i),
			Title: fmt.Sprintf("Track %d", i), DurationMs: dur.Milliseconds(), Now: 1,
		})
		if err != nil {
			t.Fatal(err)
		}
		ids[i] = id
	}
	return ids
}

func removeTrack(t *testing.T, st *store.Store, id int64) {
	t.Helper()
	if err := st.RemoveTrack(context.Background(), db.RemoveTrackParams{ID: id, Now: 2}); err != nil {
		t.Fatal(err)
	}
}

func cycleOf(t *testing.T, st *store.Store, roomID int64) int64 {
	t.Helper()
	c, err := st.GetRoomCycle(context.Background(), roomID)
	if err != nil {
		t.Fatal(err)
	}
	return c
}

func playOut(t *testing.T, s *SQLStore, roomID int64, tr Track) {
	t.Helper()
	ctx := context.Background()
	e := &Entry{Track: tr, Kind: Filler, CreatedAt: time.Now()}
	if err := s.Commit(ctx, roomID, Change{Order: []*Entry{e}}, time.Now()); err != nil {
		t.Fatal(err)
	}
	if err := s.Commit(ctx, roomID, Change{Order: []*Entry{e}, Drawn: []int64{tr.ID}}, time.Now()); err != nil {
		t.Fatal(err)
	}
	if err := s.Commit(ctx, roomID, Change{Removed: []*Entry{e}}, time.Now()); err != nil {
		t.Fatal(err)
	}
}

func TestBagNoRepeatsWithinCycle(t *testing.T) {
	for _, n := range []int{1, 2, 20} {
		t.Run(fmt.Sprint(n), func(t *testing.T) {
			st := openStore(t)
			roomID := createRoom(t, st, "r")
			addTracks(t, st, n, time.Second)
			s := NewSQLStore(st)
			ctx := context.Background()
			if _, _, err := s.Load(ctx, roomID); err != nil {
				t.Fatal(err)
			}
			for cycle := int64(1); cycle <= 3; cycle++ {
				seen := map[int64]bool{}
				for range n {
					tr, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
					if err != nil || !ok {
						t.Fatalf("cycle %d draw: ok=%v err=%v", cycle, ok, err)
					}
					if seen[tr.ID] {
						t.Fatalf("cycle %d repeated track %d", cycle, tr.ID)
					}
					seen[tr.ID] = true
					if got := cycleOf(t, st, roomID); got != cycle {
						t.Fatalf("drawing in cycle %d, room cycle is %d", cycle, got)
					}
					playOut(t, s, roomID, tr)
				}
			}
		})
	}
}

func TestBagFavoursRatedAndAvoidsVotedOff(t *testing.T) {
	st := openStore(t)
	ctx := t.Context()
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 3, time.Second)
	liked, plain, disliked := ids[0], ids[1], ids[2]
	if _, err := st.DB.ExecContext(ctx, `INSERT INTO users (id, name, created_at) VALUES ('u1', 'Amy', 1)`); err != nil {
		t.Fatal(err)
	}
	if _, err := st.DB.ExecContext(ctx, `INSERT INTO ratings (user_id, track_id, stars, rated_at) VALUES ('u1', ?, 3, 1)`, liked); err != nil {
		t.Fatal(err)
	}
	for range 3 {
		if _, err := st.DB.ExecContext(ctx, `INSERT INTO play_events (room_id, track_id, kind, at) VALUES (?, ?, 'voted_off', 1)`, roomID, disliked); err != nil {
			t.Fatal(err)
		}
	}
	s := NewSQLStore(st)
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	const cycles = 150
	first := map[int64]int{}
	for range cycles {
		for i := range 3 {
			tr, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
			if err != nil || !ok {
				t.Fatalf("draw: ok=%v err=%v", ok, err)
			}
			if i == 0 {
				first[tr.ID]++
			}
			playOut(t, s, roomID, tr)
		}
	}
	// Expected first-draw shares: liked 3/5.5, plain 2/5.5, disliked 0.5/5.5.
	if first[liked] < cycles*2/5 || first[disliked] > cycles/5 || first[liked] <= first[plain] {
		t.Fatalf("first draws liked=%d plain=%d disliked=%d of %d", first[liked], first[plain], first[disliked], cycles)
	}
}

func TestBagSmallLibraryDoesNotBurnCycles(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	addTracks(t, st, 2, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	var queue []*Entry
	for {
		tr, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
		if err != nil {
			t.Fatal(err)
		}
		if !ok {
			break
		}
		queue = append(queue, &Entry{Track: tr, Kind: Filler, CreatedAt: time.Now()})
		if err := s.Commit(ctx, roomID, Change{Order: queue}, time.Now()); err != nil {
			t.Fatal(err)
		}
		if len(queue) > 2 {
			t.Fatalf("queued %d entries from a 2-track library", len(queue))
		}
	}
	if len(queue) != 2 {
		t.Fatalf("queued %d, want 2", len(queue))
	}
	for range 5 {
		if _, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now()); ok || err != nil {
			t.Fatalf("draw with everything queued: ok=%v err=%v", ok, err)
		}
	}
	if c := cycleOf(t, st, roomID); c != 1 {
		t.Fatalf("cycle advanced to %d while everything was queued", c)
	}
}

func bagRow(t *testing.T, st *store.Store, roomID, trackID int64) (cycle int64, drawn, reserved bool) {
	t.Helper()
	var d, r sql.NullInt64
	if err := st.DB.QueryRowContext(context.Background(),
		`SELECT cycle, drawn_at, reserved_entry_id FROM shuffle_bag WHERE room_id = ? AND track_id = ?`, roomID, trackID,
	).Scan(&cycle, &d, &r); err != nil {
		t.Fatal(err)
	}
	return cycle, d.Valid, r.Valid
}

func queueFillers(t *testing.T, s *SQLStore, roomID int64, n int) []*Entry {
	t.Helper()
	ctx := context.Background()
	var queue []*Entry
	for range n {
		tr, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
		if err != nil || !ok {
			t.Fatalf("draw: ok=%v err=%v", ok, err)
		}
		queue = append(queue, &Entry{Track: tr, Kind: Filler, CreatedAt: time.Now()})
		if err := s.Commit(ctx, roomID, Change{Order: queue}, time.Now()); err != nil {
			t.Fatal(err)
		}
	}
	return queue
}

func playHead(t *testing.T, s *SQLStore, roomID int64, queue []*Entry) []*Entry {
	t.Helper()
	ctx := context.Background()
	if err := s.Commit(ctx, roomID, Change{Order: queue, Drawn: []int64{queue[0].Track.ID}}, time.Now()); err != nil {
		t.Fatal(err)
	}
	if err := s.Commit(ctx, roomID, Change{Removed: queue[:1], Order: queue[1:]}, time.Now()); err != nil {
		t.Fatal(err)
	}
	return queue[1:]
}

func TestBagRollsWhenRemainingTracksAreQueued(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	addTracks(t, st, 4, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	queue := queueFillers(t, s, roomID, 4)
	first, second := queue[0].Track.ID, queue[1].Track.ID
	queue = playHead(t, s, roomID, queue)

	tr, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
	if err != nil || !ok || tr.ID != first {
		t.Fatalf("got %d ok=%v err=%v, want %d from the next cycle", tr.ID, ok, err, first)
	}
	if c := cycleOf(t, st, roomID); c != 2 {
		t.Fatalf("cycle %d, want 2", c)
	}
	for _, e := range queue {
		if c, drawn, reserved := bagRow(t, st, roomID, e.Track.ID); c != 1 || drawn || !reserved {
			t.Fatalf("queued track %d: cycle %d drawn %v reserved %v, want it kept reserved in cycle 1", e.Track.ID, c, drawn, reserved)
		}
	}
	queue = append(queue, &Entry{Track: tr, Kind: Filler, CreatedAt: time.Now()})
	if err := s.Commit(ctx, roomID, Change{Order: queue}, time.Now()); err != nil {
		t.Fatal(err)
	}

	playHead(t, s, roomID, queue)
	if c, drawn, reserved := bagRow(t, st, roomID, second); c != 1 || !drawn || reserved {
		t.Fatalf("played carried track: cycle %d drawn %v reserved %v, want drawn in cycle 1", c, drawn, reserved)
	}
	tr, ok, err = s.Draw(ctx, roomID, DrawOpts{}, time.Now())
	if err != nil || !ok || tr.ID != second {
		t.Fatalf("got %d ok=%v err=%v, want the carried track %d to join cycle 2", tr.ID, ok, err, second)
	}
	if c := cycleOf(t, st, roomID); c != 2 {
		t.Fatalf("cycle %d, want 2", c)
	}
}

func TestPlayedCarryoverRejoinsCurrentCycle(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	addTracks(t, st, 5, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	queue := queueFillers(t, s, roomID, 5)
	queue = playHead(t, s, roomID, queue)
	queue = playHead(t, s, roomID, queue)
	tr, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
	if err != nil || !ok {
		t.Fatalf("draw: ok=%v err=%v", ok, err)
	}
	queue = append(queue, &Entry{Track: tr, Kind: Filler, CreatedAt: time.Now()})
	if err := s.Commit(ctx, roomID, Change{Order: queue}, time.Now()); err != nil {
		t.Fatal(err)
	}
	if c := cycleOf(t, st, roomID); c != 2 {
		t.Fatalf("cycle %d, want 2", c)
	}
	carried := queue[0].Track.ID
	playHead(t, s, roomID, queue)
	if _, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now()); err != nil || !ok {
		t.Fatalf("draw: ok=%v err=%v", ok, err)
	}
	if c, drawn, _ := bagRow(t, st, roomID, carried); c != 2 || drawn {
		t.Fatalf("played carryover in cycle %d drawn %v, want it undrawn in cycle 2", c, drawn)
	}
}

func TestBagRollsPastQueuedRequest(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 2, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	filler := queueFillers(t, s, roomID, 1)
	other := ids[0]
	if other == filler[0].Track.ID {
		other = ids[1]
	}
	req, err := s.Track(ctx, other)
	if err != nil {
		t.Fatal(err)
	}
	queue := []*Entry{filler[0], {Track: req, Kind: Request, CreatedAt: time.Now()}}
	if err := s.Commit(ctx, roomID, Change{Order: queue}, time.Now()); err != nil {
		t.Fatal(err)
	}
	playHead(t, s, roomID, queue)

	tr, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
	if err != nil || !ok || tr.ID != filler[0].Track.ID {
		t.Fatalf("got %d ok=%v err=%v, want %d from the next cycle", tr.ID, ok, err, filler[0].Track.ID)
	}
	if c := cycleOf(t, st, roomID); c != 2 {
		t.Fatalf("cycle %d, want 2", c)
	}
}

func TestBagEmptyLibrary(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	s := NewSQLStore(st)
	ctx := context.Background()
	for range 3 {
		if _, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now()); ok || err != nil {
			t.Fatalf("ok=%v err=%v", ok, err)
		}
	}
	if c := cycleOf(t, st, roomID); c != 1 {
		t.Fatalf("empty library advanced the cycle to %d", c)
	}
	addTracks(t, st, 2, time.Second)
	if _, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now()); !ok || err != nil {
		t.Fatalf("draw after tracks arrived: ok=%v err=%v", ok, err)
	}
	if c := cycleOf(t, st, roomID); c != 1 {
		t.Fatalf("first draw happened in cycle %d", c)
	}
}

func TestBagEligibleHook(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 3, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	banned := ids[1]
	eligible := func(id int64, _ time.Time) bool { return id != banned }
	for range 6 {
		tr, ok, err := s.Draw(ctx, roomID, DrawOpts{Eligible: eligible}, time.Now())
		if err != nil || !ok {
			t.Fatalf("ok=%v err=%v", ok, err)
		}
		if tr.ID == banned {
			t.Fatal("drew an ineligible track")
		}
		playOut(t, s, roomID, tr)
	}
}

func TestBagNewTracksJoinCurrentCycle(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	addTracks(t, st, 1, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	first, _, _ := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
	playOut(t, s, roomID, first)
	added := addTracks(t, st, 1, time.Second)[0]
	if _, err := s.Refresh(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	tr, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
	if err != nil || !ok || tr.ID != added {
		t.Fatalf("got %d ok=%v err=%v, want the new track %d", tr.ID, ok, err, added)
	}
	if c := cycleOf(t, st, roomID); c != 1 {
		t.Fatalf("cycle %d, want 1", c)
	}
}

func TestTrimmedFillerReturnsToBag(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	addTracks(t, st, 1, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	tr, _, _ := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
	e := &Entry{Track: tr, Kind: Filler, CreatedAt: time.Now()}
	if err := s.Commit(ctx, roomID, Change{Order: []*Entry{e}}, time.Now()); err != nil {
		t.Fatal(err)
	}
	if _, ok, _ := s.Draw(ctx, roomID, DrawOpts{}, time.Now()); ok {
		t.Fatal("reserved track drawn again")
	}
	if err := s.Commit(ctx, roomID, Change{Removed: []*Entry{e}}, time.Now()); err != nil {
		t.Fatal(err)
	}
	again, ok, err := s.Draw(ctx, roomID, DrawOpts{}, time.Now())
	if err != nil || !ok || again.ID != tr.ID {
		t.Fatalf("got %d ok=%v err=%v, want %d back in the bag", again.ID, ok, err, tr.ID)
	}
	if c := cycleOf(t, st, roomID); c != 1 {
		t.Fatalf("cycle %d, want 1", c)
	}
}

func TestCommitOrdersAndLoadReportsGone(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 4, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	var es []*Entry
	for i, id := range ids {
		tr, err := s.Track(ctx, id)
		if err != nil {
			t.Fatal(err)
		}
		k := Filler
		if i == 2 {
			k = Request
		}
		es = append(es, &Entry{Track: tr, Kind: k, RequestedBy: "dev:jim", CreatedAt: time.UnixMilli(5)})
	}
	if err := s.Commit(ctx, roomID, Change{Order: es}, time.Now()); err != nil {
		t.Fatal(err)
	}
	reordered := []*Entry{es[0], es[2], es[3], es[1]}
	if err := s.Commit(ctx, roomID, Change{Order: reordered}, time.Now()); err != nil {
		t.Fatal(err)
	}
	removeTrack(t, st, ids[3])
	loaded, gone, err := s.Load(ctx, roomID)
	if err != nil || len(loaded) != 4 || !slices.Equal(gone, []int64{es[3].ID}) {
		t.Fatalf("load = %d entries, gone %v, %v; want 4 entries, gone [%d]", len(loaded), gone, err, es[3].ID)
	}
	if err := s.Commit(ctx, roomID, Change{Removed: []*Entry{es[3]}, Order: []*Entry{es[0], es[2], es[1]}}, time.Now()); err != nil {
		t.Fatal(err)
	}
	row, err := st.GetTrack(ctx, ids[3])
	if err != nil {
		t.Fatal(err)
	}
	if _, err := st.UpsertTrack(ctx, db.UpsertTrackParams{Source: "local", SourceRef: row.SourceRef, Title: "back", Now: 3}); err != nil {
		t.Fatal(err)
	}
	got, _, err := s.Load(ctx, roomID)
	if err != nil {
		t.Fatal(err)
	}
	removeTrack(t, st, ids[3])
	want := []*Entry{es[0], es[2], es[1]}
	if len(got) != len(want) {
		t.Fatalf("loaded %d entries, want %d", len(got), len(want))
	}
	for i := range want {
		if got[i].ID != want[i].ID || got[i].Kind != want[i].Kind || got[i].RequestedBy != want[i].RequestedBy {
			t.Fatalf("entry %d: got %+v, want %+v", i, got[i], want[i])
		}
	}
	if _, err := s.Track(ctx, ids[3]); !errors.Is(err, ErrGone) {
		t.Fatalf("removed track: %v", err)
	}
	removed := &Entry{Track: Track{ID: ids[3]}, Kind: Request, CreatedAt: time.Now()}
	if err := s.Commit(ctx, roomID, Change{Order: append(got, removed)}, time.Now()); !errors.Is(err, ErrGone) {
		t.Fatalf("queueing a removed track: %v", err)
	}
	if removed.ID != 0 {
		t.Fatal("failed commit assigned an id")
	}
}

func TestDedicationPersists(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 2, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	var es []*Entry
	for _, id := range ids {
		tr, err := s.Track(ctx, id)
		if err != nil {
			t.Fatal(err)
		}
		es = append(es, &Entry{Track: tr, Kind: Request, RequestedBy: "amy", Dedication: "hi", DedicatedTo: "bob", CreatedAt: time.UnixMilli(5)})
	}
	if err := s.Commit(ctx, roomID, Change{Order: es}, time.Now()); err != nil {
		t.Fatal(err)
	}
	if found, err := s.ClearDedication(ctx, roomID, es[1].ID); err != nil || !found {
		t.Fatalf("clear: %v, found %v", err, found)
	}
	if found, err := s.ClearDedication(ctx, roomID+1, es[0].ID); err != nil || found {
		t.Fatalf("clear in another room: %v, found %v", err, found)
	}
	got, _, err := s.Load(ctx, roomID)
	if err != nil {
		t.Fatal(err)
	}
	if got[0].Dedication != "hi" || got[0].DedicatedTo != "bob" || got[1].Dedication != "" || got[1].DedicatedTo != "" {
		t.Fatalf("loaded %+v, %+v", got[0], got[1])
	}
}

func TestDrawPanicReleasesTransaction(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	addTracks(t, st, 3, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	panicked := false
	func() {
		defer func() { panicked = recover() != nil }()
		_, _, _ = s.Draw(ctx, roomID, DrawOpts{Eligible: func(int64, time.Time) bool { panic("boom") }}, time.Now())
	}()
	if !panicked {
		t.Fatal("eligible hook was never called")
	}
	done := make(chan error, 1)
	go func() {
		_, _, err := s.Load(ctx, roomID)
		done <- err
	}()
	select {
	case err := <-done:
		if err != nil {
			t.Fatal(err)
		}
	case <-time.After(3 * time.Second):
		t.Fatal("write transaction still held after a panic")
	}
}

func TestDrawSkipsManyIneligibleTracks(t *testing.T) {
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 100, time.Second)
	s := NewSQLStore(st)
	ctx := context.Background()
	if _, _, err := s.Load(ctx, roomID); err != nil {
		t.Fatal(err)
	}
	only := ids[57]
	tr, ok, err := s.Draw(ctx, roomID, DrawOpts{Eligible: func(id int64, _ time.Time) bool { return id == only }}, time.Now())
	if err != nil || !ok || tr.ID != only {
		t.Fatalf("got %d ok=%v err=%v, want %d", tr.ID, ok, err, only)
	}
}
