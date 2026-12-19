package main

import (
	"bytes"
	"context"
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"strings"
	"time"
)

const avTransport = "urn:schemas-upnp-org:service:AVTransport:1"

// UPnPError is a SOAP fault carrying a UPnP error code, e.g. 714 Illegal MIME-Type.
type UPnPError struct {
	Code        int
	Description string
}

func (e *UPnPError) Error() string {
	return fmt.Sprintf("upnp error %d %s", e.Code, e.Description)
}

// RadioURI rewrites an http(s) URL to the scheme Sonos treats as a live MP3 stream.
func RadioURI(streamURL string) (string, error) {
	for _, p := range []string{"http://", "https://"} {
		if rest, ok := strings.CutPrefix(streamURL, p); ok {
			return "x-rincon-mp3radio://" + rest, nil
		}
	}
	return "", fmt.Errorf("not an http(s) url: %q", streamURL)
}

// RadioDIDL is the DIDL-Lite metadata sent with the URI; a wildcard MIME is rejected with 714 on S2.
func RadioDIDL(title string) string {
	var t bytes.Buffer
	_ = xml.EscapeText(&t, []byte(title))
	return `<DIDL-Lite xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/" ` +
		`xmlns:r="urn:schemas-rinconnetworks-com:metadata-1-0/" xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/">` +
		`<item id="R:0/0/0" parentID="R:0/0" restricted="true"><dc:title>` + t.String() + `</dc:title>` +
		`<upnp:class>object.item.audioItem.audioBroadcast</upnp:class>` +
		`<desc id="cdudn" nameSpace="urn:schemas-rinconnetworks-com:metadata-1-0/">SA_RINCON65031_</desc>` +
		`</item></DIDL-Lite>`
}

// Speaker talks to one ZonePlayer's AVTransport service.
type Speaker struct {
	Base   string
	Client *http.Client
}

type arg struct{ name, value string }

func (s *Speaker) call(ctx context.Context, action string, args ...arg) (map[string]string, error) {
	var body bytes.Buffer
	body.WriteString(`<?xml version="1.0" encoding="utf-8"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body>`)
	fmt.Fprintf(&body, `<u:%s xmlns:u="%s"><InstanceID>0</InstanceID>`, action, avTransport)
	for _, a := range args {
		fmt.Fprintf(&body, "<%s>", a.name)
		_ = xml.EscapeText(&body, []byte(a.value))
		fmt.Fprintf(&body, "</%s>", a.name)
	}
	fmt.Fprintf(&body, `</u:%s></s:Body></s:Envelope>`, action)

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, s.Base+"/MediaRenderer/AVTransport/Control", &body)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", `text/xml; charset="utf-8"`)
	req.Header.Set("SOAPACTION", fmt.Sprintf(`"%s#%s"`, avTransport, action))
	c := s.Client
	if c == nil {
		c = &http.Client{Timeout: 10 * time.Second}
	}
	resp, err := c.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	raw, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil {
		return nil, err
	}
	if resp.StatusCode != http.StatusOK {
		if f := parseFault(raw); f != nil {
			return nil, f
		}
		return nil, fmt.Errorf("%s: http %d", action, resp.StatusCode)
	}
	return parseResponse(raw), nil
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

func parseResponse(raw []byte) map[string]string {
	out := map[string]string{}
	d := xml.NewDecoder(bytes.NewReader(raw))
	depth, field := 0, ""
	for {
		tok, err := d.Token()
		if err != nil {
			return out
		}
		switch t := tok.(type) {
		case xml.StartElement:
			depth++
			field = ""
			if depth == 4 {
				field = t.Name.Local
			}
		case xml.CharData:
			if field != "" {
				out[field] += string(t)
			}
		case xml.EndElement:
			depth--
			field = ""
		}
	}
}

// PlayStream points the speaker at streamURL as a radio stream and starts it.
func (s *Speaker) PlayStream(ctx context.Context, streamURL, title string) error {
	uri, err := RadioURI(streamURL)
	if err != nil {
		return err
	}
	if _, err := s.call(ctx, "SetAVTransportURI", arg{"CurrentURI", uri}, arg{"CurrentURIMetaData", RadioDIDL(title)}); err != nil {
		return fmt.Errorf("SetAVTransportURI: %w", err)
	}
	if _, err := s.call(ctx, "Play", arg{"Speed", "1"}); err != nil {
		return fmt.Errorf("Play: %w", err)
	}
	return nil
}

// Stop stops playback.
func (s *Speaker) Stop(ctx context.Context) error {
	_, err := s.call(ctx, "Stop")
	return err
}

// Status returns GetTransportInfo merged with GetPositionInfo.
func (s *Speaker) Status(ctx context.Context) (map[string]string, error) {
	info, err := s.call(ctx, "GetTransportInfo")
	if err != nil {
		return nil, err
	}
	pos, err := s.call(ctx, "GetPositionInfo")
	if err != nil {
		return nil, err
	}
	for k, v := range pos {
		info[k] = v
	}
	return info, nil
}

// Found is one SSDP responder.
type Found struct {
	Location string
	Server   string
}

// Discover multicasts an SSDP M-SEARCH for ZonePlayers and collects replies until wait elapses.
func Discover(wait time.Duration) ([]Found, error) {
	conn, err := net.ListenPacket("udp4", ":0")
	if err != nil {
		return nil, err
	}
	defer conn.Close()
	msg := "M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\nMX: 1\r\nST: urn:schemas-upnp-org:device:ZonePlayer:1\r\n\r\n"
	dst := &net.UDPAddr{IP: net.IPv4(239, 255, 255, 250), Port: 1900}
	if _, err := conn.WriteTo([]byte(msg), dst); err != nil {
		return nil, err
	}
	_ = conn.SetReadDeadline(time.Now().Add(wait))
	seen := map[string]bool{}
	var out []Found
	buf := make([]byte, 4096)
	for {
		n, _, err := conn.ReadFrom(buf)
		if err != nil {
			var ne net.Error
			if errors.As(err, &ne) && ne.Timeout() {
				return out, nil
			}
			return out, err
		}
		f := parseSSDP(string(buf[:n]))
		if f.Location != "" && !seen[f.Location] {
			seen[f.Location] = true
			out = append(out, f)
		}
	}
}

func parseSSDP(reply string) Found {
	var f Found
	for line := range strings.SplitSeq(reply, "\r\n") {
		k, v, ok := strings.Cut(line, ":")
		if !ok {
			continue
		}
		switch strings.ToUpper(strings.TrimSpace(k)) {
		case "LOCATION":
			f.Location = strings.TrimSpace(v)
		case "SERVER":
			f.Server = strings.TrimSpace(v)
		}
	}
	return f
}

// Describe fetches model and software version from a device description URL.
func Describe(ctx context.Context, location string) (model, version string, err error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, location, nil)
	if err != nil {
		return "", "", err
	}
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return "", "", err
	}
	defer resp.Body.Close()
	var d struct {
		Model   string `xml:"device>modelName"`
		Display string `xml:"device>displayVersion"`
		Version string `xml:"device>softwareVersion"`
	}
	if err := xml.NewDecoder(io.LimitReader(resp.Body, 1<<20)).Decode(&d); err != nil {
		return "", "", err
	}
	return d.Model, d.Display + " (" + d.Version + ")", nil
}
