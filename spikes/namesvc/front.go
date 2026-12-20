package main

import (
	"bytes"
	"context"
	"crypto/tls"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"log"
	"net"
	"net/http"
	"net/http/httputil"
	"net/netip"
	"net/url"
	"os"
	"path/filepath"
	"time"

	"github.com/caddyserver/certmagic"
	"github.com/libdns/libdns"
)

type creds struct {
	Label  string `json:"label"`
	FQDN   string `json:"fqdn"`
	Secret string `json:"secret"`
}

func runFront(args []string) error {
	fs := flag.NewFlagSet("front", flag.ExitOnError)
	svc := fs.String("svc", "http://127.0.0.1:18081", "name service base URL")
	dataDir := fs.String("data", "data/namesvc/front", "data dir for creds and certificates")
	listen := fs.String("listen", ":18443", "https listen address")
	upstream := fs.String("upstream", "http://127.0.0.1:18744", "kookbox http address")
	staging := fs.Bool("staging", true, "use Let's Encrypt staging")
	ipFlag := fs.String("ip", "", "LAN IP for the A record (default: detected)")
	_ = fs.Parse(args)

	c, err := loadOrRegister(*svc, filepath.Join(*dataDir, "creds.json"))
	if err != nil {
		return err
	}
	ip, ok := detectLANIP()
	if *ipFlag != "" {
		ip, err = netip.ParseAddr(*ipFlag)
		ok = err == nil
	}
	if !ok {
		return errors.New("no private LAN IPv4 address found")
	}
	cl := &svcClient{base: *svc, c: c}
	if err := cl.do(context.Background(), http.MethodPut, "/v1/a", map[string]string{"ip": ip.String()}); err != nil {
		return fmt.Errorf("set A record: %w", err)
	}
	log.Printf("%s → %s", c.FQDN, ip)

	certmagic.DefaultACME.Agreed = true
	certmagic.DefaultACME.CA = certmagic.LetsEncryptProductionCA
	if *staging {
		certmagic.DefaultACME.CA = certmagic.LetsEncryptStagingCA
	}
	certmagic.DefaultACME.DisableHTTPChallenge = true
	certmagic.DefaultACME.DisableTLSALPNChallenge = true
	certmagic.DefaultACME.DNS01Solver = &certmagic.DNS01Solver{DNSManager: certmagic.DNSManager{DNSProvider: cl}}
	certmagic.Default.Storage = &certmagic.FileStorage{Path: filepath.Join(*dataDir, "certmagic")}

	start := time.Now()
	tlsCfg, err := certmagic.TLS([]string{c.FQDN})
	if err != nil {
		return err
	}
	log.Printf("certificate ready for %s in %s", c.FQDN, time.Since(start).Round(time.Second))
	tlsCfg.NextProtos = append([]string{"h2", "http/1.1"}, tlsCfg.NextProtos...)

	up, err := url.Parse(*upstream)
	if err != nil {
		return err
	}
	proxy := &httputil.ReverseProxy{Rewrite: func(r *httputil.ProxyRequest) {
		r.SetURL(up)
		r.Out.Host = r.In.Host
		r.SetXForwarded()
	}}
	ln, err := tls.Listen("tcp", *listen, tlsCfg)
	if err != nil {
		return err
	}
	_, port, _ := net.SplitHostPort(*listen)
	log.Printf("serving https://%s:%s → %s", c.FQDN, port, *upstream)
	return http.Serve(ln, proxy)
}

func loadOrRegister(svc, path string) (creds, error) {
	var c creds
	if b, err := os.ReadFile(path); err == nil {
		return c, json.Unmarshal(b, &c)
	}
	resp, err := http.Post(svc+"/v1/register", "application/json", nil)
	if err != nil {
		return c, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return c, fmt.Errorf("register: %s", resp.Status)
	}
	if err := json.NewDecoder(resp.Body).Decode(&c); err != nil {
		return c, err
	}
	b, _ := json.MarshalIndent(c, "", "  ")
	log.Printf("registered %s", c.FQDN)
	return c, writeFile(path, b)
}

type svcClient struct {
	base string
	c    creds
}

func (s *svcClient) do(ctx context.Context, method, path string, body any) error {
	b, _ := json.Marshal(body)
	req, err := http.NewRequestWithContext(ctx, method, s.base+path, bytes.NewReader(b))
	if err != nil {
		return err
	}
	req.Header.Set("Authorization", "Bearer "+s.c.Label+":"+s.c.Secret)
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode/100 != 2 {
		return fmt.Errorf("%s %s: %s", method, path, resp.Status)
	}
	return nil
}

func (s *svcClient) AppendRecords(ctx context.Context, _ string, recs []libdns.Record) ([]libdns.Record, error) {
	for _, r := range recs {
		if err := s.do(ctx, http.MethodPut, "/v1/acme", map[string]string{"value": r.RR().Data}); err != nil {
			return nil, err
		}
	}
	return recs, nil
}

func (s *svcClient) DeleteRecords(ctx context.Context, _ string, recs []libdns.Record) ([]libdns.Record, error) {
	for _, r := range recs {
		if err := s.do(ctx, http.MethodDelete, "/v1/acme", map[string]string{"value": r.RR().Data}); err != nil {
			return nil, err
		}
	}
	return recs, nil
}
