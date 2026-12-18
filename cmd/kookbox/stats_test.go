package main

import (
	"context"
	"database/sql"
	"errors"
	"strconv"
	"testing"

	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type failingStats struct{ *store.Store }

func (failingStats) UserStats(context.Context, int64, string) (store.Stats, error) {
	return store.Stats{}, errors.New("disk on fire")
}

func TestCharterGetStats(t *testing.T) {
	st, svc := testAuth(t, true)
	ctx := t.Context()
	var rooms [2]int64
	for i, slug := range []string{"main", "attic"} {
		r, err := st.CreateRoom(ctx, db.CreateRoomParams{Slug: slug, Name: slug, CreatedAt: 1})
		if err != nil {
			t.Fatal(err)
		}
		rooms[i] = r.ID
	}
	if _, err := st.DB.ExecContext(ctx, `INSERT INTO users (id, name, created_at) VALUES ('dev:amy', 'Amy', 1), ('dev:bob', 'Bob', 1)`); err != nil {
		t.Fatal(err)
	}
	artist, err := st.UpsertArtist(ctx, db.UpsertArtistParams{Name: "Björk", NameKey: "bjork"})
	if err != nil {
		t.Fatal(err)
	}
	album, err := st.UpsertAlbum(ctx, db.UpsertAlbumParams{ArtistID: sql.NullInt64{Int64: artist, Valid: true}, Title: "Homogenic", TitleKey: "homogenic"})
	if err != nil {
		t.Fatal(err)
	}
	local, err := st.UpsertTrack(ctx, db.UpsertTrackParams{Source: "local", SourceRef: "/m/joga.mp3", Title: "Jóga",
		ArtistID: sql.NullInt64{Int64: artist, Valid: true}, AlbumID: sql.NullInt64{Int64: album, Valid: true}, Now: 1})
	if err != nil {
		t.Fatal(err)
	}
	remote, err := st.UpsertTrack(ctx, db.UpsertTrackParams{Source: "spotify", SourceRef: "sp1", Title: "Bachelorette",
		ArtistID: sql.NullInt64{Int64: artist, Valid: true}, Now: 1})
	if err != nil {
		t.Fatal(err)
	}
	log := func(roomID, track int64, kind string, n int) {
		for range n {
			if _, err := st.AppendPlayEvent(ctx, db.AppendPlayEventParams{RoomID: roomID, TrackID: sql.NullInt64{Int64: track, Valid: true},
				UserID: sql.NullString{String: "dev:bob", Valid: true}, SubjectUserID: sql.NullString{String: "dev:amy", Valid: true},
				Kind: kind, At: 1}); err != nil {
				t.Fatal(err)
			}
		}
	}
	log(rooms[0], local, "requested", 4)
	log(rooms[0], local, "played", 3)
	log(rooms[0], local, "skipped", 2)
	log(rooms[0], local, "voted_off", 1)
	log(rooms[0], remote, "requested", 1)
	log(rooms[1], local, "requested", 7)

	c := &charter{st: st, access: svc.Access(), log: discard()}
	amy := auth.Principal{UserID: "dev:amy"}
	localRef := &kookboxv1.TrackRef{Source: "local", Id: strconv.FormatInt(local, 10)}
	node := func(kind kookboxv1.BrowseKind, id string) *kookboxv1.GetStats {
		return &kookboxv1.GetStats{Target: &kookboxv1.GetStats_Node{Node: &kookboxv1.BrowseNode{Kind: kind, Id: id}}}
	}
	track := func(src, id string) *kookboxv1.GetStats {
		return &kookboxv1.GetStats{Target: &kookboxv1.GetStats_Track{Track: &kookboxv1.TrackRef{Source: src, Id: id}}}
	}
	user := func(id string) *kookboxv1.GetStats {
		return &kookboxv1.GetStats{Target: &kookboxv1.GetStats_UserId{UserId: id}}
	}
	all := &kookboxv1.GetStatsResult{Played: 3, Requested: 4, Skipped: 2, VotedOff: 1}
	for name, call := range map[string]struct {
		q    *kookboxv1.GetStats
		want *kookboxv1.GetStatsResult
	}{
		"local track":         {&kookboxv1.GetStats{Target: &kookboxv1.GetStats_Track{Track: localRef}}, all},
		"remote track":        {track("spotify", "sp1"), &kookboxv1.GetStatsResult{Requested: 1}},
		"uncatalogued remote": {track("spotify", "never-seen"), &kookboxv1.GetStatsResult{}},
		"album":               {node(kookboxv1.BrowseKind_BROWSE_KIND_ALBUM, strconv.FormatInt(album, 10)), all},
		"artist":              {node(kookboxv1.BrowseKind_BROWSE_KIND_ARTIST, strconv.FormatInt(artist, 10)), &kookboxv1.GetStatsResult{Played: 3, Requested: 5, Skipped: 2, VotedOff: 1}},
		"requester":           {user("dev:amy"), &kookboxv1.GetStatsResult{Played: 3, Requested: 5, Skipped: 2, VotedOff: 1}},
		"actor":               {user("dev:bob"), &kookboxv1.GetStatsResult{}},
	} {
		got, e := c.GetStats(ctx, amy, "main", call.q)
		if e != nil || !proto.Equal(got, call.want) {
			t.Errorf("%s: %v, %v; want %v", name, got, e, call.want)
		}
	}
	if got, e := c.GetStats(ctx, amy, "attic", user("dev:amy")); e != nil || !proto.Equal(got, &kookboxv1.GetStatsResult{Requested: 7}) {
		t.Errorf("other room: %v, %v", got, e)
	}

	for name, call := range map[string]struct {
		p    auth.Principal
		room string
		q    *kookboxv1.GetStats
		want kookboxv1.ErrorCode
	}{
		"no room":            {amy, "", user("dev:amy"), kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"unknown room":       {amy, "nope", user("dev:amy"), kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"not a member":       {auth.Principal{UserID: "bob"}, "main", user("dev:amy"), kookboxv1.ErrorCode_ERROR_CODE_DENIED},
		"no target":          {amy, "main", &kookboxv1.GetStats{}, kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"empty user":         {amy, "main", user(""), kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"empty track":        {amy, "main", track("", ""), kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"local id not a num": {amy, "main", track("local", "x"), kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"remote id as local": {amy, "main", track("local", strconv.FormatInt(remote, 10)), kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"unknown local id":   {amy, "main", track("local", "999999"), kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"unknown artist":     {amy, "main", node(kookboxv1.BrowseKind_BROWSE_KIND_ARTIST, ""), kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"loose node":         {amy, "main", node(kookboxv1.BrowseKind_BROWSE_KIND_LOOSE, strconv.FormatInt(artist, 10)), kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"no kind":            {amy, "main", node(kookboxv1.BrowseKind_BROWSE_KIND_UNSPECIFIED, "1"), kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"album id not a num": {amy, "main", node(kookboxv1.BrowseKind_BROWSE_KIND_ALBUM, "x"), kookboxv1.ErrorCode_ERROR_CODE_INVALID},
	} {
		if _, e := c.GetStats(ctx, call.p, call.room, call.q); e.GetCode() != call.want {
			t.Errorf("%s: %v, want %v", name, e, call.want)
		}
	}

	broken := &charter{st: failingStats{st}, access: svc.Access(), log: discard()}
	if _, e := broken.GetStats(ctx, amy, "main", user("dev:amy")); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INTERNAL {
		t.Errorf("store failure: %v", e)
	}
}
