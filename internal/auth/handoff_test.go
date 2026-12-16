package auth

import (
	"errors"
	"net/http"
	"strings"
	"sync"
	"sync/atomic"
	"testing"

	"github.com/jpmarr/kookbox/internal/rules"
)

func (f *fixture) handoff(p Principal) string {
	f.t.Helper()
	h, err := f.svc.CreateHandoff(f.t.Context(), p)
	if err != nil {
		f.t.Fatal(err)
	}
	if !h.ExpiresAt.Equal(f.clk.Now().Add(handoffTTL)) {
		f.t.Fatalf("handoff %+v", h)
	}
	_, raw, ok := strings.Cut(h.URL, "/handoff#t=")
	if !ok {
		f.t.Fatalf("handoff url %q", h.URL)
	}
	return raw
}

func TestHandoffSignsInOnce(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	lis, _ := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	if _, err := f.st.DB.ExecContext(t.Context(), `UPDATE users SET avatar = 'mic:green' WHERE id = ?`, lis.UserID); err != nil {
		t.Fatal(err)
	}
	tok := f.handoff(lis)
	pv, err := f.svc.PreviewHandoff(t.Context(), tok)
	if err != nil || pv.Name != "Lee" || pv.Avatar == nil || *pv.Avatar != "mic:green" {
		t.Fatalf("preview %+v %v", pv, err)
	}
	j, err := f.svc.RedeemHandoff(t.Context(), tok, "Tablet", false, nil)
	if err != nil || j.Principal.UserID != lis.UserID || j.Token == "" || j.Principal.DeviceID == lis.DeviceID {
		t.Fatalf("redeem %+v %v", j, err)
	}
	if p, err := f.authenticate(j.Token); err != nil || p.UserID != lis.UserID {
		t.Fatalf("new device %+v %v", p, err)
	}
	if _, err := f.svc.RedeemHandoff(t.Context(), tok, "Again", false, nil); !errors.Is(err, ErrInviteInvalid) {
		t.Errorf("second use: %v", err)
	}
	if _, err := f.svc.PreviewHandoff(t.Context(), tok); !errors.Is(err, ErrInviteInvalid) {
		t.Errorf("preview after use: %v", err)
	}
	kinds := auditKinds(t, f)
	if !strings.Contains(strings.Join(kinds, ","), "handoff_created,handoff_redeemed") {
		t.Errorf("audit %v", kinds)
	}
}

func TestHandoffExpiresAndRetires(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	first := f.handoff(owner)
	second := f.handoff(owner)
	if _, err := f.svc.RedeemHandoff(t.Context(), first, "", false, nil); !errors.Is(err, ErrInviteInvalid) {
		t.Errorf("retired handoff: %v", err)
	}
	f.clk.Add(handoffTTL)
	if _, err := f.svc.PreviewHandoff(t.Context(), second); !errors.Is(err, ErrInviteInvalid) {
		t.Errorf("expired preview: %v", err)
	}
	if _, err := f.svc.RedeemHandoff(t.Context(), second, "", false, nil); !errors.Is(err, ErrInviteInvalid) {
		t.Errorf("expired handoff: %v", err)
	}
}

func TestHandoffFromRevokedDeviceIsConsumed(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	tok := f.handoff(owner)
	if err := f.svc.RevokeDevice(t.Context(), owner, owner.UserID, owner.DeviceID); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.PreviewHandoff(t.Context(), tok); !errors.Is(err, ErrInviteInvalid) {
		t.Errorf("preview from a revoked device: %v", err)
	}
	if _, err := f.svc.RedeemHandoff(t.Context(), tok, "", false, nil); !errors.Is(err, ErrInviteInvalid) {
		t.Errorf("handoff from a revoked device: %v", err)
	}
	var used int
	if err := f.st.DB.QueryRowContext(t.Context(), `SELECT count(*) FROM handoffs WHERE used_at IS NOT NULL`).Scan(&used); err != nil || used != 1 {
		t.Errorf("failed claim not consumed: %d %v", used, err)
	}
}

