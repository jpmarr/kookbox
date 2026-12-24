package main

import (
	"cmp"
	"context"
	"crypto/tls"
	"errors"
	"fmt"
	"log/slog"
	"net"
	"net/netip"
	"net/url"
	"os"
	"os/exec"
	"runtime"
	"strings"
	"sync"

	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/httpsname"
)

func (o options) join() string {
	if o.joinURL != "" {
		return o.joinURL
	}
	if o.httpsJoin != nil {
		if u := o.httpsJoin(); u != "" {
			return u
		}
	}
	if !isLocalhost(o.publicURL) || o.lanIP == nil {
		return o.publicURL
	}
	ip, ok := o.lanIP()
	if !ok {
		return o.publicURL
	}
	return "http://" + net.JoinHostPort(ip.String(), o.port)
}

// streamURL is nil when there is no way to know an address that speakers can reach.
func (o options) streamURL(authn *auth.Service) streamURL {
	if o.lanURL == "" && o.lanIP == nil {
		return nil
	}
	return func(ctx context.Context, slug string) (string, error) {
		base := o.lanURL
		if base == "" {
			ip, ok := o.lanIP()
			if !ok {
				return "", errors.New("no LAN address for speakers to reach; set KOOKBOX_LAN_URL")
			}
			base = "http://" + net.JoinHostPort(ip.String(), o.port)
		}
		id, err := authn.RoomID(ctx, slug)
		if err != nil {
			return "", err
		}
		return base + "/rooms/" + url.PathEscape(slug) + "/stream.mp3?k=" + authn.SinkKey(id) + "&level=full", nil
	}
}

// hostLANIP returns nil inside Docker, which only sees the container's address.
func hostLANIP(env string) (func() (netip.Addr, bool), error) {
	if env != "" {
		ip, err := netip.ParseAddr(env)
		if err != nil || !ip.Is4() || !ip.IsPrivate() {
			return nil, fmt.Errorf("KOOKBOX_LAN_IP: want this computer's private IPv4 address, got %q", env)
		}
		return func() (netip.Addr, bool) { return ip, true }, nil
	}
	if _, err := os.Stat("/.dockerenv"); err == nil {
		return nil, nil
	}
	return detectLANIP, nil
}

func lanAddr(addr string, auto func() (netip.Addr, bool)) (port string, lookup func() (netip.Addr, bool)) {
	host, port, _ := net.SplitHostPort(addr)
	port = cmp.Or(port, "8080")
	if strings.EqualFold(host, "localhost") {
		host = "127.0.0.1"
	}
	if ip, err := netip.ParseAddr(strings.Trim(host, "[]")); err == nil && !ip.IsUnspecified() {
		return port, func() (netip.Addr, bool) { return ip.Unmap(), !ip.IsLoopback() }
	}
	return port, auto
}

type lanCand struct {
	prefix netip.Prefix
	iface  string
	wifi   bool
}

var lastLANIP struct {
	sync.Mutex
	ip netip.Addr
}

func detectLANIP() (netip.Addr, bool) {
	c, ok := chooseLANIP(lanCands(), routeIP())
	if !ok {
		return netip.Addr{}, false
	}
	ip := c.prefix.Addr()
	lastLANIP.Lock()
	changed := ip != lastLANIP.ip
	lastLANIP.ip = ip
	lastLANIP.Unlock()
	if changed {
		link := "wired"
		if c.wifi {
			link = "wifi"
		}
		slog.Default().Info("LAN address "+ip.String(), "ip", ip, "iface", c.iface, "link", link)
	}
	return ip, true
}

func chooseLANIP(cands []lanCand, route netip.Addr) (lanCand, bool) {
	var subnet netip.Prefix
	for _, c := range cands {
		if c.prefix.Addr() == route {
			subnet = c.prefix
		}
	}
	var lan []lanCand
	for _, c := range cands {
		if subnet.IsValid() && subnet.Contains(c.prefix.Addr()) {
			lan = append(lan, c)
		}
	}
	if len(lan) == 0 {
		if len(cands) == 0 {
			return lanCand{}, false
		}
		return cands[0], true
	}
	best := lan[0]
	for _, c := range lan[1:] {
		if c.wifi != best.wifi {
			if !c.wifi {
				best = c
			}
		} else if c.prefix.Addr() == route {
			best = c
		}
	}
	return best, true
}

