package sonos

import (
	"bytes"
	"context"
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"
)

const (
	avTransport   = "AVTransport"
	zoneTopology  = "ZoneGroupTopology"
	radioScheme   = "x-rincon-mp3radio://"
	requestLimit  = 5 * time.Second
	responseLimit = 4 << 20
)

// UPnPError is a SOAP fault carrying a UPnP error code, e.g. 714 Illegal MIME-Type.
type UPnPError struct {
	Code        int
	Description string
}

func (e *UPnPError) Error() string {
	return strings.TrimSpace(fmt.Sprintf("upnp error %d %s", e.Code, e.Description))
}

var client = &http.Client{Timeout: requestLimit}

// player is one ZonePlayer's host:port.
type player string

type arg struct{ name, value string }

func (p player) call(ctx context.Context, service, action string, args ...arg) (map[string]string, error) {
	path := "/" + service + "/Control"
	if service == avTransport {
		path = "/MediaRenderer" + path
		args = append([]arg{{"InstanceID", "0"}}, args...)
	}
	urn := "urn:schemas-upnp-org:service:" + service + ":1"
	var body bytes.Buffer
	body.WriteString(`<?xml version="1.0" encoding="utf-8"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body>`)
	fmt.Fprintf(&body, `<u:%s xmlns:u="%s">`, action, urn)
	for _, a := range args {
		fmt.Fprintf(&body, "<%s>%s</%s>", a.name, escape(a.value), a.name)
	}
	fmt.Fprintf(&body, `</u:%s></s:Body></s:Envelope>`, action)

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, "http://"+string(p)+path, &body)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", `text/xml; charset="utf-8"`)
	req.Header.Set("SOAPACTION", fmt.Sprintf(`"%s#%s"`, urn, action))
	resp, err := client.Do(req)
	if err != nil {
		return nil, fmt.Errorf("%s: %w", action, err)
	}
	defer func() { _ = resp.Body.Close() }()
	raw, err := io.ReadAll(io.LimitReader(resp.Body, responseLimit))
	if err != nil {
		return nil, fmt.Errorf("%s: %w", action, err)
	}
	if resp.StatusCode != http.StatusOK {
		if f := parseFault(raw); f != nil {
			return nil, fmt.Errorf("%s: %w", action, f)
		}
		return nil, fmt.Errorf("%s: http %d", action, resp.StatusCode)
	}
	return parseResponse(raw)
}

func escape(s string) string {
	var b strings.Builder
	_ = xml.EscapeText(&b, []byte(s))
	return b.String()
}

func parseFault(raw []byte) *UPnPError {
	var env struct {
		Code int    `xml:"Body>Fault>detail>UPnPError>errorCode"`
		Desc string `xml:"Body>Fault>detail>UPnPError>errorDescription"`
	}
	if xml.Unmarshal(raw, &env) != nil || env.Code == 0 {
		return nil
	}
	return &UPnPError{Code: env.Code, Description: env.Desc}
}

func parseResponse(raw []byte) (map[string]string, error) {
	var env struct {
		Body struct {
			Response struct {
				Fields []struct {
					XMLName xml.Name
					Value   string `xml:",chardata"`
				} `xml:",any"`
			} `xml:",any"`
		} `xml:"Body"`
	}
	if err := xml.Unmarshal(raw, &env); err != nil {
		return nil, err
	}
	out := map[string]string{}
	for _, f := range env.Body.Response.Fields {
		out[f.XMLName.Local] = f.Value
	}
	return out, nil
}

func radioURI(streamURL string) string {
	return radioScheme + strings.TrimPrefix(streamURL, "http://")
}

// radioDIDL describes the stream; S2 answers 714 to a wildcard MIME type, so it names none.
func radioDIDL(title string) string {
	return `<DIDL-Lite xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/" ` +
		`xmlns:r="urn:schemas-rinconnetworks-com:metadata-1-0/" xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/">` +
		`<item id="R:0/0/0" parentID="R:0/0" restricted="true"><dc:title>` + escape(title) + `</dc:title>` +
		`<upnp:class>object.item.audioItem.audioBroadcast</upnp:class>` +
		`<desc id="cdudn" nameSpace="urn:schemas-rinconnetworks-com:metadata-1-0/">SA_RINCON65031_</desc>` +
		`</item></DIDL-Lite>`
}

func (p player) load(ctx context.Context, streamURL, title string) error {
	if _, err := p.call(ctx, avTransport, "SetAVTransportURI",
		arg{"CurrentURI", radioURI(streamURL)}, arg{"CurrentURIMetaData", radioDIDL(title)}); err != nil {
		return err
	}
	return p.play(ctx)
}

func (p player) play(ctx context.Context) error {
	_, err := p.call(ctx, avTransport, "Play", arg{"Speed", "1"})
	return err
}

func (p player) stop(ctx context.Context) error {
	_, err := p.call(ctx, avTransport, "Stop")
	return err
}

func (p player) status(ctx context.Context) (state, uri string, err error) {
	info, err := p.call(ctx, avTransport, "GetTransportInfo")
	if err != nil {
		return "", "", err
	}
	pos, err := p.call(ctx, avTransport, "GetPositionInfo")
	if err != nil {
		return "", "", err
	}
	return info["CurrentTransportState"], pos["TrackURI"], nil
}

// coordinator returns the player that takes transport commands for p's group.
func (p player) coordinator(ctx context.Context) (player, error) {
	resp, err := p.call(ctx, zoneTopology, "GetZoneGroupState")
	if err != nil {
		return "", err
	}
	return findCoordinator(resp["ZoneGroupState"], p)
}

func findCoordinator(topology string, p player) (player, error) {
	d := xml.NewDecoder(strings.NewReader(topology))
	var lead string
	hosts := map[string]player{}
	found := false
	for {
		tok, err := d.Token()
		if errors.Is(err, io.EOF) {
			return "", fmt.Errorf("speaker %s is not in its own group list", p)
		}
		if err != nil {
			return "", fmt.Errorf("group list: %w", err)
		}
		switch t := tok.(type) {
		case xml.StartElement:
			switch t.Name.Local {
			case "ZoneGroup":
				lead, found = attr(t, "Coordinator"), false
				clear(hosts)
			case "ZoneGroupMember", "Satellite":
				if u, err := url.Parse(attr(t, "Location")); err == nil {
					hosts[attr(t, "UUID")] = player(u.Host)
					found = found || u.Host == string(p)
				}
			}
		case xml.EndElement:
			if t.Name.Local == "ZoneGroup" && found {
				if c := hosts[lead]; c != "" {
					return c, nil
				}
				return "", fmt.Errorf("speaker %s: its group has no coordinator", p)
			}
		}
	}
}

func attr(e xml.StartElement, name string) string {
	for _, a := range e.Attr {
		if a.Name.Local == name {
			return a.Value
		}
	}
	return ""
}
