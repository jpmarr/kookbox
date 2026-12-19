package main

import (
	"database/sql"
	"strconv"
	"testing"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/store/db"
)

func TestCharter(t *testing.T) {
	st, svc := testAuth(t, true)
	ctx := t.Context()
	room, err := st.CreateRoom(ctx, db.CreateRoomParams{Slug: "main", Name: "Main", CreatedAt: 1})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := st.DB.ExecContext(ctx, `INSERT INTO users (id, name, created_at) VALUES ('dev:amy', 'Amy', 1)`); err != nil {
		t.Fatal(err)
	}
	local, err := st.UpsertTrack(ctx, db.UpsertTrackParams{Source: "local", SourceRef: "/music/secret/path.mp3", Title: "Alpha\xff", Now: 1})
	if err != nil {
		t.Fatal(err)
	}
	for range 2 {
		if _, err := st.AppendPlayEvent(ctx, db.AppendPlayEventParams{RoomID: room.ID, TrackID: sql.NullInt64{Int64: local, Valid: true},
			UserID: sql.NullString{String: "dev:amy", Valid: true}, SubjectUserID: sql.NullString{String: "dev:amy", Valid: true},
			Kind: "requested", At: 1}); err != nil {
			t.Fatal(err)
		}
	}
	c := &charter{st: st, access: svc.Access(), log: discard()}
	amy := auth.Principal{UserID: "dev:amy"}

	list, e := c.ListCharts(ctx, amy, "main", &kookboxv1.ListCharts{})
	if e != nil || len(list.GetCharts()) != 7 {
		t.Fatalf("list %v, %v", list, e)
	}
	if ch := list.GetCharts()[3]; ch.GetId() != "user-requests" || ch.GetParent() != kookboxv1.ChartEntity_CHART_ENTITY_USER ||
		ch.GetEntity() != kookboxv1.ChartEntity_CHART_ENTITY_TRACK {
		t.Errorf("drill-down info %v", ch)
	}

	res, e := c.GetChart(ctx, amy, "main", &kookboxv1.GetChart{ChartId: "user-requests", ParentId: "dev:amy"})
	if e != nil {
		t.Fatal(e)
	}
	if res.GetTitle() != "Amy's Requests" || len(res.GetEntries()) != 1 {
		t.Fatalf("chart %v", res)
	}
	got := res.GetEntries()[0]
	if got.GetRank() != 1 || got.GetName() != "Alpha\uFFFD" || got.GetCaption() != "2 requests" || got.GetValue() != 2 ||
		got.GetTrack().GetSource() != "local" || got.GetTrack().GetId() != got.GetId() {
		t.Errorf("entry %v: local tracks must use the library id, never the file path", got)
	}
	if info := got.GetTrackInfo(); info.GetArtUrl() != "" || info.GetTitle() != got.GetName() || info.GetRef().GetId() != got.GetId() {
		t.Errorf("local track without art: %v", info)
	}
	remote, err := st.UpsertTrack(ctx, db.UpsertTrackParams{Source: "spotify", SourceRef: "sp1", Title: "Beta", Now: 1})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := st.DB.ExecContext(ctx, `UPDATE tracks SET art_ref = 'a/b c' WHERE id = ?`, remote); err != nil {
		t.Fatal(err)
	}
	if _, err := st.AppendPlayEvent(ctx, db.AppendPlayEventParams{RoomID: room.ID, TrackID: sql.NullInt64{Int64: remote, Valid: true},
		UserID: sql.NullString{String: "dev:amy", Valid: true}, SubjectUserID: sql.NullString{String: "dev:amy", Valid: true},
		Kind: "requested", At: 1}); err != nil {
		t.Fatal(err)
	}
	for _, ref := range []*kookboxv1.TrackRef{{Source: "local", Id: got.GetId()}, {Source: "spotify", Id: "sp1"}} {
		byRef, e := c.GetChart(ctx, amy, "main", &kookboxv1.GetChart{ChartId: "track-requesters", ParentTrack: ref})
		if e != nil || len(byRef.GetEntries()) != 1 || byRef.GetEntries()[0].GetId() != "dev:amy" {
			t.Errorf("track-requesters by %v: %v, %v", ref, byRef, e)
		}
	}
	mine, e := c.GetChart(ctx, amy, "main", &kookboxv1.GetChart{ChartId: "user-requests", ParentId: "dev:amy"})
	if e != nil {
		t.Fatal(e)
	}
	for _, en := range mine.GetEntries() {
		if info := en.GetTrackInfo(); en.GetTrack().GetSource() == "spotify" &&
			(info.GetArtUrl() != "/art/spotify/a%2Fb%20c" || info.GetLink() != "https://open.spotify.com/track/sp1") {
			t.Errorf("remote track info %v", info)
		}
	}
	if _, err := svc.UpdateProfile(ctx, amy, auth.ProfileChange{Avatar: new("star:teal")}); err != nil {
		t.Fatal(err)
	}
	users, e := c.GetChart(ctx, amy, "main", &kookboxv1.GetChart{ChartId: "top-requesters"})
	if e != nil || len(users.GetEntries()) != 1 || users.GetEntries()[0].GetTrack() != nil || users.GetEntries()[0].GetTrackInfo() != nil || users.GetEntries()[0].GetAvatar() != "star:teal" {
		t.Errorf("user chart %v, %v", users, e)
	}
	drill, e := c.GetChart(ctx, amy, "main", &kookboxv1.GetChart{ChartId: "user-requests", ParentId: "dev:amy"})
	if e != nil || drill.GetParentAvatar() != "star:teal" {
		t.Errorf("drill-down parent avatar %v, %v", drill, e)
	}
	if res.GetEntries()[0].GetAvatar() != "" {
		t.Errorf("track chart entry carries an avatar: %v", res.GetEntries()[0])
	}

	for name, call := range map[string]struct {
		p    auth.Principal
		room string
		q    *kookboxv1.GetChart
		want kookboxv1.ErrorCode
	}{
		"no room":       {amy, "", &kookboxv1.GetChart{ChartId: "narky"}, kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"unknown room":  {amy, "nope", &kookboxv1.GetChart{ChartId: "narky"}, kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"not a member":  {auth.Principal{UserID: "bob"}, "main", &kookboxv1.GetChart{ChartId: "narky"}, kookboxv1.ErrorCode_ERROR_CODE_DENIED},
		"unknown chart": {amy, "main", &kookboxv1.GetChart{ChartId: "nope"}, kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"bad parent":    {amy, "main", &kookboxv1.GetChart{ChartId: "user-requests", ParentId: "zed"}, kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"unknown track": {amy, "main", &kookboxv1.GetChart{ChartId: "track-requesters", ParentTrack: &kookboxv1.TrackRef{Source: "spotify", Id: "nope"}},
			kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"remote id as local": {amy, "main", &kookboxv1.GetChart{ChartId: "track-requesters", ParentTrack: &kookboxv1.TrackRef{Source: "local", Id: strconv.FormatInt(remote, 10)}},
			kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"local id not a number": {amy, "main", &kookboxv1.GetChart{ChartId: "track-requesters", ParentTrack: &kookboxv1.TrackRef{Source: "local", Id: "x"}},
			kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		"track parent on a top-level chart": {amy, "main", &kookboxv1.GetChart{ChartId: "narky", ParentTrack: &kookboxv1.TrackRef{Source: "spotify", Id: "sp1"}},
			kookboxv1.ErrorCode_ERROR_CODE_INVALID},
	} {
		if _, e := c.GetChart(ctx, call.p, call.room, call.q); e.GetCode() != call.want {
			t.Errorf("%s: %v, want %v", name, e, call.want)
		}
	}
	if _, e := c.ListCharts(ctx, auth.Principal{UserID: "bob"}, "main", &kookboxv1.ListCharts{}); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_DENIED {
		t.Errorf("list as a non-member: %v", e)
	}
}
