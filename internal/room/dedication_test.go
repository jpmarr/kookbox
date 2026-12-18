package room

import (
	"context"
	"testing"
	"testing/synctest"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/rules"
)

func dedicationRoom(t *testing.T) (*Room, *scriptedPlayer, *memStore, *subscriber) {
	t.Helper()
	p := &scriptedPlayer{}
	store := newMemStore(6, song)
	store.bans[BanTarget{UserID: "ben"}] = Ban{Target: BanTarget{UserID: "ben"}}
	listener := perms{rules.RequestTrack: true}
	pp := &mutablePerms{
		u: userPerms{
			"amy": listener, "bob": listener, "ben": listener, "tv": listener,
			"mo": {rules.RequestTrack: true, rules.ModerateDedications: true},
		},
		spectators: map[string]bool{"tv": true},
	}
	r, _ := startRoom(t, Config{Store: store, Players: p.factory(), Upcoming: 2, Permissions: pp,
		Names: func(id string) string { return map[string]string{"amy": "Amy", "bob": "Bob"}[id] }})
	sub := &subscriber{}
	join(t, r, sub, "", 0)
	return r, p, store, sub
}

func requestFor(id, to, text string) *kookboxv1.Request {
	return &kookboxv1.Request{
		Target:            &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: id}},
		Dedication:        text,
		DedicatedToUserId: to,
	}
}

func TestDedicationRecipient(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, _, _, _ := dedicationRoom(t)
		amy := auth.Principal{UserID: "amy"}
		for name, c := range map[string]struct {
			to   string
			code kookboxv1.ErrorCode
		}{
			"self":       {"amy", kookboxv1.ErrorCode_ERROR_CODE_INVALID},
			"non-member": {"eve", kookboxv1.ErrorCode_ERROR_CODE_INVALID},
			"display":    {"tv", kookboxv1.ErrorCode_ERROR_CODE_INVALID},
			"banned":     {"ben", kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		} {
			if _, e := r.Request(context.Background(), amy, requestFor("5", c.to, "hi")); e.GetCode() != c.code {
				t.Errorf("%s: got %v, want %v", name, e, c.code)
			}
		}

		res, e := r.Request(context.Background(), amy, requestFor("5", "bob", "  "))
		if e != nil {
			t.Fatal(e)
		}
		var got *kookboxv1.QueueEntry
		r.do(func() { got = r.render(r.entry(res.GetEntryIds()[0])) })
		if got.GetDedication() != defaultDedication || got.GetDedicatedToUserId() != "bob" || got.GetDedicatedToName() != "Bob" {
			t.Fatalf("entry %v, want the default dedication to Bob", got)
		}
	})
}

func TestClearDedication(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		r, p, store, sub := dedicationRoom(t)
		startCued(t, r, p)
		ctx := context.Background()
		res, e := r.Request(ctx, auth.Principal{UserID: "amy"}, requestFor("5", "bob", "for you"))
		if e != nil {
			t.Fatal(e)
		}
		id := res.GetEntryIds()[0]
		clearAs := func(user, entry string) *kookboxv1.Error {
			_, e := r.ClearDedication(ctx, auth.Principal{UserID: user}, &kookboxv1.ClearDedication{EntryId: entry})
			return e
		}

		if e := clearAs("bob", id); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_DENIED {
			t.Fatalf("listener cleared: %v", e)
		}
		if e := clearAs("mo", "999"); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_CONFLICT {
			t.Fatalf("departed entry: %v", e)
		}
		if e := clearAs("amy", id); e != nil {
			t.Fatalf("requester: %v", e)
		}
		synctest.Wait()
		cleared := clearedEvents(sub)
		if len(cleared) != 1 || cleared[0].GetByUserId() != "amy" {
			t.Fatalf("cleared events %v", cleared)
		}
		up := cleared[0].GetOps()[0].GetUpdate().GetEntry()
		if up.GetId() != id || up.GetDedication() != "" || up.GetDedicatedToUserId() != "" {
			t.Fatalf("update %v", up)
		}
		e = clearAs("mo", id)
		synctest.Wait()
		if e != nil || len(clearedEvents(sub)) != 1 {
			t.Fatalf("no-op clear: %v, %d events", e, len(clearedEvents(sub)))
		}

		var head *Entry
		r.do(func() { head = r.head; head.Dedication, head.DedicatedTo = "x", "bob" })
		if e := clearAs("mo", head.key()); e != nil {
			t.Fatalf("moderator on head: %v", e)
		}
		synctest.Wait()
		if n := len(clearedEvents(sub)); n != 2 {
			t.Fatalf("%d cleared events after clearing the head", n)
		}

		loaded, _, _ := store.Load(ctx, 0)
		for _, e := range loaded {
			if e.Dedication != "" || e.DedicatedTo != "" {
				t.Fatalf("stored entry %d keeps %q for %q", e.ID, e.Dedication, e.DedicatedTo)
			}
		}
		checkModel(t, r, sub)
	})
}

func clearedEvents(s *subscriber) []*kookboxv1.QueueChanged {
	s.mu.Lock()
	defer s.mu.Unlock()
	var out []*kookboxv1.QueueChanged
	for _, ev := range s.events {
		if q := ev.GetQueueChanged(); q.GetReason() == kookboxv1.QueueChangeReason_QUEUE_CHANGE_REASON_DEDICATION_CLEARED {
			out = append(out, q)
		}
	}
	return out
}
