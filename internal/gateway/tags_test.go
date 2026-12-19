package gateway

import (
	"context"
	"testing"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
)

type fakeTagger struct{ room string }

func (f *fakeTagger) ListTags(_ context.Context, _ auth.Principal, room string, _ *kookboxv1.ListTags) (*kookboxv1.ListTagsResult, *kookboxv1.Error) {
	f.room = room
	return &kookboxv1.ListTagsResult{Tags: []*kookboxv1.LibraryTag{{Name: "xmas"}}}, nil
}

func (f *fakeTagger) CreateTag(context.Context, auth.Principal, string, *kookboxv1.CreateTag) (*kookboxv1.CreateTagResult, *kookboxv1.Error) {
	return &kookboxv1.CreateTagResult{}, nil
}

func (f *fakeTagger) ApplyTags(_ context.Context, _ auth.Principal, _ string, q *kookboxv1.ApplyTags) (*kookboxv1.ApplyTagsResult, *kookboxv1.Error) {
	return &kookboxv1.ApplyTagsResult{Tracks: uint32(len(q.GetTargets()))}, nil
}

func (f *fakeTagger) TagSummary(context.Context, auth.Principal, string, *kookboxv1.TagSummary) (*kookboxv1.TagSummaryResult, *kookboxv1.Error) {
	return &kookboxv1.TagSummaryResult{Tracks: 7}, nil
}

func (f *fakeTagger) RenameTag(context.Context, auth.Principal, string, *kookboxv1.RenameTag) (*kookboxv1.RenameTagResult, *kookboxv1.Error) {
	return &kookboxv1.RenameTagResult{Merged: true}, nil
}

func (f *fakeTagger) DeleteTag(context.Context, auth.Principal, string, *kookboxv1.DeleteTag) (*kookboxv1.DeleteTagResult, *kookboxv1.Error) {
	return nil, &kookboxv1.Error{Code: kookboxv1.ErrorCode_ERROR_CODE_DENIED}
}

func (f *fakeTagger) SetTagSeasonal(context.Context, auth.Principal, string, *kookboxv1.SetTagSeasonal) (*kookboxv1.SetTagSeasonalResult, *kookboxv1.Error) {
	return &kookboxv1.SetTagSeasonalResult{}, nil
}

func TestTagCommands(t *testing.T) {
	list := &kookboxv1.Command{Id: "1", Kind: &kookboxv1.Command_ListTags{ListTags: &kookboxv1.ListTags{}}}
	_, plain := newServer(t, Config{Hub: fakeHub{"r1": newFakeRoom("r1")}})
	c := mustDial(t, userURL(plain, "alice"))
	c.send(list)
	if res := c.result(); res.GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
		t.Fatalf("without a tagger: %v", res)
	}
	c.send(&kookboxv1.Command{Id: "2", Kind: &kookboxv1.Command_SetTrackSeasons{SetTrackSeasons: &kookboxv1.SetTrackSeasons{}}}) //nolint:staticcheck // the deprecated command must still answer
	if res := c.result(); res.GetError().GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
		t.Fatalf("deprecated SetTrackSeasons: %v", res)
	}

	tg := &fakeTagger{}
	_, url := newServer(t, Config{Hub: fakeHub{"r1": newFakeRoom("r1")}, Tagger: tg})
	c = mustDial(t, userURL(url, "alice"))
	c.join("3", "r1", "", 0)
	c.send(list)
	if res := resultFor(c, "1"); res.GetListTags().GetTags()[0].GetName() != "xmas" || tg.room != "r1" {
		t.Fatalf("list %v in %q", res, tg.room)
	}
	for _, tc := range []struct {
		cmd *kookboxv1.Command
		ok  func(*kookboxv1.Result) bool
	}{
		{&kookboxv1.Command{Id: "4", Kind: &kookboxv1.Command_CreateTag{CreateTag: &kookboxv1.CreateTag{}}},
			func(r *kookboxv1.Result) bool { return r.GetCreateTag() != nil }},
		{&kookboxv1.Command{Id: "5", Kind: &kookboxv1.Command_ApplyTags{ApplyTags: &kookboxv1.ApplyTags{Targets: []*kookboxv1.TagTarget{{}, {}}}}},
			func(r *kookboxv1.Result) bool { return r.GetApplyTags().GetTracks() == 2 }},
		{&kookboxv1.Command{Id: "6", Kind: &kookboxv1.Command_TagSummary{TagSummary: &kookboxv1.TagSummary{}}},
			func(r *kookboxv1.Result) bool { return r.GetTagSummary().GetTracks() == 7 }},
		{&kookboxv1.Command{Id: "7", Kind: &kookboxv1.Command_RenameTag{RenameTag: &kookboxv1.RenameTag{}}},
			func(r *kookboxv1.Result) bool { return r.GetRenameTag().GetMerged() }},
		{&kookboxv1.Command{Id: "8", Kind: &kookboxv1.Command_DeleteTag{DeleteTag: &kookboxv1.DeleteTag{}}},
			func(r *kookboxv1.Result) bool { return r.GetError().GetCode() == kookboxv1.ErrorCode_ERROR_CODE_DENIED }},
		{&kookboxv1.Command{Id: "9", Kind: &kookboxv1.Command_SetTagSeasonal{SetTagSeasonal: &kookboxv1.SetTagSeasonal{}}},
			func(r *kookboxv1.Result) bool { return r.GetSetTagSeasonal() != nil }},
	} {
		c.send(tc.cmd)
		if res := resultFor(c, tc.cmd.GetId()); !tc.ok(res) {
			t.Errorf("command %s: %v", tc.cmd.GetId(), res)
		}
	}
}

func resultFor(c *client, id string) *kookboxv1.Result {
	for {
		if res := c.mustRecv().GetResult(); res.GetCommandId() == id {
			return res
		}
	}
}
