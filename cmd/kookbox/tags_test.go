package main

import (
	"log/slog"
	"strconv"
	"strings"
	"testing"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/source/local"
)

func newTagger(t *testing.T) (ratedLib, *tagger, *int) {
	l := seedRated(t)
	changes := 0
	return l, &tagger{st: l.st, changed: func() { changes++ }, log: slog.New(slog.DiscardHandler), now: time.Now}, &changes
}

func localTarget(id int64) *kookboxv1.TagTarget {
	return &kookboxv1.TagTarget{Target: &kookboxv1.TagTarget_Track{Track: &kookboxv1.TrackRef{Source: "local", Id: strconv.FormatInt(id, 10)}}}
}

var owner = auth.Principal{UserID: "amy", ServerOwner: true}

func TestTagWritesNeedAServerOwner(t *testing.T) {
	l, tg, changes := newTagger(t)
	ctx := t.Context()
	listener := auth.Principal{UserID: "ben"}
	apply := &kookboxv1.ApplyTags{Targets: []*kookboxv1.TagTarget{localTarget(l.t1)}, Add: []string{"80s"}}
	if _, e := tg.ApplyTags(ctx, listener, "", apply); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_DENIED {
		t.Fatalf("listener apply: %v", e)
	}
	if _, e := tg.CreateTag(ctx, auth.Principal{UserID: "amy", ServerOwner: true, Display: 1}, "", &kookboxv1.CreateTag{Name: "x"}); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_DENIED {
		t.Fatalf("owner display create: %v", e)
	}
	if *changes != 0 {
		t.Fatalf("refused writes announced %d changes", *changes)
	}
	res, e := tg.ApplyTags(ctx, owner, "", apply)
	if e != nil || res.GetTracks() != 1 || *changes != 1 {
		t.Fatalf("owner apply %v %v, %d changes", res, e, *changes)
	}
	list, e := tg.ListTags(ctx, listener, "", &kookboxv1.ListTags{})
	if e != nil || len(list.GetTags()) != 1 || list.GetTags()[0].GetName() != "80s" || list.GetTags()[0].GetTracks() != 1 {
		t.Fatalf("listener list %v %v", list, e)
	}
}

func TestTagRequestsAreValidated(t *testing.T) {
	l, tg, changes := newTagger(t)
	ctx := t.Context()
	one := []*kookboxv1.TagTarget{localTarget(l.t1)}
	many := make([]*kookboxv1.TagTarget, maxTagTargets+1)
	for i := range many {
		many[i] = localTarget(l.t1)
	}
	for name, q := range map[string]*kookboxv1.ApplyTags{
		"no change":      {Targets: one},
		"bad name":       {Targets: one, Add: []string{"Big Hits"}},
		"add and remove": {Targets: one, Add: []string{"a"}, Remove: []string{"a"}},
		"no targets":     {Add: []string{"a"}},
		"too many":       {Targets: many, Add: []string{"a"}},
		"unknown node":   {Targets: []*kookboxv1.TagTarget{{Target: &kookboxv1.TagTarget_Node{Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ALBUM}}}}, Add: []string{"a"}},
		"no live tracks": {Targets: []*kookboxv1.TagTarget{localTarget(l.pending + 100)}, Add: []string{"a"}},
		"too many tags":  {Targets: one, Add: strings.Fields(strings.Repeat("a ", maxTagChanges+1))},
	} {
		if _, e := tg.ApplyTags(ctx, owner, "", q); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
			t.Errorf("%s: %v", name, e)
		}
	}
	if _, e := tg.CreateTag(ctx, owner, "", &kookboxv1.CreateTag{Name: "xmas", Seasonal: true}); e != nil {
		t.Fatal(e)
	}
	if _, e := tg.CreateTag(ctx, owner, "", &kookboxv1.CreateTag{Name: "xmas"}); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_CONFLICT {
		t.Fatalf("duplicate: %v", e)
	}
	if _, e := tg.RenameTag(ctx, owner, "", &kookboxv1.RenameTag{From: "xmas", To: "xmas"}); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
		t.Fatalf("same name: %v", e)
	}
	if _, e := tg.SetTagSeasonal(ctx, owner, "", &kookboxv1.SetTagSeasonal{Name: "nope"}); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
		t.Fatalf("unknown seasonal: %v", e)
	}
	if *changes != 1 {
		t.Fatalf("%d changes announced, want only the create", *changes)
	}
}

func TestTagSummaryAndTagFilteredListings(t *testing.T) {
	l, tg, _ := newTagger(t)
	ctx := t.Context()
	album := &kookboxv1.TagTarget{Target: &kookboxv1.TagTarget_Node{Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ALBUM, Id: strconv.FormatInt(l.album, 10)}}}
	if _, e := tg.ApplyTags(ctx, owner, "", &kookboxv1.ApplyTags{Targets: []*kookboxv1.TagTarget{localTarget(l.t1)}, Add: []string{"chill"}}); e != nil {
		t.Fatal(e)
	}
	sum, e := tg.TagSummary(ctx, auth.Principal{UserID: "ben"}, "", &kookboxv1.TagSummary{Targets: []*kookboxv1.TagTarget{album}})
	if e != nil || sum.GetTracks() != 3 || len(sum.GetTags()) != 1 || sum.GetTags()[0].GetTracks() != 1 {
		t.Fatalf("summary %v %v", sum, e)
	}
	lib := local.New(l.st, "")
	s := &sourceSearcher{lib: lib, cat: newCatalog(l.st, discard(), lib, nil, nil), users: l.st, cache: newSearchCache()}
	res, e := s.Search(ctx, auth.Principal{UserID: "ben"}, "", &kookboxv1.Search{Merged: true, Tag: "chill"})
	if e != nil || len(res.GetGroups()) != 1 || len(res.GetGroups()[0].GetTracks()) != 1 {
		t.Fatalf("tag search %v %v", res, e)
	}
	if got := res.GetGroups()[0].GetTracks()[0].GetTags(); len(got) != 1 || got[0] != "chill" {
		t.Fatalf("track tags %v", got)
	}
	if _, e := s.Search(ctx, auth.Principal{UserID: "ben"}, "", &kookboxv1.Search{Tag: "Not A Slug"}); e.GetCode() != kookboxv1.ErrorCode_ERROR_CODE_INVALID {
		t.Fatalf("bad tag: %v", e)
	}
	br, e := s.Browse(ctx, auth.Principal{UserID: "ben"}, "", &kookboxv1.Browse{Tag: "chill",
		Node: &kookboxv1.BrowseNode{Kind: kookboxv1.BrowseKind_BROWSE_KIND_ALBUM, Id: strconv.FormatInt(l.album, 10)}})
	if e != nil || len(br.GetTracks()) != 1 || br.GetTracks()[0].GetTags()[0] != "chill" {
		t.Fatalf("tag browse %v %v", br, e)
	}
}
