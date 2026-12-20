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

func (f *fakeStore) count(_ context.Context, src string, limit int, _ time.Time) (bool, error) {
	if f.counts[src] >= limit {
		return false, nil
	}
	f.counts[src]++
	return true, nil
}

func (f *fakeStore) all(context.Context) (map[string]install, error) {
	all := map[string]install{}
	for l, in := range f.installs {
		all[l] = in
	}
	return all, nil
}

func (f *fakeStore) remove(_ context.Context, label string) error {
	delete(f.installs, label)
	return nil
}

type fakeDNS struct {
	records map[string]string
	changes int
}

func (f *fakeDNS) list(context.Context) ([]record, error) {
	var recs []record
	for k, v := range f.records {
		typ, name, _ := strings.Cut(k, " ")
		recs = append(recs, record{name: name, typ: typ, value: v})
	}
	return recs, nil
}

func (f *fakeDNS) change(_ context.Context, del bool, name, typ, value string) error {
	f.changes++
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
	h.call = newHandler(s)
	return h
}

func (h *harness) do(method, path, auth, body, viewer string) events.LambdaFunctionURLResponse {
	h.t.Helper()
	path, query, _ := strings.Cut(path, "?")
	req := events.LambdaFunctionURLRequest{RawPath: path, RawQueryString: query, Body: body, Headers: map[string]string{}}
	req.RequestContext.HTTP.Method = method
	req.RequestContext.HTTP.SourceIP = "130.176.0.1"
	if auth != "" {
		req.Headers["kookbox-name-auth"] = auth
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

const token = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJ0123-_x"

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

	h.now = h.now.Add(time.Hour)
	changes := h.dns.changes
	if res := h.do(http.MethodPut, "/v1/a", auth, `{"ip":"192.168.1.20"}`, ""); res.StatusCode != http.StatusNoContent {
		t.Fatalf("same A: %d %s", res.StatusCode, res.Body)
	}
	if h.dns.changes != changes || !h.store.installs[label].LastSeen.Equal(h.now) {
		t.Errorf("same A: %d DNS changes, lastSeen %v", h.dns.changes-changes, h.store.installs[label].LastSeen)
	}

	txt := "TXT _acme-challenge." + label + ".example.test"
	if res := h.do(http.MethodPut, "/v1/acme", auth, `{"value":"`+token+`"}`, ""); res.StatusCode != http.StatusNoContent {
		t.Fatalf("put acme: %d", res.StatusCode)
	}
	if h.dns.records[txt] != `"`+token+`"` {
		t.Errorf("TXT = %q", h.dns.records[txt])
	}
	for range 2 {
		if res := h.do(http.MethodDelete, "/v1/acme?value="+token, auth, "", ""); res.StatusCode != http.StatusNoContent {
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
		{http.MethodPut, "/v1/acme", auth, `{"value":"tok"}`, http.StatusBadRequest},
		{http.MethodPut, "/v1/acme", auth, `{"value":"` + token[1:] + `"}`, http.StatusBadRequest},
		{http.MethodPut, "/v1/acme", auth, `{"value":"` + token + `x"}`, http.StatusBadRequest},
		{http.MethodPut, "/v1/acme", auth, `{"value":"` + token[1:] + `+"}`, http.StatusBadRequest},
		{http.MethodPut, "/v1/acme", auth, `{"value":"` + token[1:] + `/"}`, http.StatusBadRequest},
		{http.MethodDelete, "/v1/acme", auth, `{"value":"` + token + `"}`, http.StatusBadRequest},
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

func TestRegistrationRateLimits(t *testing.T) {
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
	if res := h.do(http.MethodPost, "/v1/register", "", "", "2001:db8:1:ff::1:443"); res.StatusCode != http.StatusTooManyRequests {
		t.Errorf("same IPv6 /56 over the limit: got %d", res.StatusCode)
	}
	h.register("2001:db8:1:100::1:443")

	for i := len(h.store.installs); i < regsPerDay; i++ {
		h.register(fmt.Sprintf("198.51.100.%d:4000", i))
	}
	if res := h.do(http.MethodPost, "/v1/register", "", "", "192.0.2.1:4000"); res.StatusCode != http.StatusTooManyRequests {
		t.Errorf("over the global limit: got %d", res.StatusCode)
	}
}

func TestWriteRateLimitPerName(t *testing.T) {
	h := newHarness(t)
	_, auth := h.register("")
	_, other := h.register("")
	for i := range writesPerNamePerDay {
		if res := h.do(http.MethodPut, "/v1/a", auth, `{"ip":"10.0.0.2"}`, ""); res.StatusCode != http.StatusNoContent {
			t.Fatalf("write %d: %d", i, res.StatusCode)
		}
	}
	if res := h.do(http.MethodPut, "/v1/a", auth, `{"ip":"10.0.0.2"}`, ""); res.StatusCode != http.StatusTooManyRequests {
		t.Errorf("over the limit: got %d", res.StatusCode)
	}
	if res := h.do(http.MethodPut, "/v1/a", other, `{"ip":"10.0.0.2"}`, ""); res.StatusCode != http.StatusNoContent {
		t.Errorf("another name: got %d", res.StatusCode)
	}
}

func TestSweepCleansTheZone(t *testing.T) {
	h := newHarness(t)
	stale, staleAuth := h.register("")
	h.do(http.MethodPut, "/v1/a", staleAuth, `{"ip":"10.0.0.2"}`, "")
	never, _ := h.register("")
	h.dns.records["A abcdefgh.example.test"] = "10.0.0.9"
	h.dns.records["A api.example.test"] = "10.0.0.8"
	h.dns.records["A calendar.example.test"] = "203.0.113.9"
	h.dns.records["TXT example.test"] = `"keep"`
	h.now = h.now.Add(60 * 24 * time.Hour)
	live, liveAuth := h.register("")
	h.do(http.MethodPut, "/v1/a", liveAuth, `{"ip":"10.0.0.3"}`, "")
	h.do(http.MethodPut, "/v1/acme", liveAuth, `{"value":"`+token+`"}`, "")
	fresh, freshAuth := h.register("")
	h.now = h.now.Add(31 * 24 * time.Hour)
	h.do(http.MethodPut, "/v1/acme", freshAuth, `{"value":"`+token+`"}`, "")
	h.now = h.now.Add(time.Minute)

	if _, err := h.call(context.Background(), json.RawMessage(`{"sweep":true}`)); err != nil {
		t.Fatal(err)
	}
	for _, l := range []string{stale, never} {
		if _, ok := h.store.installs[l]; ok {
			t.Errorf("%s not removed", l)
		}
	}
	want := map[string]string{
		"A " + live + ".example.test":                    "10.0.0.3",
		"TXT _acme-challenge." + fresh + ".example.test": `"` + token + `"`,
		"A api.example.test":                             "10.0.0.8",
		"A calendar.example.test":                        "203.0.113.9",
		"TXT example.test":                               `"keep"`,
	}
	if fmt.Sprint(h.dns.records) != fmt.Sprint(want) {
		t.Errorf("records after sweep:\n got %v\nwant %v", h.dns.records, want)
	}
	if _, ok := h.store.installs[live]; !ok {
		t.Error("live name removed")
	}
}

func TestServesAbout(t *testing.T) {
	h := newHarness(t)
	res := h.do(http.MethodGet, "/", "", "", "")
	if res.StatusCode != http.StatusOK || !strings.Contains(res.Body, "abuse@example.test") || !strings.Contains(res.Body, "publishes in DNS") {
		t.Errorf("about: %d %q", res.StatusCode, res.Body)
	}
}
