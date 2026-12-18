package kookbot

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"maps"
	"net/http"
	"os"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"
)

// MixPart is how many bots get one personality.
type MixPart struct {
	Personality string `json:"personality"`
	Bots        int    `json:"bots"`
}

// ParseMix reads "lemming=30,voter=10,…".
func ParseMix(s string) ([]MixPart, error) {
	var mix []MixPart
	seen := map[string]bool{}
	for item := range strings.SplitSeq(s, ",") {
		item = strings.TrimSpace(item)
		if item == "" {
			continue
		}
		name, count, ok := strings.Cut(item, "=")
		n, err := strconv.Atoi(count)
		switch {
		case !ok || err != nil || n < 0:
			return nil, fmt.Errorf("mix %q: want personality=count", item)
		case personalities[name] == nil:
			return nil, fmt.Errorf("mix %q: unknown personality (have %s)", item, strings.Join(slices.Sorted(maps.Keys(personalities)), ", "))
		case seen[name]:
			return nil, fmt.Errorf("mix %q: %s listed twice", item, name)
		}
		seen[name] = true
		if n > 0 {
			mix = append(mix, MixPart{Personality: name, Bots: n})
		}
	}
	if len(mix) == 0 {
		return nil, errors.New("mix: no bots")
	}
	return mix, nil
}

// Config describes one soak run.
type Config struct {
	URL        string
	ProfileURL string
	Room       string
	Mix        []MixPart
	Duration   time.Duration
	Ramp       time.Duration
	Seed       uint64
	OutDir     string

	PoolQuery      string
	MinTracks      int
	MaxTracks      int
	ReadyTimeout   time.Duration
	CommandTimeout time.Duration
	AuditEvery     time.Duration
	FlapStay       time.Duration
	SampleEvery    time.Duration
	Settle         time.Duration

	MaxP99            time.Duration
	MaxHeapMiB        int64
	MaxHeapGrowth     float64
	GoroutineSlack    int64
	GoroutinesPerBot  int64
	AdvisoryResources bool
	ProfileAlways     bool
	SkipActivityCheck bool
}

// Defaults returns a Config with every tunable set.
func Defaults() Config {
	return Config{
		Room: "main", Duration: 10 * time.Minute, Ramp: 10 * time.Second, Seed: 1,
		PoolQuery: "kookbot", MinTracks: 20, MaxTracks: 1000, ReadyTimeout: time.Minute,
		CommandTimeout: 10 * time.Second, AuditEvery: 30 * time.Second, FlapStay: 5 * time.Second, SampleEvery: 10 * time.Second, Settle: 30 * time.Second,
		MaxP99: time.Second, MaxHeapGrowth: 1.5, GoroutineSlack: 10, GoroutinesPerBot: 8,
	}
}

// Validate rejects a mix or timing that cannot run.
func (c *Config) Validate() error {
	if len(c.Mix) == 0 {
		return errors.New("no bots")
	}
	for name, d := range map[string]time.Duration{"duration": c.Duration, "command-timeout": c.CommandTimeout,
		"audit-every": c.AuditEvery, "flap-stay": c.FlapStay, "sample-every": c.SampleEvery, "ready-timeout": c.ReadyTimeout} {
		if d <= 0 {
			return fmt.Errorf("-%s must be positive", name)
		}
	}
	if c.Ramp < 0 || c.Settle < 0 {
		return errors.New("-ramp and -settle must not be negative")
	}
	return nil
}

// Bots is the total number of bots in the mix.
func (c *Config) Bots() int {
	n := 0
	for _, p := range c.Mix {
		n += p.Bots
	}
	return n
}

func (c *Config) has(personality string) int {
	for _, p := range c.Mix {
		if p.Personality == personality {
			return p.Bots
		}
	}
	return 0
}

// Report is the outcome of a run.
type Report struct {
	Pass       bool      `json:"pass"`
	Failures   []string  `json:"failures"`
	Advisories []string  `json:"advisories"`
	Started    time.Time `json:"started"`
	Finished   time.Time `json:"finished"`
	Mix        []MixPart `json:"mix"`
	Seed       uint64    `json:"seed"`
	Tracks     int       `json:"tracks"`
	Totals

	Baseline      *Sample  `json:"baseline,omitempty"`
	Samples       []Sample `json:"samples,omitempty"`
	MonitorErrors []string `json:"monitor_errors,omitempty"`
	Settled       int64    `json:"settled_goroutines,omitempty"`
}