func routeIP() netip.Addr {
	// A UDP dial sends nothing; it only picks the default route's source address.
	c, err := net.Dial("udp4", "192.0.2.1:9")
	if err != nil {
		return netip.Addr{}
	}
	defer c.Close()
	ap, err := netip.ParseAddrPort(c.LocalAddr().String())
	if err != nil {
		return netip.Addr{}
	}
	return ap.Addr().Unmap()
}

func lanCands() []lanCand {
	ifaces, err := net.Interfaces()
	if err != nil {
		return nil
	}
	var cands []lanCand
	for _, iface := range ifaces {
		const want = net.FlagUp | net.FlagRunning
		if iface.Flags&want != want || iface.Flags&(net.FlagLoopback|net.FlagPointToPoint) != 0 {
			continue
		}
		addrs, _ := iface.Addrs()
		for _, a := range addrs {
			if p, err := netip.ParsePrefix(a.String()); err == nil && p.Addr().Is4() && p.Addr().IsPrivate() {
				cands = append(cands, lanCand{prefix: p, iface: iface.Name, wifi: isWiFi(iface)})
			}
		}
	}
	return cands
}

func isWiFi(iface net.Interface) bool {
	switch runtime.GOOS {
	case "darwin":
		return macWiFi()[iface.Name]
	case "linux":
		_, err := os.Stat("/sys/class/net/" + iface.Name + "/wireless")
		return err == nil
	case "windows":
		return winWiFi(iface.Index)
	}
	return false
}

var macWiFi = sync.OnceValue(func() map[string]bool {
	out, _ := exec.Command("/usr/sbin/networksetup", "-listallhardwareports").Output()
	return wifiPorts(string(out))
})

func wifiPorts(listing string) map[string]bool {
	ports := map[string]bool{}
	wifi := false
	for line := range strings.Lines(listing) {
		if port, ok := strings.CutPrefix(line, "Hardware Port: "); ok {
			port = strings.TrimSpace(port)
			wifi = port == "Wi-Fi" || port == "AirPort"
		} else if dev, ok := strings.CutPrefix(line, "Device: "); ok && wifi {
			ports[strings.TrimSpace(dev)] = true
		}
	}
	return ports
}

// startHTTPSName serves https on a kookbox.direct name when a name service is configured; the join URL switches to
// it once the name has a certificate.
func startHTTPSName(ctx context.Context, log *slog.Logger, o *options, dataDir string) net.Listener {
	if o.nameService == "" {
		return nil
	}
	if o.nameLANIP == nil {
		log.Warn("https name off: kookbox can't see this computer's LAN IP inside Docker; set KOOKBOX_LAN_IP")
		return nil
	}
	ln, err := net.Listen("tcp", o.httpsAddr)
	if err != nil {
		log.Warn("https name off: can't listen for https; phones join over http", "addr", o.httpsAddr, "err", err)
		return nil
	}
	_, port, _ := net.SplitHostPort(ln.Addr().String())
	name := httpsname.Start(ctx, httpsname.Config{
		Service: o.nameService, Dir: dataDir, Port: port, LANIP: o.nameLANIP, Log: log.With("component", "httpsname"),
	})
	o.httpsJoin = name.URL
	return tls.NewListener(ln, name.TLSConfig())
}

func savedHTTPSJoin(o *options, dataDir string) {
	if o.nameService == "" || o.nameLANIP == nil {
		return
	}
	fqdn := httpsname.SavedFQDN(dataDir)
	if fqdn == "" {
		return
	}
	_, port, _ := net.SplitHostPort(o.httpsAddr)
	saved := "https://" + net.JoinHostPort(fqdn, port)
	o.httpsJoin = func() string { return saved }
}

func logJoin(log *slog.Logger, o options) {
	if os.Getenv("KOOKBOX_INSECURE_COOKIES") != "" {
		log.Warn("KOOKBOX_INSECURE_COOKIES is no longer used; remove it")
	}
	join := o.join()
	if isLocalhost(join) {
		log.Warn("phones can't reach this address; set KOOKBOX_LAN_IP to this computer's LAN IP, or KOOKBOX_JOIN_URL", "url", join)
		return
	}
	log.Info("phones on your network open "+join, "url", join)
}
