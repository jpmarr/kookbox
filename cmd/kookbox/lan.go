package main

import (
	"cmp"
	"context"
	"crypto/tls"
	"fmt"
	"log/slog"
	"net"
	"net/netip"
	"os"
	"strings"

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

func detectLANIP() (netip.Addr, bool) {
	// A UDP dial sends nothing; it only picks the default route's source address.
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

// savedHTTPSJoin points the join link at the https name a server on this data dir would serve, without starting it.
func savedHTTPSJoin(o *options, dataDir string) {
	if o.nameService == "" || o.nameLANIP == nil {
		return
	}
	fqdn := httpsname.SavedFQDN(dataDir)
	if fqdn == "" {
		return
	}
	_, port, _ := net.SplitHostPort(o.httpsAddr)
	url := "https://" + net.JoinHostPort(fqdn, port)
	o.httpsJoin = func() string { return url }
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
