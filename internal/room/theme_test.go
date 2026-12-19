package room

import (
	"context"
	"errors"
	"strings"
	"testing"
	"testing/synctest"

	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
)

func (f *pollFixture) setTheme(user, skin, tokens string) *kookboxv1.Error {
	_, e := f.r.UpdateRoomTheme(context.Background(), auth.Principal{UserID: user}, &kookboxv1.UpdateRoomTheme{SkinId: skin, TokensJson: tokens})
	return e
}

func (f *pollFixture) themeEvents() []*kookboxv1.ResolvedTheme {
	f.sub.mu.Lock()
	defer f.sub.mu.Unlock()
	var out []*kookboxv1.ResolvedTheme
	for _, ev := range f.sub.events {
		if th := ev.GetThemeChanged(); th != nil {
			out = append(out, th.GetTheme())
		}
	}
	return out
}

func token(th *kookboxv1.ResolvedTheme, key string) any {
	switch v := th.GetTokens()[key].GetValue().(type) {
	case *kookboxv1.TokenValue_Color:
		return v.Color
	case *kookboxv1.TokenValue_Number:
		return v.Number
	case *kookboxv1.TokenValue_Choice:
		return v.Choice
	case *kookboxv1.TokenValue_Flag:
		return v.Flag
	}
	return nil
}

func TestThemeDefaultsInTheSnapshot(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		th := f.snapshot(t).GetTheme()
		if th.GetSkinId() != "neo-gel" || th.GetActiveEventId() != "" || len(th.GetFx()) != 0 {
			t.Fatalf("default theme %v", th)
		}
		if token(th, "color.accent") == nil || token(th, "radius.tile") == nil {
			t.Fatalf("default tokens missing: %v", th.GetTokens())
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestUpdateRoomTheme(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		if e := f.setTheme("amy", "", `{"color.accent":"#ff0000"}`); code(e) != denied {
			t.Fatalf("listener: %v", e)
		}
		e := f.setTheme("own", "", `{"color.accent":"red","radius.tile":99,"nope":1}`)
		if code(e) != invalid || strings.Count(e.GetDetail(), "\n") != 2 || !strings.Contains(e.GetDetail(), "nope: unknown token") {
			t.Fatalf("invalid theme: %v", e)
		}
		if e := f.setTheme("own", "plaid", `{}`); code(e) != invalid {
			t.Fatalf("unknown skin: %v", e)
		}
		if e := f.setTheme("own", "", `{"color.accent":"#ff0000"}`); code(e) != invalid ||
			!strings.Contains(e.GetDetail(), "Accent highlights is 3.71:1, needs 4.5") {
			t.Fatalf("accent text below 4.5:1: %v", e)
		}
		if n := len(f.themeEvents()); n != 0 || f.store.themeSaves != 0 {
			t.Fatalf("%d events, %d saves after rejected updates", n, f.store.themeSaves)
		}

		if e := f.setTheme("own", "", `{"color.accent":"#ff6666"}`); e != nil {
			t.Fatal(e)
		}
		evs := f.themeEvents()
		if len(evs) != 1 || token(evs[0], "color.accent") != "#FFFF6666" || evs[0].GetSkinId() != "neo-gel" {
			t.Fatalf("theme events %v", evs)
		}
		if f.store.themeSkin != "neo-gel" || string(f.store.themeTokens) != `{"color.accent":"#FFFF6666"}` {
			t.Fatalf("stored %s %s", f.store.themeSkin, f.store.themeTokens)
		}

		if e := f.setTheme("own", "neo-gel", `{"color.accent":"#FF6666"}`); e != nil {
			t.Fatal(e)
		}
		if n := len(f.themeEvents()); n != 1 {
			t.Fatalf("an identical theme sent %d events", n)
		}

		if e := f.setTheme("own", "minimal", `{"rule.width":2}`); e != nil {
			t.Fatal(e)
		}
		if e := f.setTheme("own", "minimal", `{"rule.width":3}`); e != nil {
			t.Fatal(e)
		}
		evs = f.themeEvents()
		if len(evs) != 3 || evs[1].GetSkinId() != "minimal" || token(evs[2], "rule.width") != 3.0 {
			t.Fatalf("theme events %v", evs)
		}
		checkModel(t, f.r, f.sub)

		late := &subscriber{}
		join(t, f.r, late, "", 0)
		late.mu.Lock()
		got := late.events[0].GetSnapshot().GetTheme()
		late.mu.Unlock()
		if !proto.Equal(got, evs[2]) {
			t.Fatalf("snapshot theme %v, want %v", got, evs[2])
		}
	})
}

