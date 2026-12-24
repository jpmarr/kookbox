package main

import (
	"log/slog"
	"net/netip"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/store"
)

func TestStreamURL(t *testing.T) {
	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = st.Close() }()
	row, err := st.EnsureRoom(t.Context(), "main", "Main")
	if err != nil {
		t.Fatal(err)
	}
	authn, err := auth.New(t.Context(), auth.Config{Store: st, Logger: discard()})
	if err != nil {
		t.Fatal(err)
	}
	if (options{}).streamURL(authn) != nil {
		t.Error("a stream address without a LAN address")
	}
	lan := func(ip string, ok bool) func() (netip.Addr, bool) {
		return func() (netip.Addr, bool) { return netip.MustParseAddr(ip), ok }
	}
	path := "/rooms/main/stream.mp3?k=" + authn.SinkKey(row.ID) + "&level=full"
	for want, o := range map[string]options{
		"http://192.168.1.20:9090" + path: {port: "9090", lanIP: lan("192.168.1.20", true)},
		"http://10.0.0.9:8081" + path:     {port: "9090", lanIP: lan("192.168.1.20", true), lanURL: "http://10.0.0.9:8081"},
	} {
		if got, err := o.streamURL(authn)(t.Context(), "main"); err != nil || got != want {
			t.Errorf("stream URL %q, %v; want %q", got, err, want)
		}
	}
	if got, err := (options{lanIP: lan("127.0.0.1", false)}).streamURL(authn)(t.Context(), "main"); err == nil {
		t.Errorf("stream URL %q on loopback only", got)
	}
}

func TestJoin(t *testing.T) {
	ip := netip.MustParseAddr("192.168.1.20")
	found := func() (netip.Addr, bool) { return ip, true }
	none := func() (netip.Addr, bool) { return netip.Addr{}, false }
	local := "http://localhost:8080"
	for _, c := range []struct {
		name string
		o    options
		want string
	}{
		{"detected", options{publicURL: local, lanIP: found, port: "8080"}, "http://192.168.1.20:8080"},
		{"none found", options{publicURL: local, lanIP: none, port: "8080"}, local},
		{"explicit wins", options{publicURL: local, joinURL: "https://box.example.ts.net", lanIP: found, port: "8080"}, "https://box.example.ts.net"},
		{"reachable public URL wins", options{publicURL: "http://10.0.0.5:8080", lanIP: found, port: "8080"}, "http://10.0.0.5:8080"},
		{"docker can't see the LAN", options{publicURL: local, port: "8080"}, local},
		{"https name ready", options{publicURL: local, lanIP: found, port: "8080", httpsJoin: func() string { return "https://abc.kookbox.direct:8443" }}, "https://abc.kookbox.direct:8443"},
		{"https name not ready", options{publicURL: local, lanIP: found, port: "8080", httpsJoin: func() string { return "" }}, "http://192.168.1.20:8080"},
		{"explicit beats https name", options{publicURL: local, joinURL: "https://box.example.ts.net", httpsJoin: func() string { return "https://abc.kookbox.direct:8443" }}, "https://box.example.ts.net"},
	} {
		if got := c.o.join(); got != c.want {
			t.Errorf("%s: join %q, want %q", c.name, got, c.want)
		}
	}
	calls := 0
	o := options{publicURL: local, port: "8080", lanIP: func() (netip.Addr, bool) { calls++; return ip, true }}
	o.join()
	o.join()
	if calls != 2 {
		t.Errorf("looked up %d times, want every call", calls)
	}
}

func TestSavedHTTPSJoin(t *testing.T) {
	found := func() (netip.Addr, bool) { return netip.MustParseAddr("192.168.1.20"), true }
	named := t.TempDir()
	if err := os.WriteFile(filepath.Join(named, "httpsname.json"), []byte(`{"label":"abc","fqdn":"abc.kookbox.direct","secret":"s"}`), 0o600); err != nil {
		t.Fatal(err)
	}
	base := options{publicURL: "http://localhost:8080", lanIP: found, nameLANIP: found, port: "8080", nameService: "https://api.kookbox.direct", httpsAddr: ":8443"}
	for _, c := range []struct {
		name string
		edit func(*options)
		dir  string
		want string
	}{
		{"saved name", func(*options) {}, named, "https://abc.kookbox.direct:8443/join#t=a"},
		{"KOOKBOX_HTTPS_ADDR port", func(o *options) { o.httpsAddr = "0.0.0.0:9443" }, named, "https://abc.kookbox.direct:9443/join#t=a"},
		{"no name yet", func(*options) {}, t.TempDir(), "http://192.168.1.20:8080/join#t=a"},
		{"name service off", func(o *options) { o.nameService = "" }, named, "http://192.168.1.20:8080/join#t=a"},
		{"docker can't see the LAN", func(o *options) { o.nameLANIP = nil }, named, "http://192.168.1.20:8080/join#t=a"},
		{"KOOKBOX_JOIN_URL wins", func(o *options) { o.joinURL = "https://box.example.ts.net" }, named, "https://box.example.ts.net/join#t=a"},
	} {
		o := base
		c.edit(&o)
		savedHTTPSJoin(&o, c.dir)
		if scan, here := ownerLinks(o, "/join#t=a"); scan != c.want || here != "http://localhost:8080/join#t=a" {
			t.Errorf("%s: links %q %q, want %q", c.name, scan, here, c.want)
		}
	}
}

