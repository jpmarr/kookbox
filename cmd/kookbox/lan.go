package main

import (
	"cmp"
	"log/slog"
	"net"
	"net/netip"
	"os"
	"strings"
)

// join is the origin other devices open: KOOKBOX_JOIN_URL, else a public URL they can reach, else this computer's
// LAN address.
func (o options) join() string {
	if o.joinURL != "" {
		return o.joinURL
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

// lanAddr returns the listen port and a lookup of this computer's private IPv4 address. A bind to one IP is that address.
func lanAddr(addr string) (port string, lookup func() (netip.Addr, bool)) {
	host, port, _ := net.SplitHostPort(addr)
	port = cmp.Or(port, "8080")
	if ip, err := netip.ParseAddr(strings.Trim(host, "[]")); err == nil && !ip.IsUnspecified() {
		return port, func() (netip.Addr, bool) { return ip.Unmap(), !ip.IsLoopback() }
	}
	return port, detectLANIP
}

// detectLANIP takes the default route's source address (a UDP dial sends nothing), else the first private IPv4 on
// an interface that is up.
func detectLANIP() (netip.Addr, bool) {
	if c, err := net.Dial("udp4", "192.0.2.1:9"); err == nil {
		ap, err := netip.ParseAddrPort(c.LocalAddr().String())
		_ = c.Close()
		if ip := ap.Addr().Unmap(); err == nil && ip.Is4() && ip.IsPrivate() {
			return ip, true
		}
	}
	ifaces, err := net.Interfaces()
	if err != nil {
		return netip.Addr{}, false
	}
	for _, iface := range ifaces {
		if iface.Flags&net.FlagUp == 0 || iface.Flags&net.FlagLoopback != 0 {
			continue
		}
		addrs, _ := iface.Addrs()
		for _, a := range addrs {
			if p, err := netip.ParsePrefix(a.String()); err == nil {
				if ip := p.Addr().Unmap(); ip.Is4() && ip.IsPrivate() {
					return ip, true
				}
			}
		}
	}
	return netip.Addr{}, false
}

func logJoin(log *slog.Logger, o options, inDocker bool) {
	if os.Getenv("KOOKBOX_INSECURE_COOKIES") != "" {
		log.Warn("KOOKBOX_INSECURE_COOKIES is no longer used; remove it")
	}
	join := o.join()
	if isLocalhost(join) || (inDocker && o.joinURL == "" && isLocalhost(o.publicURL)) {
		log.Warn("phones can't reach this address; set KOOKBOX_JOIN_URL to http://<this computer's LAN IP>:<port>", "url", join)
		return
	}
	log.Info("phones on your network open "+join, "url", join)
}