// Run drives the server for cfg.Duration and judges it. An error means the run could not be set up.
func Run(ctx context.Context, cfg Config, log io.Writer) (*Report, error) {
	if err := cfg.Validate(); err != nil {
		return nil, err
	}
	if cfg.OutDir != "" {
		if err := os.MkdirAll(cfg.OutDir, 0o755); err != nil {
			return nil, err
		}
	}
	readyCtx, cancel := context.WithTimeout(ctx, cfg.ReadyTimeout)
	defer cancel()
	if err := waitHealthy(readyCtx, cfg.URL); err != nil {
		return nil, err
	}
	pool, err := learn(readyCtx, &cfg)
	if err != nil {
		return nil, err
	}
	fmt.Fprintf(log, "kookbot: %d tracks, %d bots for %s\n", pool.size(), cfg.Bots(), cfg.Duration)

	rep := &Report{Started: time.Now(), Mix: cfg.Mix, Seed: cfg.Seed, Tracks: pool.size()}
	var mon *monitor
	if cfg.ProfileURL != "" {
		mon = newMonitor(cfg.ProfileURL)
		base, err := mon.sample(ctx)
		if err != nil {
			return nil, fmt.Errorf("profiles: %w", err)
		}
		rep.Baseline = &base
	}

	stats := newStats()
	var bots []*Bot
	for _, part := range cfg.Mix {
		for i := range part.Bots {
			bots = append(bots, newBot(&cfg, stats, pool, part.Personality, i+1, uint64(len(bots))))
		}
	}

	runCtx, stop := context.WithTimeout(ctx, cfg.Duration)
	defer stop()
	var monWG sync.WaitGroup
	if mon != nil {
		monWG.Go(func() { mon.run(runCtx, cfg.SampleEvery) })
	}
	var wg sync.WaitGroup
	for i, b := range bots {
		delay := cfg.Ramp * time.Duration(i) / time.Duration(len(bots))
		wg.Go(func() {
			if sleep(runCtx, delay) {
				personalities[b.Personality](runCtx, b)
			}
		})
	}
	wg.Wait()
	for _, b := range bots {
		b.finish()
	}
	monWG.Wait()
	rep.Finished = time.Now()
	rep.Totals = stats.totals()

	if mon != nil {
		mon.finish(ctx, &cfg, rep)
	}
	healthErr := checkHealthy(ctx, cfg.URL)
	judge(&cfg, rep, healthErr)
	if cfg.OutDir != "" {
		if err := writeJSON(filepath.Join(cfg.OutDir, "report.json"), rep); err != nil {
			return rep, err
		}
	}
	return rep, nil
}

func (m *monitor) finish(ctx context.Context, cfg *Config, rep *Report) {
	rep.Samples, rep.MonitorErrors = m.results()
	limit := rep.Baseline.Goroutines + cfg.GoroutineSlack
	settled, err := m.settle(ctx, limit, cfg.Settle)
	if err != nil {
		rep.MonitorErrors = append(rep.MonitorErrors, "settle: "+err.Error())
	}
	rep.Settled = settled
	if (settled > limit || cfg.ProfileAlways) && cfg.OutDir != "" {
		if err := m.dump(ctx, cfg.OutDir); err != nil {
			rep.MonitorErrors = append(rep.MonitorErrors, "dump: "+err.Error())
		}
	}
}

func judge(cfg *Config, rep *Report, healthErr error) {
	fail := func(format string, args ...any) { rep.Failures = append(rep.Failures, fmt.Sprintf(format, args...)) }
	resource := fail
	if cfg.AdvisoryResources {
		resource = func(format string, args ...any) {
			rep.Advisories = append(rep.Advisories, fmt.Sprintf(format, args...))
		}
	}

	for _, kind := range slices.Sorted(maps.Keys(rep.ViolationCounts)) {
		fail("%d %s violation(s)", rep.ViolationCounts[kind], kind)
	}
	if healthErr != nil {
		fail("server unhealthy after the run: %v", healthErr)
	}
	if p99 := time.Duration(rep.All.P99 * float64(time.Millisecond)); cfg.MaxP99 > 0 && p99 > cfg.MaxP99 {
		fail("command p99 %s over %s", p99, cfg.MaxP99)
	}
	if !cfg.SkipActivityCheck {
		checkActivity(cfg, rep, fail)
	}
	if rep.Baseline != nil {
		checkResources(cfg, rep, fail, resource)
	}
	rep.Pass = len(rep.Failures) == 0
}

func checkActivity(cfg *Config, rep *Report, fail func(string, ...any)) {
	ok := func(kind string) int64 { return rep.Outcomes[kind][OutcomeOK] }
	need := func(what string, got int64) {
		if got == 0 {
			fail("no %s during the run", what)
		}
	}
	need("successful joins", ok("join"))
	if cfg.has("skipper") > 0 {
		need("successful skips", ok("skip"))
	}
	if cfg.has("lemming") > 0 {
		need("successful requests", ok("request"))
	}
	if cfg.has("voter") > 0 {
		need("polls started", rep.Counters["polls_started"])
	}
	if cfg.has("voter") > 1 {
		need("poll votes", ok("vote")+rep.Counters["polls_joined"])
	}
	if cfg.has("flapper") > 0 {
		need("resumed joins", rep.Counters["resumes"])
		need("flaps", rep.Counters["flaps"])
	}
	if cfg.has("auditor") > 0 {
		need("matching audits", rep.Counters["audits_matched"])
	}
}

