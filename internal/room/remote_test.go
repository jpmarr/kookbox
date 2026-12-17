package room

import (
	"context"
	"testing"
	"testing/synctest"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

type fakeRemote struct {
	store   *memStore
	blocked string
}

func (f *fakeRemote) Admit(_ context.Context, _ int64, source, id string) (int64, error) {
	if source != "remote" || id != "abc" {
		return 0, ErrGone
	}
	if f.blocked != "" {
		return 0, &UnavailableError{Reason: f.blocked}
	}
	f.store.add(Track{ID: 100, Source: "remote", Title: "Remote"})
	return 100, nil
}

func (f *fakeRemote) Playable(_ context.Context, _ int64, source string) error {
	if source == "remote" && f.blocked != "" {
		return &UnavailableError{Reason: f.blocked}
	}
	return nil
}

func remoteReq(source, id string) *kookboxv1.Request {
	return &kookboxv1.Request{Target: &kookboxv1.Request_Track{Track: &kookboxv1.TrackRef{Source: source, Id: id}}}
}

func TestRemoteTracksAreAdmitted(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		remote := &fakeRemote{}
		r, store, sub := artistRoom(t, "ABCD", 2, Config{Remote: remote})
		remote.store = store
		mustAsk(t, r, remoteReq("remote", "abc"))
		wantQueue(t, r, sub, "r@100 fB2")

		if _, e := ask(r, remoteReq("remote", "nope")); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
			t.Fatalf("unknown remote track: %v", e)
		}
		remote.blocked = "Spotify isn't set up in this room"
		if _, e := ask(r, remoteReq("remote", "abc")); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE || e.GetDetail() != remote.blocked {
			t.Fatalf("blocked remote: %v", e)
		}
		if _, e := ask(r, remoteReq("remote", "100")); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
			t.Fatalf("library copy of a blocked source: %v", e)
		}
		store.mu.Lock()
		store.albums[100] = 9
		store.mu.Unlock()
		album := &kookboxv1.Request{Target: &kookboxv1.Request_Album{Album: &kookboxv1.AlbumRef{Source: "remote", Id: "9"}}}
		if _, e := ask(r, album); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
			t.Fatalf("album of a blocked source: %v", e)
		}
	})
}