func TestHandoffRefusedForDevAndDisplay(t *testing.T) {
	f := newFixture(t, func(c *Config) { c.DevAuth = true })
	dev, _, err := f.svc.DevSignIn(t.Context(), "Dee")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.CreateHandoff(t.Context(), dev); !errors.Is(err, ErrForbidden) {
		t.Errorf("dev device handed off: %v", err)
	}
	if _, err := f.svc.CreateHandoff(t.Context(), Principal{UserID: "dev:x", Name: "x"}); !errors.Is(err, ErrForbidden) {
		t.Errorf("dev_name handed off: %v", err)
	}
	owner, _ := f.owner()
	d, cookie := f.display(owner, f.room)
	if _, err := f.svc.CreateHandoff(t.Context(), d); !errors.Is(err, ErrForbidden) {
		t.Errorf("display handed off: %v", err)
	}
	tok := f.handoff(owner)
	if _, err := f.svc.RedeemHandoff(t.Context(), tok, "", true, &d); !errors.Is(err, ErrForbidden) {
		t.Errorf("display redeemed a handoff: %v", err)
	}
	if rec := f.do(http.MethodPost, "/api/me/handoff", cookie, "{}"); rec.Code != http.StatusForbidden {
		t.Errorf("display POST handoff: %d", rec.Code)
	}
}

func TestHandoffReplaceGuard(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	lis, lisCookie := f.join(f.invite(owner, f.room, rules.RoleListener), "Lee")
	tok := f.handoff(owner)
	if _, err := f.svc.RedeemHandoff(t.Context(), tok, "", false, &lis); !errors.Is(err, ErrConflict) {
		t.Fatalf("replaced without consent: %v", err)
	}
	var ended []string
	defer f.svc.OnRevoke(func(r Revocation) { ended = append(ended, r.DeviceID) })()
	j, err := f.svc.RedeemHandoff(t.Context(), tok, "", true, &lis)
	if err != nil || j.Principal.UserID != owner.UserID || j.Token == "" {
		t.Fatalf("replace %+v %v", j, err)
	}
	if _, err := f.authenticate(lisCookie); !errors.Is(err, ErrUnauthenticated) || len(ended) != 1 || ended[0] != lis.DeviceID {
		t.Errorf("replaced session kept: %v %v", err, ended)
	}
	same := f.handoff(owner)
	j, err = f.svc.RedeemHandoff(t.Context(), same, "", false, &owner)
	if err != nil || j.Token != "" || j.Principal.DeviceID != owner.DeviceID {
		t.Fatalf("same user %+v %v", j, err)
	}
	if _, err := f.svc.RedeemHandoff(t.Context(), same, "", false, nil); !errors.Is(err, ErrInviteInvalid) {
		t.Errorf("same-user no-op left the handoff usable: %v", err)
	}
}

func TestHandoffRace(t *testing.T) {
	f := newFixture(t)
	owner, _ := f.owner()
	tok := f.handoff(owner)
	var wins atomic.Int32
	var wg sync.WaitGroup
	for range 8 {
		wg.Go(func() {
			if _, err := f.svc.RedeemHandoff(t.Context(), tok, "", false, nil); err == nil {
				wins.Add(1)
			} else if !errors.Is(err, ErrInviteInvalid) {
				t.Error(err)
			}
		})
	}
	wg.Wait()
	if wins.Load() != 1 {
		t.Errorf("%d redemptions", wins.Load())
	}
}

func TestHandoffOverHTTP(t *testing.T) {
	f := newFixture(t, func(c *Config) { c.PublicURL = "https://kook.example" })
	_, cookie := f.owner()
	rec := f.do(http.MethodPost, "/api/me/handoff", cookie, "{}")
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `"url":"https://kook.example/handoff#t=`) {
		t.Fatalf("create %d %s", rec.Code, rec.Body)
	}
	_, after, _ := strings.Cut(rec.Body.String(), "#t=")
	tok, _, _ := strings.Cut(after, `"`)
	if rec := f.do(http.MethodPost, "/api/handoff/preview", "", `{"token":"`+tok+`"}`); rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `"name":"Olive"`) {
		t.Fatalf("preview %d %s", rec.Code, rec.Body)
	}
	rec = f.do(http.MethodPost, "/api/handoff", "", `{"token":"`+tok+`","label":"Phone","replace":false}`)
	if rec.Code != http.StatusOK || cookieOf(t, rec.Result()) == "" {
		t.Fatalf("redeem %d %s", rec.Code, rec.Body)
	}
	if rec := f.do(http.MethodPost, "/api/handoff", "", `{"token":"`+tok+`"}`); rec.Code != http.StatusGone {
		t.Errorf("second redeem %d", rec.Code)
	}
}
