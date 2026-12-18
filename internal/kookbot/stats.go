package kookbot

import (
	"errors"
	"maps"
	"slices"
	"strings"
	"sync"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

const keptViolations = 200

// Outcome names for commands that did not get an error code back.
const (
	OutcomeOK      = "ok"
	OutcomeTimeout = "timeout"
	OutcomeClosed  = "closed"
)

// Stats collects everything the bots observed. It is safe for concurrent use.
type Stats struct {
	mu         sync.Mutex
	outcomes   map[string]map[string]int64
	latency    map[string][]time.Duration
	counters   map[string]int64
	closes     map[string]int64
	violations []Violation
	byKind     map[string]int64
}

func newStats() *Stats {
	return &Stats{outcomes: map[string]map[string]int64{}, latency: map[string][]time.Duration{},
		counters: map[string]int64{}, closes: map[string]int64{}, byKind: map[string]int64{}}
}

// Command records one command's outcome and, when it was answered, its latency.
func (s *Stats) Command(kind string, res *kookboxv1.Result, err error, took time.Duration) string {
	outcome := outcomeOf(res, err)
	s.mu.Lock()
	defer s.mu.Unlock()
	m := s.outcomes[kind]
	if m == nil {
		m = map[string]int64{}
		s.outcomes[kind] = m
	}
	m[outcome]++
	if err == nil {
		s.latency[kind] = append(s.latency[kind], took)
	}
	return outcome
}

func outcomeOf(res *kookboxv1.Result, err error) string {
	switch {
	case errors.Is(err, ErrTimeout):
		return OutcomeTimeout
	case err != nil:
		return OutcomeClosed
	case res.GetError() != nil:
		return strings.TrimPrefix(res.GetError().GetCode().String(), "ERROR_CODE_")
	default:
		return OutcomeOK
	}
}

// Count bumps a named counter.
func (s *Stats) Count(name string) {
	s.mu.Lock()
	s.counters[name]++
	s.mu.Unlock()
}

// Close records a connection the server ended.
func (s *Stats) Close(status string) {
	s.mu.Lock()
	s.closes[status]++
	s.mu.Unlock()
}

// Violate records a broken invariant.
func (s *Stats) Violate(v Violation) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.byKind[v.Kind]++
	if len(s.violations) < keptViolations {
		s.violations = append(s.violations, v)
	}
}

// Latency summarises one command kind's answered latencies.
type Latency struct {
	Count int     `json:"count"`
	P50   float64 `json:"p50_ms"`
	P95   float64 `json:"p95_ms"`
	P99   float64 `json:"p99_ms"`
	Max   float64 `json:"max_ms"`
}

func summarise(ds []time.Duration) Latency {
	if len(ds) == 0 {
		return Latency{}
	}
	s := slices.Clone(ds)
	slices.Sort(s)
	at := func(q float64) float64 {
		return ms(s[min(len(s)-1, int(q*float64(len(s))))])
	}
	return Latency{Count: len(s), P50: at(0.50), P95: at(0.95), P99: at(0.99), Max: ms(s[len(s)-1])}
}

func ms(d time.Duration) float64 { return float64(d.Microseconds()) / 1000 }

// Totals is a snapshot of the stats for the report.
type Totals struct {
	Outcomes        map[string]map[string]int64 `json:"outcomes"`
	Latency         map[string]Latency          `json:"latency"`
	All             Latency                     `json:"latency_all"`
	Counters        map[string]int64            `json:"counters"`
	Closes          map[string]int64            `json:"unexpected_closes"`
	ViolationCounts map[string]int64            `json:"violation_counts"`
	Violations      []Violation                 `json:"violations"`
}

func (s *Stats) totals() Totals {
	s.mu.Lock()
	defer s.mu.Unlock()
	t := Totals{Outcomes: map[string]map[string]int64{}, Latency: map[string]Latency{}, Counters: maps.Clone(s.counters),
		Closes: maps.Clone(s.closes), ViolationCounts: maps.Clone(s.byKind), Violations: slices.Clone(s.violations)}
	var all []time.Duration
	for kind, m := range s.outcomes {
		t.Outcomes[kind] = maps.Clone(m)
	}
	for kind, ds := range s.latency {
		t.Latency[kind] = summarise(ds)
		all = append(all, ds...)
	}
	t.All = summarise(all)
	return t
}
