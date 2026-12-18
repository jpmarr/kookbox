// Command kookbot soak-tests a kookbox server running with KOOKBOX_DEV_AUTH=1, using bots that speak the real protocol.
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"os/signal"
	"syscall"

	"github.com/jpmarr/kookbox/internal/kookbot"
)

const defaultMix = "lemming=30,voter=10,flapper=7,skipper=2,auditor=1"

func main() {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	code := run(ctx, os.Args[1:], os.Stdout, os.Stderr)
	stop()
	os.Exit(code)
}

func run(ctx context.Context, args []string, stdout, stderr io.Writer) int {
	cfg, err := parse(args, stderr)
	if errors.Is(err, flag.ErrHelp) {
		return 0
	}
	if err != nil {
		fmt.Fprintln(stderr, "kookbot:", err)
		return 2
	}
	rep, err := kookbot.Run(ctx, cfg, stdout)
	if rep != nil {
		rep.Summary(stdout)
	}
	switch {
	case err != nil:
		fmt.Fprintln(stderr, "kookbot:", err)
		return 2
	case !rep.Pass:
		return 1
	}
	return 0
}

func parse(args []string, stderr io.Writer) (kookbot.Config, error) {
	cfg := kookbot.Defaults()
	fs := flag.NewFlagSet("kookbot", flag.ContinueOnError)
	fs.SetOutput(stderr)
	mix := fs.String("mix", defaultMix, "bots per personality: skipper, lemming, voter, flapper, auditor")
	bots := fs.Int("bots", 0, "total bots; when set, the mix must add up to it")
	fs.StringVar(&cfg.URL, "url", "http://127.0.0.1:8080", "server base URL (dev auth must be on)")
	fs.StringVar(&cfg.ProfileURL, "profile-url", "", "KOOKBOX_PPROF_ADDR base URL; enables the goroutine and heap checks")
	fs.StringVar(&cfg.Room, "room", cfg.Room, "room slug")
	fs.DurationVar(&cfg.Duration, "duration", cfg.Duration, "how long the bots run")
	fs.DurationVar(&cfg.Ramp, "ramp", cfg.Ramp, "spread bot start-up over this long")
	fs.Uint64Var(&cfg.Seed, "seed", cfg.Seed, "random seed")
	fs.StringVar(&cfg.OutDir, "out", "", "directory for report.json and profiles")
	fs.StringVar(&cfg.PoolQuery, "pool-query", cfg.PoolQuery, "search query that finds the tracks to request")
	fs.IntVar(&cfg.MinTracks, "min-tracks", cfg.MinTracks, "wait until search finds this many tracks")
	fs.DurationVar(&cfg.ReadyTimeout, "ready-timeout", cfg.ReadyTimeout, "how long to wait for the server and library")
	fs.DurationVar(&cfg.CommandTimeout, "command-timeout", cfg.CommandTimeout, "a command unanswered for this long fails the run")
	fs.DurationVar(&cfg.AuditEvery, "audit-every", cfg.AuditEvery, "how often each auditor compares a fresh snapshot")
	fs.DurationVar(&cfg.FlapStay, "flap-stay", cfg.FlapStay, "longest a flapper stays connected")
	fs.DurationVar(&cfg.SampleEvery, "sample-every", cfg.SampleEvery, "how often to read the server's profiles")
	fs.DurationVar(&cfg.Settle, "settle", cfg.Settle, "how long goroutines may take to fall back after the bots leave")
	fs.DurationVar(&cfg.MaxP99, "p99", cfg.MaxP99, "maximum command latency p99 (0 disables)")
	fs.Int64Var(&cfg.MaxHeapMiB, "max-heap-mib", cfg.MaxHeapMiB, "maximum heap in use (0 disables)")
	fs.Float64Var(&cfg.MaxHeapGrowth, "max-heap-growth", cfg.MaxHeapGrowth, "maximum heap growth from the first to the last quarter (0 disables)")
	fs.Int64Var(&cfg.GoroutineSlack, "goroutine-slack", cfg.GoroutineSlack, "goroutines allowed above the baseline after the bots leave")
	fs.Int64Var(&cfg.GoroutinesPerBot, "goroutines-per-bot", cfg.GoroutinesPerBot, "goroutines allowed per bot during the run")
	fs.BoolVar(&cfg.AdvisoryResources, "advisory-resources", false, "report heap and peak-goroutine limits without failing")
	fs.BoolVar(&cfg.ProfileAlways, "profile-always", false, "save goroutine and heap profiles even when the run passes")
	if err := fs.Parse(args); err != nil {
		return cfg, err
	}
	if fs.NArg() > 0 {
		return cfg, fmt.Errorf("unexpected argument %q", fs.Arg(0))
	}
	var err error
	if cfg.Mix, err = kookbot.ParseMix(*mix); err != nil {
		return cfg, err
	}
	if *bots > 0 && cfg.Bots() != *bots {
		return cfg, fmt.Errorf("-mix adds up to %d bots, -bots says %d", cfg.Bots(), *bots)
	}
	if cfg.Duration <= 0 {
		return cfg, errors.New("-duration must be positive")
	}
	return cfg, nil
}
