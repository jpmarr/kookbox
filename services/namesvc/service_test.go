package main

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/aws/aws-lambda-go/events"
)

type fakeStore struct {
	installs map[string]install
	counts   map[string]int
}

func (f *fakeStore) create(_ context.Context, label string, in install) (bool, error) {
	if _, ok := f.installs[label]; ok {
		return false, nil
	}
	f.installs[label] = in
	return true, nil
}

func (f *fakeStore) get(_ context.Context, label string) (install, error) {
	in, ok := f.installs[label]
	if !ok {
		return install{}, errNotFound
	}
	return in, nil
}

func (f *fakeStore) touch(_ context.Context, label, ip string, now time.Time) error {
	in := f.installs[label]
	in.LastSeen = now
	if ip != "" {
		in.IP = ip
	}
	f.installs[label] = in
	return nil
}

func (f *fakeStore) countRegistration(_ context.Context, src string, limit int, _ time.Time) (bool, error) {
	if f.counts[src] >= limit {
		return false, nil
	}
	f.counts[src]++
	return true, nil
}

func (f *fakeStore) unusedSince(_ context.Context, cutoff time.Time) (map[string]install, error) {
	old := map[string]install{}
	for l, in := range f.installs {
		if in.LastSeen.Before(cutoff) {
			old[l] = in
		}
	}
	return old, nil
}

func (f *fakeStore) remove(_ context.Context, label string) error {
	delete(f.installs, label)
	return nil
}

type fakeDNS struct{ records map[string]string }

func (f *fakeDNS) change(_ context.Context, del bool, name, typ, value string) error {
	k := typ + " " + name
	if del {
		if f.records[k] != value {
			return errNotFound
		}
		delete(f.records, k)
		return nil
	}
	f.records[k] = value
	return nil
}

type harness struct {
	t     *testing.T
	store *fakeStore
	dns   *fakeDNS
	now   time.Time
	call  func(context.Context, json.RawMessage) (any, error)
}

func newHarness(t *testing.T) *harness {
	h := &harness{t: t, store: &fakeStore{installs: map[string]install{}, counts: map[string]int{}},
		dns: &fakeDNS{records: map[string]string{}}, now: time.Unix(1_800_000_000, 0)}
	s := &service{zone: "example.test", abuse: "abuse@example.test", store: h.store, dns: h.dns,
		now: func() time.Time { return h.now }}
	h.call = newHandler(s, "origin-secret")
	return h
}

func (h *harness) do(method, path, auth, body, viewer string) events.LambdaFunctionURLResponse {
	h.t.Helper()
	req := events.LambdaFunctionURLRequest{RawPath: path, Body: body,
		Headers: map[string]string{"x-origin-verify": "origin-secret"}}
	req.RequestContext.HTTP.Method = method
	req.RequestContext.HTTP.SourceIP = "130.176.0.1"
	if auth != "" {
		req.Headers["authorization"] = "Bearer " + auth
	}
	if viewer != "" {
		req.Headers["cloudfront-viewer-address"] = viewer
	}
	raw, _ := json.Marshal(req)
	out, err := h.call(context.Background(), raw)
	if err != nil {
		h.t.Fatal(err)
	}
	return out.(events.LambdaFunctionURLResponse)
}

func (h *harness) register(viewer string) (label, auth string) {
	h.t.Helper()
	res := h.do(http.MethodPost, "/v1/register", "", "", viewer)
	if res.StatusCode != http.StatusOK {
		h.t.Fatalf("register: %d %s", res.StatusCode, res.Body)
	}
	var reg struct{ Label, FQDN, Secret string }
	if err := json.Unmarshal([]byte(res.Body), &reg); err != nil {
		h.t.Fatal(err)
	}
	if reg.FQDN != reg.Label+".example.test" || len(reg.Label) != 8 {
		h.t.Fatalf("register returned %+v", reg)
	}
	return reg.Label, reg.Label + ":" + reg.Secret
}

func TestRegisterSetAAndACME(t *testing.T) {
	h := newHarness(t)
	label, auth := h.register("203.0.113.5:4000")

	if res := h.do(http.MethodPut, "/v1/a", auth, `{"ip":"192.168.1.20"}`, ""); res.StatusCode != http.StatusNoContent {
		t.Fatalf("set A: %d %s", res.StatusCode, res.Body)
	}
	if got := h.dns.records["A "+label+".example.test"]; got != "192.168.1.20" {
		t.Errorf("A record = %q", got)
	}
	if h.store.installs[label].IP != "192.168.1.20" {
		t.Errorf("stored ip = %q", h.store.installs[label].IP)
	}

	txt := "TXT _acme-challenge." + label + ".example.test"
	if res := h.do(http.MethodPut, "/v1/acme", auth, `{"value":"tok"}`, ""); res.StatusCode != http.StatusNoContent {
		t.Fatalf("put acme: %d", res.StatusCode)
	}
	if h.dns.records[txt] != `"tok"` {
		t.Errorf("TXT = %q", h.dns.records[txt])
	}
	for range 2 {
		if res := h.do(http.MethodDelete, "/v1/acme", auth, `{"value":"tok"}`, ""); res.StatusCode != http.StatusNoContent {
			t.Fatalf("delete acme: %d", res.StatusCode)
		}
	}
	if _, ok := h.dns.records[txt]; ok {
		t.Error("TXT not deleted")
	}
}

