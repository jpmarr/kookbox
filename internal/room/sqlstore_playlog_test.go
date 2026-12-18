package room

import (
	"context"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func TestCommitLogsEventsWithNewEntryIDs(t *testing.T) {
	ctx := context.Background()
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 1, time.Minute)
	s := NewSQLStore(st)
	tr, err := s.Track(ctx, ids[0])
	if err != nil {
		t.Fatal(err)
	}
	e := &Entry{Track: tr, Kind: Request, RequestedBy: "bob", CreatedAt: time.Now()}
	at := time.UnixMilli(5000)
	if err := s.Commit(ctx, roomID, Change{Order: []*Entry{e}, Events: requestedEvents([]*Entry{e})}, at); err != nil {
		t.Fatal(err)
	}
	if err := s.Commit(ctx, roomID, Change{Order: []*Entry{e}, Events: []PlayEvent{banEvent(Ban{Target: BanTarget{UserID: "cat"}, By: "amy"})}}, at); err != nil {
		t.Fatal(err)
	}
	got, err := st.ListPlayEvents(ctx, db.ListPlayEventsParams{RoomID: roomID, Lim: 10})
	if err != nil || len(got) != 2 {
		t.Fatalf("events %+v, %v", got, err)
	}
	if r := got[0]; r.EntryID.Int64 != e.ID || e.ID == 0 || r.TrackID.Int64 != tr.ID || r.UserID.String != "bob" ||
		r.SubjectUserID.String != "bob" || r.Kind != "requested" || r.At != 5000 || r.Data.String != `{"dedication":false,"locked":false}` {
		t.Errorf("request row %+v (entry %d)", r, e.ID)
	}
	if r := got[1]; r.TrackID.Valid || r.EntryID.Valid || r.UserID.String != "amy" || r.SubjectUserID.String != "cat" || r.Data.String != `{"until":null}` {
		t.Errorf("ban row %+v", r)
	}
}

func TestFailedEventRollsBackTheChange(t *testing.T) {
	ctx := context.Background()
	st := openStore(t)
	roomID := createRoom(t, st, "r")
	ids := addTracks(t, st, 1, time.Minute)
	s := NewSQLStore(st)
	tr, err := s.Track(ctx, ids[0])
	if err != nil {
		t.Fatal(err)
	}
	e := &Entry{Track: tr, Kind: Filler, CreatedAt: time.Now()}
	bad := PlayEvent{Kind: "exploded", Entry: e}
	charge := Charge{UserID: "amy", Permission: rules.Skip, At: time.Now()}
	if err := s.Commit(ctx, roomID, Change{Order: []*Entry{e}, Charges: []Charge{charge}, Events: []PlayEvent{bad}}, time.Now()); err == nil {
		t.Fatal("a bad event committed")
	}
	if e.ID != 0 {
		t.Errorf("entry got id %d from a rolled-back commit", e.ID)
	}
	q, err := st.ListQueue(ctx, roomID)
	if err != nil || len(q) != 0 {
		t.Fatalf("queue %+v, %v", q, err)
	}
	uses, err := s.QuotaUses(ctx, roomID, time.Time{})
	if err != nil || len(uses) != 0 {
		t.Fatalf("charges %+v, %v", uses, err)
	}
}
