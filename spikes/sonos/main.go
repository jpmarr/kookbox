// Command sonos is a throwaway harness for docs/spikes/sonos-upnp.md.
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"log"
	"net/http"
	"os"
	"os/signal"
	"sort"
	"time"
)

const usage = `usage:
  sonos discover [-wait 3s]
  sonos play   -speaker <ip> -url <http stream url> [-title T]
  sonos status -speaker <ip>
  sonos stop   -speaker <ip>
  sonos serve  -file <mp3> [-addr :8099] [-kbps 320] [-icy] [-fake-length]`

func main() {
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, usage)
		os.Exit(2)
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt)
	defer stop()
	if err := run(ctx, os.Args[1], os.Args[2:]); err != nil {
		var ue *UPnPError
		if errors.As(err, &ue) {
			log.Fatalf("%v (code %d)", err, ue.Code)
		}
		log.Fatal(err)
	}
}

func run(ctx context.Context, cmd string, args []string) error {
	fs := flag.NewFlagSet(cmd, flag.ExitOnError)
	speaker := fs.String("speaker", "", "speaker IP")
	url := fs.String("url", "", "http(s) stream URL reachable from the speaker")
	title := fs.String("title", "Kookbox", "station title")
	wait := fs.Duration("wait", 3*time.Second, "SSDP wait")
	file := fs.String("file", "", "MP3 file to loop")
	addr := fs.String("addr", ":8099", "listen address")
	kbps := fs.Int("kbps", 320, "file bitrate, for pacing")
	icy := fs.Bool("icy", false, "send icy-name/icy-br headers")
	fakeLen := fs.Bool("fake-length", false, "send a huge Content-Length instead of chunked encoding")
	_ = fs.Parse(args)
	sp := &Speaker{Base: "http://" + *speaker + ":1400"}

	switch cmd {
	case "discover":
		found, err := Discover(*wait)
		if err != nil {
			return err
		}
		for _, f := range found {
			model, ver, err := Describe(ctx, f.Location)
			fmt.Printf("%s\tmodel=%q version=%q server=%q err=%v\n", f.Location, model, ver, f.Server, err)
		}
		fmt.Printf("%d found\n", len(found))
	case "play":
		t0 := time.Now()
		if err := sp.PlayStream(ctx, *url, *title); err != nil {
			return err
		}
		fmt.Printf("accepted in %s; polling state\n", time.Since(t0).Round(time.Millisecond))
		for i := 0; i < 20; i++ {
			st, err := sp.Status(ctx)
			if err != nil {
				return err
			}
			fmt.Printf("+%5s %s\n", time.Since(t0).Round(100*time.Millisecond), st["CurrentTransportState"])
			time.Sleep(500 * time.Millisecond)
		}
	case "status":
		st, err := sp.Status(ctx)
		if err != nil {
			return err
		}
		keys := make([]string, 0, len(st))
		for k := range st {
			keys = append(keys, k)
		}
		sort.Strings(keys)
		for _, k := range keys {
			fmt.Printf("%s=%s\n", k, st[k])
		}
	case "stop":
		return sp.Stop(ctx)
	case "serve":
		srv := &http.Server{Addr: *addr, Handler: LiveStream(*file, StreamOpts{Kbps: *kbps, ICY: *icy, FakeLength: *fakeLen})}
		go func() { <-ctx.Done(); _ = srv.Close() }()
		log.Printf("serving %s on %s/stream.mp3", *file, *addr)
		if err := srv.ListenAndServe(); !errors.Is(err, http.ErrServerClosed) {
			return err
		}
	default:
		return fmt.Errorf("unknown command %q\n%s", cmd, usage)
	}
	return nil
}
