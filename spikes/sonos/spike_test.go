package main

import (
	"context"
	"encoding/xml"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestRadioURI(t *testing.T) {
	for in, want := range map[string]string{
		"http://10.0.0.2:8099/rooms/a/stream.mp3?k=x": "x-rincon-mp3radio://10.0.0.2:8099/rooms/a/stream.mp3?k=x",
		"https://h/s.mp3": "x-rincon-mp3radio://h/s.mp3",
	} {
		got, err := RadioURI(in)
		if err != nil || got != want {
			t.Errorf("RadioURI(%q) = %q, %v; want %q", in, got, err, want)
		}
	}
	if _, err := RadioURI("x-file-cifs://h/a.mp3"); err == nil {
		t.Error("non-http scheme accepted")
	}
}

func TestRadioDIDLIsWellFormedAndEscaped(t *testing.T) {
	d := RadioDIDL(`Tom & Jerry's <room>`)
	var v struct {
		Title string `xml:"item>title"`
		Class string `xml:"item>class"`
	}
	if err := xml.Unmarshal([]byte(d), &v); err != nil {
		t.Fatal(err)
	}
	if v.Title != `Tom & Jerry's <room>` || v.Class != "object.item.audioItem.audioBroadcast" {
		t.Fatalf("got %+v", v)
	}
}

type fakeZone struct {
	t       *testing.T
	actions []string
	uri     string
	meta    string
	fault   int
}

func (f *fakeZone) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	if r.URL.Path != "/MediaRenderer/AVTransport/Control" || r.Method != http.MethodPost {
		http.NotFound(w, r)
		return
	}
	sa := r.Header.Get("SOAPACTION")
	action := strings.TrimSuffix(sa[strings.Index(sa, "#")+1:], `"`)
	f.actions = append(f.actions, action)
	body, _ := io.ReadAll(r.Body)
	var env struct {
		Body struct {
			Inner struct {
				XMLName  xml.Name
				Instance string `xml:"InstanceID"`
				URI      string `xml:"CurrentURI"`
				Meta     string `xml:"CurrentURIMetaData"`
			} `xml:",any"`
		}
	}
	if err := xml.Unmarshal(body, &env); err != nil {
		f.t.Errorf("bad envelope: %v\n%s", err, body)
	}
	if env.Body.Inner.XMLName.Local != action || env.Body.Inner.XMLName.Space != avTransport || env.Body.Inner.Instance != "0" {
		f.t.Errorf("action %q mismatch: %+v", action, env.Body.Inner.XMLName)
	}
	if action == "SetAVTransportURI" {
		f.uri, f.meta = env.Body.Inner.URI, env.Body.Inner.Meta
		if f.fault != 0 {
			w.WriteHeader(http.StatusInternalServerError)
			_, _ = io.WriteString(w, `<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body><s:Fault><faultcode>s:Client</faultcode><faultstring>UPnPError</faultstring><detail><UPnPError xmlns="urn:schemas-upnp-org:control-1-0"><errorCode>714</errorCode></UPnPError></detail></s:Fault></s:Body></s:Envelope>`)
			return
		}
	}
	resp := `<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body><u:` + action + `Response xmlns:u="` + avTransport + `">`
	switch action {
	case "GetTransportInfo":
		resp += `<CurrentTransportState>PLAYING</CurrentTransportState><CurrentTransportStatus>OK</CurrentTransportStatus>`
	case "GetPositionInfo":
		resp += `<TrackURI>` + xmlEscape(f.uri) + `</TrackURI><RelTime>0:00:03</RelTime>`
	}
	_, _ = io.WriteString(w, resp+`</u:`+action+`Response></s:Body></s:Envelope>`)
}

func xmlEscape(s string) string {
	var b strings.Builder
	_ = xml.EscapeText(&b, []byte(s))
	return b.String()
}

func TestPlayStreamSendsRadioURIAndMetadata(t *testing.T) {
	z := &fakeZone{t: t}
	srv := httptest.NewServer(z)
	defer srv.Close()
	sp := &Speaker{Base: srv.URL}
	ctx := context.Background()

	if err := sp.PlayStream(ctx, "http://10.0.0.2:8099/rooms/a/stream.mp3?k=a&b", "Lounge"); err != nil {
		t.Fatal(err)
	}
	if got := strings.Join(z.actions, ","); got != "SetAVTransportURI,Play" {
		t.Fatalf("actions %s", got)
	}
	if z.uri != "x-rincon-mp3radio://10.0.0.2:8099/rooms/a/stream.mp3?k=a&b" {
		t.Fatalf("uri %q", z.uri)
	}
	if !strings.Contains(z.meta, "<dc:title>Lounge</dc:title>") {
		t.Fatalf("meta %q", z.meta)
	}

	st, err := sp.Status(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if st["CurrentTransportState"] != "PLAYING" || st["TrackURI"] != z.uri || st["RelTime"] != "0:00:03" {
		t.Fatalf("status %v", st)
	}
}

func TestPlayStreamSurfacesUPnPError714(t *testing.T) {
	z := &fakeZone{t: t, fault: 714}
	srv := httptest.NewServer(z)
	defer srv.Close()
	err := (&Speaker{Base: srv.URL}).PlayStream(context.Background(), "http://h/s.mp3", "x")
	var ue *UPnPError
	if !errors.As(err, &ue) || ue.Code != 714 {
		t.Fatalf("err = %v", err)
	}
	if strings.Join(z.actions, ",") != "SetAVTransportURI" {
		t.Fatalf("played after fault: %v", z.actions)
	}
}

func TestParseSSDP(t *testing.T) {
	f := parseSSDP("HTTP/1.1 200 OK\r\nCACHE-CONTROL: max-age = 1800\r\nLOCATION: http://10.0.0.9:1400/xml/device_description.xml\r\nSERVER: Linux UPnP/1.0 Sonos/86.8-78270 (ZPS21)\r\n\r\n")
	if f.Location != "http://10.0.0.9:1400/xml/device_description.xml" || !strings.Contains(f.Server, "Sonos/86.8") {
		t.Fatalf("%+v", f)
	}
}

func TestLiveStreamShapes(t *testing.T) {
	file := filepath.Join(t.TempDir(), "a.mp3")
	if err := os.WriteFile(file, make([]byte, 1000), 0o600); err != nil {
		t.Fatal(err)
	}
	for _, o := range []StreamOpts{{Kbps: 128}, {Kbps: 128, ICY: true, FakeLength: true}} {
		srv := httptest.NewServer(LiveStream(file, o))
		ctx, cancel := context.WithTimeout(context.Background(), 350*time.Millisecond)
		req, _ := http.NewRequestWithContext(ctx, http.MethodGet, srv.URL, nil)
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		n, _ := io.Copy(io.Discard, resp.Body)
		cancel()
		resp.Body.Close()
		srv.Close()

		if resp.Header.Get("Content-Type") != "audio/mpeg" {
			t.Errorf("%+v: content-type %q", o, resp.Header.Get("Content-Type"))
		}
		chunked := len(resp.TransferEncoding) > 0 && resp.TransferEncoding[0] == "chunked"
		if chunked == o.FakeLength {
			t.Errorf("%+v: chunked=%v", o, chunked)
		}
		if (resp.Header.Get("icy-name") != "") != o.ICY {
			t.Errorf("%+v: icy-name %q", o, resp.Header.Get("icy-name"))
		}
		if n < 1000 {
			t.Errorf("%+v: only %d bytes, file should loop", o, n)
		}
	}
}