func TestLANAddr(t *testing.T) {
	for addr, want := range map[string]struct {
		port string
		ip   string
		ok   bool
	}{
		"192.168.1.9:9000": {"9000", "192.168.1.9", true},
		"127.0.0.1:8080":   {"8080", "127.0.0.1", false},
		"localhost:8080":   {"8080", "127.0.0.1", false},
	} {
		port, lookup := lanAddr(addr, detectLANIP)
		ip, ok := lookup()
		if port != want.port || ip.String() != want.ip || ok != want.ok {
			t.Errorf("%s: port %q ip %v ok %v", addr, port, ip, ok)
		}
	}
	if port, lookup := lanAddr(":8080", nil); port != "8080" || lookup != nil {
		t.Errorf("port %q", port)
	}
	if ip, ok := detectLANIP(); ok && (!ip.Is4() || !ip.IsPrivate()) {
		t.Errorf("detected %v", ip)
	}
}

func TestHostLANIP(t *testing.T) {
	lookup, err := hostLANIP("192.168.1.20")
	if ip, ok := lookup(); err != nil || !ok || ip.String() != "192.168.1.20" {
		t.Errorf("ip %v ok %v err %v", ip, ok, err)
	}
	for _, bad := range []string{"8.8.8.8", "nope", "fd00::1", "127.0.0.1"} {
		if _, err := hostLANIP(bad); err == nil {
			t.Errorf("%q accepted", bad)
		}
	}
}

func TestLogJoin(t *testing.T) {
	ip := func() (netip.Addr, bool) { return netip.MustParseAddr("192.168.1.20"), true }
	none := func() (netip.Addr, bool) { return netip.Addr{}, false }
	local := "http://localhost:8080"
	t.Setenv("KOOKBOX_INSECURE_COOKIES", "1")
	for _, c := range []struct {
		o    options
		want []string
	}{
		{options{publicURL: local, lanIP: ip, port: "8080"}, []string{"no longer used", "phones on your network open http://192.168.1.20:8080"}},
		{options{publicURL: local, lanIP: none, port: "8080"}, []string{"set KOOKBOX_LAN_IP"}},
		{options{publicURL: local, port: "8080"}, []string{"set KOOKBOX_LAN_IP"}},
		{options{publicURL: local, joinURL: "http://192.168.1.20:8080"}, []string{"open http://192.168.1.20:8080"}},
	} {
		var out strings.Builder
		logJoin(slog.New(slog.NewTextHandler(&out, nil)), c.o)
		for _, want := range c.want {
			if !strings.Contains(out.String(), want) {
				t.Errorf("%+v: log %q lacks %q", c.o, out.String(), want)
			}
		}
	}
}

func TestChooseLANIP(t *testing.T) {
	eth := lanCand{prefix: netip.MustParsePrefix("192.168.1.49/24"), iface: "en7"}
	wifi := lanCand{prefix: netip.MustParsePrefix("192.168.1.20/24"), iface: "en0", wifi: true}
	eth2 := lanCand{prefix: netip.MustParsePrefix("192.168.1.50/24"), iface: "en10"}
	bridge := lanCand{prefix: netip.MustParsePrefix("192.168.64.1/24"), iface: "bridge100"}
	wide := lanCand{prefix: netip.MustParsePrefix("192.168.64.1/16"), iface: "bridge101"}
	for _, c := range []struct {
		name  string
		cands []lanCand
		route string
		want  string
	}{
		{"route via wifi", []lanCand{wifi, eth}, "192.168.1.20", "en7"},
		{"route via ethernet", []lanCand{wifi, eth}, "192.168.1.49", "en7"},
		{"ethernet unplugged", []lanCand{wifi}, "192.168.1.20", "en0"},
		{"two wired, route decides", []lanCand{eth, eth2}, "192.168.1.50", "en10"},
		{"bridge off the LAN", []lanCand{bridge, wifi}, "192.168.1.20", "en0"},
		{"wide bridge overlapping the LAN", []lanCand{wide, wifi}, "192.168.1.20", "en0"},
		{"no route", []lanCand{bridge, wifi}, "", "bridge100"},
		{"route off every interface", []lanCand{wifi, eth}, "10.8.0.2", "en0"},
		{"nothing", nil, "192.168.1.20", ""},
	} {
		route, _ := netip.ParseAddr(c.route)
		got, ok := chooseLANIP(c.cands, route)
		if got.iface != c.want || ok != (c.want != "") {
			t.Errorf("%s: chose %q ok %v, want %q", c.name, got.iface, ok, c.want)
		}
	}
}

func TestWiFiPorts(t *testing.T) {
	got := wifiPorts(`
Hardware Port: AX88179A
Device: en7
Ethernet Address: c8:a3:62:3c:89:c9

Hardware Port: Wi-Fi
Device: en0
Ethernet Address: 60:3e:5f:88:ed:ee

Hardware Port: Thunderbolt 1
Device: en1
Ethernet Address: 36:5e:18:ac:13:00
`)
	if len(got) != 1 || !got["en0"] {
		t.Errorf("wifi ports %v, want en0", got)
	}
}