func TestThemeReplaysOnResume(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		st := stateOf(t, f.r)
		old := f.snapshot(t).GetTheme()
		if e := f.setTheme("own", "minimal", `{}`); e != nil {
			t.Fatal(e)
		}
		f.r.SetVolume(context.Background(), auth.Principal{UserID: "own"}, &kookboxv1.SetVolume{Volume: 20})
		back := &subscriber{budget: 100, nowID: f.sub.nowID, lastSeq: st.seq, theme: old}
		back.queue = append(back.queue, f.sub.queue...)
		join(t, f.r, back, st.epoch, st.seq)
		if !back.result.GetResumed() {
			t.Fatal("not resumed")
		}
		if back.theme.GetSkinId() != "minimal" {
			t.Fatalf("resumed theme %v", back.theme)
		}
	})
}

func TestThemeSaveFailure(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		f.store.mu.Lock()
		f.store.themeErr = errors.New("disk full")
		f.store.mu.Unlock()
		if e := f.setTheme("own", "minimal", `{}`); code(e) != kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE {
			t.Fatalf("failed save: %v", e)
		}
		if n := len(f.themeEvents()); n != 0 {
			t.Fatalf("%d events after a failed save", n)
		}
		checkModel(t, f.r, f.sub)
		if f.snapshot(t).GetTheme().GetSkinId() != "neo-gel" {
			t.Fatal("theme changed although the save failed")
		}
	})
}

func TestStoredThemeLoadsLeniently(t *testing.T) {
	cases := map[string]struct {
		skin, tokens, wantSkin string
		want                   map[string]any
	}{
		"stale key dropped": {"minimal", `{"rule.width":2,"gone.token":1,"color.accent":"#00FF00"}`, "minimal",
			map[string]any{"rule.width": 2.0, "color.accent": "#FF00FF00"}},
		"unknown skin": {"retired", `{"color.accent":"#00FF00","rule.width":2}`, "neo-gel",
			map[string]any{"color.accent": "#FF00FF00"}},
	}
	for name, tc := range cases {
		t.Run(name, func(t *testing.T) {
			synctest.Test(t, func(t *testing.T) {
				f := quotaRoom(t, func(m *memStore) {
					m.themeSkin, m.themeTokens, m.themeSet = tc.skin, []byte(tc.tokens), true
				})
				th := f.snapshot(t).GetTheme()
				if th.GetSkinId() != tc.wantSkin {
					t.Fatalf("skin %s, want %s", th.GetSkinId(), tc.wantSkin)
				}
				for k, v := range tc.want {
					if got := token(th, k); got != v {
						t.Errorf("%s = %v, want %v", k, got, v)
					}
				}
				if _, ok := th.GetTokens()["gone.token"]; ok {
					t.Error("stale token kept")
				}
			})
		})
	}
}

func TestThemeSurvivesRestore(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := quotaRoom(t, nil)
		if e := f.setTheme("own", "minimal", `{"rule.width":2}`); e != nil {
			t.Fatal(e)
		}
		before := f.snapshot(t).GetTheme()
		f.r.do(func() {
			if err := f.r.restore(context.Background()); err != nil {
				t.Error(err)
			}
		})
		if got := f.snapshot(t).GetTheme(); !proto.Equal(got, before) {
			t.Fatalf("theme after restore %v, want %v", got, before)
		}
		checkModel(t, f.r, f.sub)
	})
}
