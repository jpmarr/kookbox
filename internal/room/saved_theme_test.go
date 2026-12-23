package room

import (
	"context"
	"errors"
	"slices"
	"strings"
	"testing"
	"testing/synctest"

	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
)

func (f *pollFixture) saveTheme(user, name, skin, tokens string) *kookboxv1.Error {
	_, e := f.r.SaveTheme(context.Background(), auth.Principal{UserID: user},
		&kookboxv1.SaveTheme{Theme: &kookboxv1.SavedTheme{Name: name, SkinId: skin, TokensJson: tokens}})
	return e
}

func (f *pollFixture) renameTheme(user, from, to string) *kookboxv1.Error {
	_, e := f.r.RenameSavedTheme(context.Background(), auth.Principal{UserID: user}, &kookboxv1.RenameSavedTheme{From: from, To: to})
	return e
}

func (f *pollFixture) deleteTheme(user, name string) *kookboxv1.Error {
	_, e := f.r.DeleteSavedTheme(context.Background(), auth.Principal{UserID: user}, &kookboxv1.DeleteSavedTheme{Name: name})
	return e
}

func (f *pollFixture) savedThemes(t *testing.T) []string {
	t.Helper()
	res, e := f.r.ListSavedThemes(context.Background(), auth.Principal{UserID: "own"}, &kookboxv1.ListSavedThemes{})
	if e != nil {
		t.Fatal(e)
	}
	out := []string{}
	for _, th := range res.GetThemes() {
		out = append(out, th.GetName()+"|"+th.GetSkinId()+"|"+th.GetTokensJson())
	}
	return out
}

func (f *pollFixture) wantSaved(t *testing.T, want ...string) {
	t.Helper()
	if got := f.savedThemes(t); !slices.Equal(got, want) {
		t.Fatalf("saved themes %q, want %q", got, want)
	}
}

func TestSavedThemes(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		if e := f.saveTheme("own", " Cosy ", "minimal", `{"color.accent":"#b3261e"}`); e != nil {
			t.Fatal(e)
		}
		if e := f.saveTheme("own", "Plain", "", ""); e != nil {
			t.Fatal(e)
		}
		f.wantSaved(t, `Cosy|minimal|{"color.accent":"#FFB3261E"}`, "Plain|neo-gel|{}")

		if e := f.saveTheme("own", "cosy", "minimal", `{"rule.width":2}`); e != nil {
			t.Fatal(e)
		}
		if e := f.renameTheme("own", "Plain", "COSY"); code(e) != kookboxv1.ErrorCode_ERROR_CODE_CONFLICT {
			t.Fatalf("rename onto another theme: %v", e)
		}
		if e := f.renameTheme("own", "gone", "New"); code(e) != invalid {
			t.Fatalf("rename of a missing theme: %v", e)
		}
		if e := f.renameTheme("own", "cosy", "Cosy"); e != nil {
			t.Fatal(e)
		}
		f.wantSaved(t, `Cosy|minimal|{"rule.width":2}`, "Plain|neo-gel|{}")

		if e := f.setTheme("own", "minimal", `{"rule.width":2}`); e != nil {
			t.Fatal(e)
		}
		before := f.snapshot(t).GetTheme()
		if e := f.renameTheme("own", "Cosy", "Snug"); e != nil {
			t.Fatal(e)
		}
		for range 2 {
			if e := f.deleteTheme("own", "Snug"); e != nil {
				t.Fatal(e)
			}
		}
		f.wantSaved(t, "Plain|neo-gel|{}")
		if got := f.snapshot(t).GetTheme(); !proto.Equal(got, before) {
			t.Fatalf("the room's theme changed to %v", got)
		}
	})
}

func TestSavedThemesRejected(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		_, listed := f.r.ListSavedThemes(context.Background(), auth.Principal{UserID: "amy"}, &kookboxv1.ListSavedThemes{})
		for what, e := range map[string]*kookboxv1.Error{
			"list": listed, "save": f.saveTheme("amy", "A", "", ""),
			"rename": f.renameTheme("amy", "A", "B"), "delete": f.deleteTheme("amy", "A"),
		} {
			if code(e) != denied {
				t.Errorf("listener %s: %v", what, e)
			}
		}
		for what, e := range map[string]*kookboxv1.Error{
			"blank name":    f.saveTheme("own", "  ", "", ""),
			"long name":     f.saveTheme("own", strings.Repeat("é", 41), "", ""),
			"unknown skin":  f.saveTheme("own", "A", "plaid", ""),
			"unknown token": f.saveTheme("own", "A", "", `{"nope":1}`),
			"blank rename":  f.renameTheme("own", "A", " "),
		} {
			if code(e) != invalid {
				t.Errorf("%s: %v", what, e)
			}
		}
		if e := f.saveTheme("own", strings.Repeat("é", 40), "", ""); e != nil {
			t.Errorf("40-character name: %v", e)
		}
		f.r.do(func() { f.r.bans[BanTarget{UserID: "own"}] = Ban{} })
		if e := f.deleteTheme("own", "A"); code(e) != kookboxv1.ErrorCode_ERROR_CODE_BANNED {
			t.Errorf("banned manager: %v", e)
		}
		f.r.do(func() { delete(f.r.bans, BanTarget{UserID: "own"}) })
		f.store.mu.Lock()
		f.store.themeErr = errors.New("disk full")
		f.store.mu.Unlock()
		if e := f.saveTheme("own", "A", "", ""); code(e) != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
			t.Errorf("failed save: %v", e)
		}
	})
}

func TestSavedThemesListLeniently(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, func(m *memStore) {
			m.savedThemes = []SavedTheme{
				{Name: "Old", Skin: "minimal", Tokens: []byte(`{"rule.width":2,"gone.token":1}`)},
				{Name: "Retired", Skin: "retired", Tokens: []byte(`{}`)},
			}
		})
		f.wantSaved(t, `Old|minimal|{"rule.width":2}`)
	})
}

func TestSQLSavedThemes(t *testing.T) {
	s := NewSQLStore(openStore(t))
	ctx := context.Background()
	for _, th := range []SavedTheme{
		{"plain", "neo-gel", []byte(`{}`)}, {"Cosy", "neo-gel", []byte(`{}`)}, {"COSY", "minimal", []byte(`{"rule.width":2}`)},
	} {
		if err := s.SaveTheme(ctx, th); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := s.RenameSavedTheme(ctx, "plain", "cosy"); !errors.Is(err, ErrThemeNameTaken) {
		t.Fatalf("rename onto another theme: %v", err)
	}
	if ok, err := s.RenameSavedTheme(ctx, "gone", "new"); ok || err != nil {
		t.Fatalf("rename of a missing theme: %v %v", ok, err)
	}
	if ok, err := s.RenameSavedTheme(ctx, "COSY", "Cosy"); !ok || err != nil {
		t.Fatalf("case-only rename: %v %v", ok, err)
	}
	got, err := s.SavedThemes(ctx)
	if err != nil || len(got) != 2 || got[0].Name != "Cosy" || got[0].Skin != "minimal" || string(got[0].Tokens) != `{"rule.width":2}` || got[1].Name != "plain" {
		t.Fatalf("saved themes %+v %v", got, err)
	}
	if err := s.DeleteSavedTheme(ctx, "cosy"); err != nil {
		t.Fatal(err)
	}
	if got, err := s.SavedThemes(ctx); err != nil || len(got) != 1 {
		t.Fatalf("after deleting: %+v %v", got, err)
	}
}
