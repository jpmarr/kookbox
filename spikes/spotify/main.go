// Command spotify is a throwaway harness for the Spotify Connect control spike.
package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"log"
	"os"
	"os/signal"
	"path/filepath"
	"strings"
	"time"
)

const usage = `usage: go run . <command> [flags]

commands:
  auth                         one-time host consent (opens a browser)
  devices                      list Connect devices
  play   -device D -uri U      play one track on a device
  watch  -device D -uri U -strategy timer|poll -from-end 30s -after 20s
  handback -device D -uri U -rounds 3 -segment 8s
  search [query ...]           probe the result cap and pagination
`

func main() {
	if len(os.Args) < 2 {
		fmt.Fprint(os.Stderr, usage)
		os.Exit(2)
	}
	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt)
	defer cancel()
	if err := run(ctx, os.Args[1], os.Args[2:]); err != nil {
		log.Fatal(err)
	}
}

func run(ctx context.Context, cmd string, args []string) error {
	root, err := repoRoot()
	if err != nil {
		return err
	}
	envFile := filepath.Join(mainCheckout(root), ".env.local")
	for _, p := range []string{filepath.Join(root, ".env.local"), envFile} {
		if err := loadEnvFile(p); err != nil {
			return err
		}
	}
	clientID := os.Getenv("KOOKBOX_SPOTIFY_CLIENT_ID")
	if clientID == "" {
		return errors.New("KOOKBOX_SPOTIFY_CLIENT_ID is not set (env or " + envFile + ")")
	}
	key, err := secretKey(envFile)
	if err != nil {
		return err
	}
	here := filepath.Join(root, "spikes", "spotify")
	store := tokenStore{path: filepath.Join(here, "token.db"), key: key}

	resultsDir := filepath.Join(here, "results")
	if err := os.MkdirAll(resultsDir, 0o755); err != nil {
		return err
	}
	f, err := os.Create(filepath.Join(resultsDir, cmd+"-"+time.Now().Format("20060102-150405")+".jsonl"))
	if err != nil {
		return err
	}
	defer f.Close()
	rec := &recorder{enc: json.NewEncoder(f), t0: time.Now()}

	if cmd == "auth" {
		tok, err := runAuth(ctx, clientID, func(format string, a ...any) { log.Printf(format, a...) })
		if err != nil {
			return err
		}
		rec.event("authorised", map[string]any{"scope": tok.Scope, "has_refresh": tok.RefreshToken != ""})
		log.Printf("authorised; scopes: %s", tok.Scope)
		return store.save(tok)
	}

	tok, err := store.load()
	if err != nil {
		return fmt.Errorf("no stored token, run auth first: %w", err)
	}
	c := &client{clientID: clientID, store: store, tok: tok, rec: rec}
	defer func() {
		rec.event("summary", map[string]any{"api_calls": c.calls, "rate_limited": c.limited})
	}()

	fs := flag.NewFlagSet(cmd, flag.ExitOnError)
	devName := fs.String("device", "", "device name or id (default: first Computer)")
	uri := fs.String("uri", "spotify:track:4cOdK2wGLETKBW3PvgPWqT", "track URI")
	strategy := fs.String("strategy", "timer", "timer or poll")
	after := fs.Duration("after", 20*time.Second, "how long to observe after the track ends")
	fromEnd := fs.Duration("from-end", 30*time.Second, "seek to this long before the end (0 = play whole track)")
	rounds := fs.Int("rounds", 3, "handback rounds")
	segment := fs.Duration("segment", 8*time.Second, "length of each handback segment")
	ffmpeg := fs.String("ffmpeg", "ffmpeg", "ffmpeg binary")
	if err := fs.Parse(args); err != nil {
		return err
	}

	switch cmd {
	case "refresh":
		c.tok.Expiry = time.Time{}
		if _, err := c.accessToken(ctx); err != nil {
			return err
		}
		fmt.Println("refreshed; see results for rotation")
		return nil
	case "devices":
		ds, err := c.devices(ctx)
		if err != nil {
			return err
		}
		for _, d := range ds {
			rec.event("device", map[string]any{"name": d.Name, "type": d.Type, "active": d.IsActive, "has_volume": d.Volume != nil})
			fmt.Printf("%-30s %-12s active=%v id=%s\n", d.Name, d.Type, d.IsActive, d.ID)
		}
		return nil
	case "play":
		dev, err := findDevice(ctx, c, *devName)
		if err != nil {
			return err
		}
		_, lag, err := startPlayback(ctx, c, dev, *uri)
		if err != nil {
			return err
		}
		rec.event("started", map[string]any{"device": dev.Name, "start_lag_ms": lag.Milliseconds()})
		fmt.Printf("playing on %s after %v\n", dev.Name, lag.Round(time.Millisecond))
		return nil
	case "watch":
		dev, err := findDevice(ctx, c, *devName)
		if err != nil {
			return err
		}
		res, err := watchTrack(ctx, c, rec, dev, *uri, *strategy, *fromEnd, *after)
		if err != nil {
			return err
		}
		return printJSON(res)
	case "handback":
		dev, err := findDevice(ctx, c, *devName)
		if err != nil {
			return err
		}
		res, err := handback(ctx, c, rec, dev, *uri, *ffmpeg, *rounds, *segment)
		if err != nil {
			return err
		}
		return printJSON(res)
	case "search":
		queries := fs.Args()
		if len(queries) == 0 {
			queries = []string{"daft punk", "mr brightside", "dancing queen abba", "beyonce", "the"}
		}
		probes := searchProbes(ctx, c, queries)
		for _, p := range probes {
			rec.event("search", map[string]any{"query": p.Query, "limit": p.Limit, "offset": p.Offset, "status": p.Status, "items": p.Items, "total": p.Total, "error": p.Error})
		}
		return printJSON(probes)
	default:
		return fmt.Errorf("unknown command %q\n%s", cmd, strings.TrimSpace(usage))
	}
}

func printJSON(v any) error {
	enc := json.NewEncoder(os.Stdout)
	enc.SetIndent("", "  ")
	return enc.Encode(v)
}
