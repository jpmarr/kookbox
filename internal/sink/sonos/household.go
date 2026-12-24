package sonos

import (
	"cmp"
	"context"
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"net"
	"net/netip"
	"net/url"
	"slices"
	"strings"
	"sync"
	"time"
)

const (
	controlPort = "1400"
	dialLimit   = time.Second
	dialsAtOnce = 128
)

// Group is one or more speakers playing together: a lone speaker, a stereo pair, or a group made in the Sonos app.
type Group struct {
	UUID    string // the coordinator, which takes the group's commands
	Addr    string
	Names   []string
	Pair    bool
	Members []Member
}

// Member is one speaker of a Group.
type Member struct{ UUID, Addr string }

// Name joins the group's room names, its coordinator's first.
func (g Group) Name() string { return strings.Join(g.Names, " + ") }

// Has reports whether match holds for any of the group's speakers.
func (g Group) Has(match func(Member) bool) bool { return slices.ContainsFunc(g.Members, match) }

// Find returns the group the speaker uuid is in, and the speaker's address.
func Find(groups []Group, uuid string) (g Group, addr string, ok bool) {
	for _, g := range groups {
		for _, m := range g.Members {
			if m.UUID == uuid {
				return g, m.Addr, true
			}
		}
	}
	return Group{}, "", false
}

// State is what a group is doing.
type State string

// What a group can be doing; Unknown when it does not answer.
const (
	Unknown State = "unknown"
	Free    State = "free"
	Busy    State = "busy"
	TV      State = "tv"
	Playing State = "playing" // the room stream asked about
)

// State asks the group what it is doing.
func (g Group) State(ctx context.Context, streamURL string) State {
	state, uri, err := player(g.Addr).status(ctx)
	if err != nil {
		return Unknown
	}
	if !isActive(state) {
		return Free
	}
	if ours, _ := sameStream(uri, streamURL); ours {
		return Playing
	}
	if strings.HasPrefix(uri, "x-sonos-htastream:") {
		return TV
	}
	return Busy
}

// Neighbours lists where speakers could be on ip's /24.
func Neighbours(ip netip.Addr) []string {
	if !ip.Is4() {
		return nil
	}
	b := ip.As4()
	out := make([]string, 0, 254)
	for i := 1; i < 255; i++ {
		b[3] = byte(i)
		out = append(out, net.JoinHostPort(netip.AddrFrom4(b).String(), controlPort))
	}
	return out
}

// Discover returns every group known to the speakers that answer at addrs, sorted by name.
func Discover(ctx context.Context, addrs []string) []Group {
	var out []Group
	seen := map[string]bool{}
	for _, addr := range answering(ctx, addrs) {
		if seen[addr] {
			continue
		}
		groups, err := player(addr).groups(ctx)
		if err != nil {
			continue
		}
		for _, g := range groups {
			if _, _, dup := Find(out, g.UUID); dup {
				continue
			}
			for _, m := range g.Members {
				seen[m.Addr] = true
			}
			out = append(out, g)
		}
	}
	slices.SortFunc(out, func(a, b Group) int { return cmp.Or(cmp.Compare(a.Name(), b.Name()), cmp.Compare(a.UUID, b.UUID)) })
	return out
}

func answering(ctx context.Context, addrs []string) []string {
	ok := make([]bool, len(addrs))
	slots := make(chan struct{}, dialsAtOnce)
	var wg sync.WaitGroup
	for i, addr := range addrs {
		slots <- struct{}{}
		wg.Go(func() {
			defer func() { <-slots }()
			d := net.Dialer{Timeout: dialLimit}
			if c, err := d.DialContext(ctx, "tcp", addr); err == nil {
				_ = c.Close()
				ok[i] = true
			}
		})
	}
	wg.Wait()
	var out []string
	for i, addr := range addrs {
		if ok[i] {
			out = append(out, addr)
		}
	}
	return out
}

type zoneMember struct {
	UUID       string       `xml:"UUID,attr"`
	Location   string       `xml:"Location,attr"`
	Name       string       `xml:"ZoneName,attr"`
	Invisible  string       `xml:"Invisible,attr"`
	Channels   string       `xml:"ChannelMapSet,attr"`
	Satellites []zoneMember `xml:"Satellite"`
}

type zoneGroup struct {
	Coordinator string       `xml:"Coordinator,attr"`
	Members     []zoneMember `xml:"ZoneGroupMember"`
}

func (p player) groups(ctx context.Context) ([]Group, error) {
	resp, err := p.call(ctx, zoneTopology, "GetZoneGroupState")
	if err != nil {
		return nil, err
	}
	return parseTopology(resp["ZoneGroupState"])
}

func parseTopology(topology string) ([]Group, error) {
	d := xml.NewDecoder(strings.NewReader(topology))
	var out []Group
	for {
		tok, err := d.Token()
		if errors.Is(err, io.EOF) {
			return out, nil
		}
		if err != nil {
			return nil, fmt.Errorf("group list: %w", err)
		}
		if t, ok := tok.(xml.StartElement); ok && t.Name.Local == "ZoneGroup" {
			var z zoneGroup
			if err := d.DecodeElement(&z, &t); err != nil {
				return nil, fmt.Errorf("group list: %w", err)
			}
			if g := z.group(); len(g.Members) > 0 {
				out = append(out, g)
			}
		}
	}
}

func (z zoneGroup) group() Group {
	g := Group{UUID: z.Coordinator}
	for _, m := range z.Members {
		for _, s := range append([]zoneMember{m}, m.Satellites...) {
			u, err := url.Parse(s.Location)
			if err != nil || u.Host == "" {
				continue
			}
			g.Members = append(g.Members, Member{UUID: s.UUID, Addr: u.Host})
			if s.UUID == z.Coordinator {
				g.Addr = u.Host
			}
		}
		if m.Invisible == "1" || slices.Contains(g.Names, m.Name) {
			continue
		}
		if m.UUID == z.Coordinator {
			g.Names = slices.Insert(g.Names, 0, m.Name)
		} else {
			g.Names = append(g.Names, m.Name)
		}
		g.Pair = g.Pair || strings.Contains(m.Channels, ":RF,RF")
	}
	return g
}
