package room

import (
	"context"
	"errors"
	"testing"
	"testing/synctest"
	"time"

	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/theme"
)

func christmasRoom(t *testing.T, setup func(*memStore)) *pollFixture {
	t.Helper()
	return quotaRoomCfg(t, setup, Config{Upcoming: 3, Packs: theme.BuiltinPacks()})
}

func (f *pollFixture) storedEvent(t *testing.T, id string) StoredEvent {
	t.Helper()
	f.store.mu.Lock()
	defer f.store.mu.Unlock()
	for _, e := range f.store.events {
		if e.ID == id {
			return e
		}
	}
	t.Fatalf("no stored event %s", id)
	return StoredEvent{}
}

func christmasVariant(skin string) theme.PackVariant {
	return theme.BuiltinPacks()[0].Variants[skin]
}

func TestChristmasPackInstallsAndRevertsToTheRoomDefault(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := christmasRoom(t, nil)
		th := f.snapshot(t).GetTheme()
		if th.GetActiveEventId() != "christmas" || token(th, "color.accent") != "#FFFF4058" || token(th, "gel.frost") != 1.0 ||
			len(th.GetFx()) != 1 || th.GetFx()[0] != "snow" {
			t.Fatalf("on Jan 1 %v", th)
		}
		if e := f.storedEvent(t, "christmas"); !e.Enabled || e.Schedule.Yearly == nil {
			t.Fatalf("stored %+v", e)
		}

		after(24 * time.Hour)
		off := f.lastTheme(t)
		want := theme.Resolve(theme.Builtin().Default(), theme.Tokens{}, nil)
		if off.GetActiveEventId() != "" || len(off.GetFx()) != 0 || len(off.GetTokens()) != len(want.GetTokens()) {
			t.Fatalf("on Jan 2 %v", off)
		}
		for k, v := range want.GetTokens() {
			if !proto.Equal(off.GetTokens()[k], v) {
				t.Fatalf("on Jan 2 %s = %v, want %v", k, off.GetTokens()[k], v)
			}
		}
		checkModel(t, f.r, f.sub)
	})
}

func TestChristmasPackKeepsAnOwnersEventAndStaysDeleted(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		own := StoredEvent{ID: "christmas", Name: "Ours", Patch: christmasVariant("minimal").Patch, Fx: christmasVariant("minimal").Fx,
			Schedule: theme.Schedule{Yearly: &theme.Window{Start: theme.MonthDay{Month: time.June, Day: 1}, End: theme.MonthDay{Month: time.June, Day: 2}}}}
		f := christmasRoom(t, func(m *memStore) { m.events = []StoredEvent{own} })
		if e := f.storedEvent(t, "christmas"); e.Name != "Ours" {
			t.Fatalf("pack overwrote the owner's event: %+v", e)
		}
		if th := f.snapshot(t).GetTheme(); th.GetActiveEventId() != "" {
			t.Fatalf("theme %v", th)
		}
		if e := f.storedEvent(t, "christmas"); !packVariantIs(e, christmasVariant("minimal")) {
			t.Fatalf("an owner's event matching a variant followed the skin: %s", e.Patch)
		}
		if err := f.r.cfg.Store.InstallPack(context.Background(), 1, StoredEvent{ID: "christmas", Name: "again"}, time.Now()); err != nil {
			t.Fatal(err)
		}
		if _, e := f.r.DeleteRoomEvent(context.Background(), auth.Principal{UserID: "own"}, &kookboxv1.DeleteRoomEvent{Id: "christmas"}); e != nil {
			t.Fatal(e)
		}
		if err := f.r.cfg.Store.InstallPack(context.Background(), 1, StoredEvent{ID: "christmas", Name: "again"}, time.Now()); err != nil {
			t.Fatal(err)
		}
		f.store.mu.Lock()
		n := len(f.store.events)
		f.store.mu.Unlock()
		if n != 0 {
			t.Fatalf("a deleted pack came back")
		}
	})
}

func TestChristmasPackFollowsTheSkinUntilEdited(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f := christmasRoom(t, nil)
		if e := f.setTheme("own", "minimal", `{}`); e != nil {
			t.Fatal(e)
		}
		synctest.Wait()
		th := f.lastTheme(t)
		if e := f.storedEvent(t, "christmas"); !packVariantIs(e, christmasVariant("minimal")) {
			t.Fatalf("stored on minimal %s %v", e.Patch, e.Fx)
		}
		if th.GetActiveEventId() != "christmas" || token(th, "color.accent") != "#FF1B6B35" || token(th, "color.background") != "#FFF6F4EF" || len(th.GetFx()) != 0 {
			t.Fatalf("minimal %v", th)
		}
		if e := f.setTheme("own", "neo-gel", `{}`); e != nil {
			t.Fatal(e)
		}
		synctest.Wait()
		if th := f.lastTheme(t); token(th, "gel.frost") != 1.0 || len(th.GetFx()) != 1 {
			t.Fatalf("back on neo-gel %v", th)
		}

		f.store.mu.Lock()
		f.store.themeErr = errors.New("disk full")
		f.store.mu.Unlock()
		if e := f.setTheme("own", "minimal", `{}`); e == nil {
			t.Fatal("a failed save succeeded")
		}
		if e := f.storedEvent(t, "christmas"); !packVariantIs(e, christmasVariant("neo-gel")) {
			t.Fatalf("a failed theme save moved the pack: %s", e.Patch)
		}
		f.store.mu.Lock()
		f.store.themeErr = nil
		f.store.mu.Unlock()

		ev := f.storedEvent(t, "christmas")
		f.mustPutEvent(t, &kookboxv1.RoomEvent{Id: "christmas", Name: "Christmas", Priority: 10, Enabled: true,
			PatchJson: `{"color.accent":"#112233"}`, Fx: []string{"snow"}, SeasonTags: ev.SeasonTags, SeasonShare: uint32(ev.SeasonShare),
			Schedule: yearly(12, 1, 1, 1)})
		if e := f.setTheme("own", "minimal", `{}`); e != nil {
			t.Fatal(e)
		}
		synctest.Wait()
		if e := f.storedEvent(t, "christmas"); string(e.Patch) != `{"color.accent":"#112233"}` {
			t.Fatalf("an edited pack event was replaced: %s", e.Patch)
		}
		checkModel(t, f.r, f.sub)
	})
}