func TestRejectsBadAuthAndValues(t *testing.T) {
	h := newHarness(t)
	label, auth := h.register("")
	secret := strings.TrimPrefix(auth, label+":")
	cases := []struct {
		method, path, auth, body string
		want                     int
	}{
		{http.MethodPut, "/v1/a", label + ":wrong", `{"ip":"192.168.1.20"}`, http.StatusUnauthorized},
		{http.MethodPut, "/v1/a", "other:" + secret, `{"ip":"192.168.1.20"}`, http.StatusUnauthorized},
		{http.MethodPut, "/v1/a", "", `{"ip":"192.168.1.20"}`, http.StatusUnauthorized},
		{http.MethodPut, "/v1/a", auth, `{"ip":"8.8.8.8"}`, http.StatusBadRequest},
		{http.MethodPut, "/v1/a", auth, `{"ip":"127.0.0.1"}`, http.StatusBadRequest},
		{http.MethodPut, "/v1/a", auth, `{"ip":"fd00::1"}`, http.StatusBadRequest},
		{http.MethodPut, "/v1/acme", auth, `{"value":""}`, http.StatusBadRequest},
		{http.MethodPut, "/v1/acme", auth, `{"value":"a\" b"}`, http.StatusBadRequest},
	}
	for _, c := range cases {
		if res := h.do(c.method, c.path, c.auth, c.body, ""); res.StatusCode != c.want {
			t.Errorf("%s %s %q: got %d, want %d", c.path, c.body, c.auth, res.StatusCode, c.want)
		}
	}
	if len(h.dns.records) != 0 {
		t.Errorf("records changed: %v", h.dns.records)
	}
}

func TestRegistrationRateLimitPerViewer(t *testing.T) {
	h := newHarness(t)
	for range regsPerIPPerDay {
		h.register("203.0.113.5:4000")
	}
	if res := h.do(http.MethodPost, "/v1/register", "", "", "203.0.113.5:4001"); res.StatusCode != http.StatusTooManyRequests {
		t.Errorf("over the limit: got %d", res.StatusCode)
	}
	h.register("203.0.113.6:4000")

	for i := range regsPerIPPerDay {
		h.register(fmt.Sprintf("2001:db8:1:2::%x:443", i+1))
	}
	if res := h.do(http.MethodPost, "/v1/register", "", "", "2001:db8:1:2:ffff::1:443"); res.StatusCode != http.StatusTooManyRequests {
		t.Errorf("same IPv6 /64 over the limit: got %d", res.StatusCode)
	}
}

func TestSweepRemovesUnusedNames(t *testing.T) {
	h := newHarness(t)
	stale, staleAuth := h.register("")
	h.do(http.MethodPut, "/v1/a", staleAuth, `{"ip":"10.0.0.2"}`, "")
	never, _ := h.register("")
	h.now = h.now.Add(60 * 24 * time.Hour)
	live, liveAuth := h.register("")
	h.do(http.MethodPut, "/v1/a", liveAuth, `{"ip":"10.0.0.3"}`, "")
	h.now = h.now.Add(31 * 24 * time.Hour)

	if _, err := h.call(context.Background(), json.RawMessage(`{"sweep":true}`)); err != nil {
		t.Fatal(err)
	}
	for _, l := range []string{stale, never} {
		if _, ok := h.store.installs[l]; ok {
			t.Errorf("%s not removed", l)
		}
	}
	if _, ok := h.dns.records["A "+stale+".example.test"]; ok {
		t.Error("stale A record not deleted")
	}
	if _, ok := h.store.installs[live]; !ok || h.dns.records["A "+live+".example.test"] != "10.0.0.3" {
		t.Error("live name removed")
	}
}

func TestRequiresOriginSecretAndServesAbout(t *testing.T) {
	h := newHarness(t)
	req := events.LambdaFunctionURLRequest{RawPath: "/v1/register"}
	req.RequestContext.HTTP.Method = http.MethodPost
	raw, _ := json.Marshal(req)
	out, err := h.call(context.Background(), raw)
	if err != nil || out.(events.LambdaFunctionURLResponse).StatusCode != http.StatusForbidden {
		t.Errorf("without origin secret: %v %v", out, err)
	}
	if len(h.store.installs) != 0 {
		t.Error("registered without origin secret")
	}

	res := h.do(http.MethodGet, "/", "", "", "")
	if res.StatusCode != http.StatusOK || !strings.Contains(res.Body, "abuse@example.test") || !strings.Contains(res.Body, "publishes in DNS") {
		t.Errorf("about: %d %q", res.StatusCode, res.Body)
	}
}
