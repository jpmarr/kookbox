package main

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base32"
	"encoding/base64"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"log"
	"net"
	"net/http"
	"net/netip"
	"os"
	"strings"
	"sync"
	"time"

	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/config"
	"github.com/aws/aws-sdk-go-v2/service/route53"
	"github.com/aws/aws-sdk-go-v2/service/route53/types"
)

type install struct {
	SecretHash string    `json:"secretHash"`
	Created    time.Time `json:"created"`
	LastSeen   time.Time `json:"lastSeen"`
	IP         string    `json:"ip,omitempty"`
}

type service struct {
	zone, zoneID, stateFile string
	r53                     *route53.Client

	mu       sync.Mutex
	installs map[string]*install
	regs     map[string][]time.Time
}

const (
	recordTTL       = 60
	regsPerIPPerDay = 5
)

func runService(args []string) error {
	fs := flag.NewFlagSet("serve", flag.ExitOnError)
	addr := fs.String("addr", "127.0.0.1:18081", "listen address")
	zone := fs.String("zone", "kookbox.direct", "service zone")
	zoneID := fs.String("zone-id", "", "Route 53 hosted zone id")
	state := fs.String("state", "data/namesvc/installs.json", "state file")
	_ = fs.Parse(args)
	if *zoneID == "" {
		return errors.New("-zone-id is required")
	}
	cfg, err := config.LoadDefaultConfig(context.Background())
	if err != nil {
		return err
	}
	s := &service{zone: *zone, zoneID: *zoneID, stateFile: *state, r53: route53.NewFromConfig(cfg),
		installs: map[string]*install{}, regs: map[string][]time.Time{}}
	if b, err := os.ReadFile(*state); err == nil {
		if err := json.Unmarshal(b, &s.installs); err != nil {
			return err
		}
	}
	mux := http.NewServeMux()
	mux.HandleFunc("POST /v1/register", s.register)
	mux.HandleFunc("PUT /v1/a", s.auth(s.setA))
	mux.HandleFunc("PUT /v1/acme", s.auth(s.acme(types.ChangeActionUpsert)))
	mux.HandleFunc("DELETE /v1/acme", s.auth(s.acme(types.ChangeActionDelete)))
	log.Printf("namesvc on %s for zone %s", *addr, *zone)
	return http.ListenAndServe(*addr, mux)
}

func (s *service) register(w http.ResponseWriter, r *http.Request) {
	src, _, _ := net.SplitHostPort(r.RemoteAddr)
	s.mu.Lock()
	defer s.mu.Unlock()
	var recent []time.Time
	for _, t := range s.regs[src] {
		if time.Since(t) < 24*time.Hour {
			recent = append(recent, t)
		}
	}
	if len(recent) >= regsPerIPPerDay {
		http.Error(w, "too many registrations", http.StatusTooManyRequests)
		return
	}
	s.regs[src] = append(recent, time.Now())

	var label string
	for label == "" || s.installs[label] != nil {
		label = randomLabel()
	}
	secret := make([]byte, 32)
	_, _ = rand.Read(secret)
	sec := base64.RawURLEncoding.EncodeToString(secret)
	s.installs[label] = &install{SecretHash: hash(sec), Created: time.Now(), LastSeen: time.Now()}
	if err := s.save(); err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}
	writeJSON(w, map[string]string{"label": label, "fqdn": label + "." + s.zone, "secret": sec})
}

func (s *service) auth(next func(w http.ResponseWriter, r *http.Request, label string)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		label, sec, ok := strings.Cut(strings.TrimPrefix(r.Header.Get("Authorization"), "Bearer "), ":")
		s.mu.Lock()
		in := s.installs[label]
		valid := ok && in != nil && subtle.ConstantTimeCompare([]byte(in.SecretHash), []byte(hash(sec))) == 1
		if valid {
			in.LastSeen = time.Now()
		}
		s.mu.Unlock()
		if !valid {
			http.Error(w, "unauthorized", http.StatusUnauthorized)
			return
		}
		next(w, r, label)
	}
}

func (s *service) setA(w http.ResponseWriter, r *http.Request, label string) {
	var body struct{ IP string }
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	ip, err := netip.ParseAddr(body.IP)
	if err != nil || !ip.Is4() || !ip.IsPrivate() {
		http.Error(w, "only private IPv4 addresses (RFC 1918) are allowed", http.StatusBadRequest)
		return
	}
	if err := s.change(r.Context(), types.ChangeActionUpsert, label+"."+s.zone, types.RRTypeA, ip.String()); err != nil {
		http.Error(w, err.Error(), http.StatusBadGateway)
		return
	}
	s.mu.Lock()
	s.installs[label].IP = ip.String()
	err = s.save()
	s.mu.Unlock()
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *service) acme(action types.ChangeAction) func(http.ResponseWriter, *http.Request, string) {
	return func(w http.ResponseWriter, r *http.Request, label string) {
		var body struct{ Value string }
		if err := json.NewDecoder(r.Body).Decode(&body); err != nil || body.Value == "" || len(body.Value) > 255 {
			http.Error(w, "bad value", http.StatusBadRequest)
			return
		}
		if err := s.change(r.Context(), action, "_acme-challenge."+label+"."+s.zone, types.RRTypeTxt, `"`+body.Value+`"`); err != nil {
			http.Error(w, err.Error(), http.StatusBadGateway)
			return
		}
		w.WriteHeader(http.StatusNoContent)
	}
}

func (s *service) change(ctx context.Context, action types.ChangeAction, name string, typ types.RRType, value string) error {
	out, err := s.r53.ChangeResourceRecordSets(ctx, &route53.ChangeResourceRecordSetsInput{
		HostedZoneId: aws.String(s.zoneID),
		ChangeBatch: &types.ChangeBatch{Changes: []types.Change{{
			Action: action,
			ResourceRecordSet: &types.ResourceRecordSet{
				Name: aws.String(name), Type: typ, TTL: aws.Int64(recordTTL),
				ResourceRecords: []types.ResourceRecord{{Value: aws.String(value)}},
			},
		}}},
	})
	if err != nil {
		return fmt.Errorf("route53 %s %s %s: %w", action, typ, name, err)
	}
	start := time.Now()
	if err := route53.NewResourceRecordSetsChangedWaiter(s.r53).Wait(ctx,
		&route53.GetChangeInput{Id: out.ChangeInfo.Id}, 2*time.Minute); err != nil {
		return fmt.Errorf("route53 wait %s: %w", name, err)
	}
	log.Printf("route53 %s %s %s %s (in sync after %s)", action, typ, name, value, time.Since(start).Round(time.Second))
	return nil
}

func (s *service) save() error {
	b, err := json.MarshalIndent(s.installs, "", "  ")
	if err != nil {
		return err
	}
	return writeFile(s.stateFile, b)
}

func randomLabel() string {
	b := make([]byte, 5)
	_, _ = rand.Read(b)
	return strings.ToLower(base32.StdEncoding.WithPadding(base32.NoPadding).EncodeToString(b))
}

func hash(s string) string {
	sum := sha256.Sum256([]byte(s))
	return base64.RawStdEncoding.EncodeToString(sum[:])
}