func checkResources(cfg *Config, rep *Report, fail, resource func(string, ...any)) {
	base := rep.Baseline
	if len(rep.Samples) == 0 {
		fail("no profile samples were taken under load; run longer than -sample-every")
	}
	if len(rep.MonitorErrors) > 0 {
		fail("profile monitoring failed %d time(s): %s", len(rep.MonitorErrors), rep.MonitorErrors[0])
	}
	if limit := base.Goroutines + cfg.GoroutineSlack; rep.Settled > limit {
		fail("goroutine leak: %d after the bots left, baseline %d (+%d allowed)", rep.Settled, base.Goroutines, cfg.GoroutineSlack)
	}
	var peakG, peakH int64
	for _, s := range rep.Samples {
		peakG, peakH = max(peakG, s.Goroutines), max(peakH, s.HeapInuse)
	}
	if limit := base.Goroutines + int64(cfg.Bots())*cfg.GoroutinesPerBot; peakG > limit {
		resource("goroutines peaked at %d, over %d (baseline %d + %d per bot)", peakG, limit, base.Goroutines, cfg.GoroutinesPerBot)
	}
	if cfg.MaxHeapMiB > 0 && peakH > cfg.MaxHeapMiB<<20 {
		resource("heap in use peaked at %d MiB, over %d MiB", peakH>>20, cfg.MaxHeapMiB)
	}
	if growth, ok := heapGrowth(rep.Samples, rep.Started.Add(cfg.Ramp)); ok && cfg.MaxHeapGrowth > 0 && growth > cfg.MaxHeapGrowth {
		resource("heap in use grew %.2f× from the first to the last quarter of the run (limit %.2f×)", growth, cfg.MaxHeapGrowth)
	}
}

// heapGrowth compares mean heap in use over the last quarter of samples taken after warm with the first quarter.
func heapGrowth(samples []Sample, warm time.Time) (float64, bool) {
	var steady []Sample
	for _, s := range samples {
		if s.At.After(warm) {
			steady = append(steady, s)
		}
	}
	q := len(steady) / 4
	if q < 2 {
		return 0, false
	}
	mean := func(ss []Sample) float64 {
		var sum float64
		for _, s := range ss {
			sum += float64(s.HeapInuse)
		}
		return sum / float64(len(ss))
	}
	first := mean(steady[:q])
	if first == 0 {
		return 0, false
	}
	return mean(steady[len(steady)-q:]) / first, true
}

func waitHealthy(ctx context.Context, base string) error {
	var last error
	for {
		if last = checkHealthy(ctx, base); last == nil {
			return nil
		}
		if !sleep(ctx, 250*time.Millisecond) {
			return fmt.Errorf("server not healthy: %w", last)
		}
	}
}

func checkHealthy(ctx context.Context, base string) error {
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, strings.TrimSuffix(base, "/")+"/healthz", nil)
	if err != nil {
		return err
	}
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return err
	}
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("/healthz: %s", resp.Status)
	}
	return nil
}

func writeJSON(path string, v any) error {
	data, err := json.MarshalIndent(v, "", "  ")
	if err != nil {
		return err
	}
	return os.WriteFile(path, data, 0o644)
}

// Summary writes a human-readable account of the report.
func (r *Report) Summary(w io.Writer) {
	fmt.Fprintf(w, "kookbot: %s, %d tracks, seed %d\n", r.Finished.Sub(r.Started).Round(time.Second), r.Tracks, r.Seed)
	for _, kind := range slices.Sorted(maps.Keys(r.Outcomes)) {
		var parts []string
		for _, o := range slices.Sorted(maps.Keys(r.Outcomes[kind])) {
			parts = append(parts, fmt.Sprintf("%s=%d", o, r.Outcomes[kind][o]))
		}
		l := r.Latency[kind]
		fmt.Fprintf(w, "  %-11s %s  p50 %.1fms p99 %.1fms max %.1fms\n", kind, strings.Join(parts, " "), l.P50, l.P99, l.Max)
	}
	fmt.Fprintf(w, "  all commands: %d answered, p99 %.1fms\n", r.All.Count, r.All.P99)
	for _, k := range slices.Sorted(maps.Keys(r.Counters)) {
		fmt.Fprintf(w, "  %s: %d\n", k, r.Counters[k])
	}
	if r.Baseline != nil {
		var peakG, peakH int64
		for _, s := range r.Samples {
			peakG, peakH = max(peakG, s.Goroutines), max(peakH, s.HeapInuse)
		}
		fmt.Fprintf(w, "  goroutines: baseline %d, peak %d, settled %d; heap in use: baseline %d MiB, peak %d MiB\n",
			r.Baseline.Goroutines, peakG, r.Settled, r.Baseline.HeapInuse>>20, peakH>>20)
	}
	for _, v := range r.Violations {
		fmt.Fprintf(w, "  violation %s [%s]: %s\n", v.Kind, v.Bot, v.Detail)
	}
	for _, a := range r.Advisories {
		fmt.Fprintf(w, "  advisory: %s\n", a)
	}
	for _, f := range r.Failures {
		fmt.Fprintf(w, "  FAIL: %s\n", f)
	}
	if r.Pass {
		fmt.Fprintln(w, "kookbot: PASS")
	} else {
		fmt.Fprintln(w, "kookbot: FAIL")
	}
}
