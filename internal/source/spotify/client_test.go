package spotify

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
)

func TestNoClientIDMeansNotConfigured(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	fx.a.cfg.ClientID = func() string { return "" }
	ctx := context.Background()
	if _, err := fx.a.BeginLink(ctx, "u1", "d1"); !errors.Is(err, ErrNotConfigured) {
		t.Fatalf("BeginLink: %v", err)
	}
	if err := fx.a.CompleteLink(ctx, "s", "c", "u1", "d1"); !errors.Is(err, ErrNotConfigured) {
		t.Fatalf("CompleteLink: %v", err)
	}
	if _, err := fx.a.Devices(ctx); !errors.Is(err, ErrNotConfigured) {
		t.Fatalf("Devices: %v", err)
	}
	if st, _ := fx.a.Status(ctx); st.Configured {
		t.Fatal("status says configured")
	}
	if _, _, err := NewSource(fx.a).Art(ctx, source.ArtRef{Source: ID, ID: "ab67616d0000b2738863bc11d2aa12b54f5aeb36"}); !errors.Is(err, source.ErrNotFound) {
		t.Fatalf("Art: %v", err)
	}
	if isTransient(ErrNotConfigured) {
		t.Fatal("not configured is retried")
	}
}

func TestTokenFromAnotherAppNeedsRelink(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	fx.a.cfg.ClientID = func() string { return "other" }
	ctx := context.Background()
	if st, _ := fx.a.Status(ctx); !st.Linked || !st.RelinkNeeded {
		t.Fatalf("status: %+v", st)
	}
	if _, err := fx.a.Devices(ctx); !errors.Is(err, ErrRelink) {
		t.Fatalf("Devices: %v", err)
	}
	fx.a.cfg.ClientID = func() string { return "client" }
	if st, _ := fx.a.Status(ctx); st.RelinkNeeded {
		t.Fatal("relink needed on the linked app")
	}
}

func TestRefreshBindsALinkFromBeforeClientIDs(t *testing.T) {
	fx := newFixture(t)
	fx.link(t)
	fx.q.acct.LinkedClientID = ""
	*fx.now = fx.now.Add(time.Hour)
	if _, _, err := fx.a.token(context.Background()); err != nil || fx.f.refreshes != 1 {
		t.Fatalf("refresh: %v, refreshes %d", err, fx.f.refreshes)
	}
	if fx.q.acct.LinkedClientID != "client" {
		t.Fatalf("linked client id %q", fx.q.acct.LinkedClientID)
	}
	fx.a.cfg.ClientID = func() string { return "other" }
	if st, _ := fx.a.Status(context.Background()); !st.RelinkNeeded {
		t.Fatal("a token refreshed with another app is still usable")
	}
}
