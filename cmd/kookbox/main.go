// Command kookbox runs the kookbox server.
package main

import (
	"cmp"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io/fs"
	"log/slog"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"os"
	"os/signal"
	"path"
	"path/filepath"
	"strings"
	"sync/atomic"
	"syscall"
	"time"
	_ "time/tzdata"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/library"
	"github.com/jpmarr/kookbox/internal/mixer"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/local"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/web"
)

var version = "dev"

func main() {
	logger, err := newLogger(osEnv, os.Stderr)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(2)
	}
	slog.SetDefault(logger)
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	addr, dataDir := envOr("KOOKBOX_ADDR", ":8080"), envOr("KOOKBOX_DATA", "data")
	switch {
	case len(os.Args) > 1 && os.Args[1] == "admin":
		err = admin(ctx, os.Args[2:], os.Stdout, addr, dataDir)
	case len(os.Args) > 1 && os.Args[1] == "healthcheck":
		err = healthcheck(ctx, addr)
	default:
		err = run(ctx, logger, addr, dataDir)
	}
	stop()
	if err != nil {
		logger.Error("kookbox stopped", "err", err)
		os.Exit(1)
	}
}

func run(ctx context.Context, logger *slog.Logger, addr, dataDir string) (err error) {
	opts, err := optionsFromEnv(addr)
	if err != nil {
		return err
	}
	remote, err := subsonicFromEnv(osEnv, lookBinary(logger, "KOOKBOX_FFMPEG", "ffmpeg"), logger)
	if err != nil {
		return err
	}
	spotifyCfg, err := spotifyFromEnv(osEnv, addr)
	if err != nil {
		return err
	}
	backups, err := backupFromEnv(osEnv, dataDir)
	if err != nil {
		return err
	}
	if metricsAddr := osEnv.get("KOOKBOX_METRICS_ADDR"); metricsAddr != "" {
		stopMetrics, err := serveMetrics(ctx, logger, metricsAddr)
		if err != nil {
			return err
		}
		defer stopMetrics()
	}
	if pprofAddr := osEnv.get("KOOKBOX_PPROF_ADDR"); pprofAddr != "" {
		stopPprof, err := servePprof(ctx, logger, pprofAddr)
		if err != nil {
			return err
		}
		defer stopPprof()
	}
	st, err := store.Open(ctx, filepath.Join(dataDir, "kookbox.db"))
	if err != nil {
		if ctx.Err() != nil {
			return nil
		}
		return err
	}
	defer func() { err = errors.Join(err, st.Close()) }()
	logger.Info("database ready", "dir", dataDir, "schema", st.SchemaVersion)
	opts.ping = st.DB.PingContext
	if backups.enabled {
		b := &backupScheduler{cfg: backups, st: st, log: logger.With("component", "backup"), now: time.Now, after: time.After}
		backupCtx, cancel := context.WithCancel(ctx)
		done := make(chan struct{})
		go func() { defer close(done); b.run(backupCtx) }()
		defer func() { cancel(); <-done }()
		logger.Info("nightly backups on", "dir", backups.dir, "at", fmt.Sprintf("%02d:%02d", backups.hour, backups.minute), "keep", backups.keep)
	}

	files := web.Dist()
	if opts.devProxy == nil && !web.HasClient(files) {
		logger.Warn("web client not embedded; run make build")
	}
	defaultRoom, err := st.EnsureRoom(ctx, room.DefaultSlug, "Main")
	if err != nil {
		return err
	}
	if opts.devAuth {
		logger.Warn("dev auth enabled: anyone can sign in with any name and owns every room")
	}
	httpsLn := startHTTPSName(ctx, logger, &opts, dataDir)
	if httpsLn != nil {
		defer func() { _ = httpsLn.Close() }()
	}
	logJoin(logger, opts)
	authn, err := auth.New(ctx, auth.Config{
		Store: st, DevAuth: opts.devAuth, TrustedProxies: opts.trustedProxies, Logger: logger,
		PublicURL: opts.publicURL, JoinURL: opts.join, HTTPSName: opts.httpsJoin, DisablePasskeys: opts.disablePasskeys,
	})
	if err != nil {
		return err
	}
	if authn.PasskeysEnabled() {
		logger.Info("passkeys enabled; each is bound to the address it was made on (KOOKBOX_PUBLIC_URL or the https name)", "url", opts.publicURL)
	} else if !opts.disablePasskeys {
		logger.Info("passkeys off: KOOKBOX_PUBLIC_URL must be https on a hostname, or http://localhost", "url", opts.publicURL)
	}
	go authn.Sweep(ctx)
	if token, ok, err := authn.Bootstrap(ctx, defaultRoom.ID, opts.forceBootstrap); err != nil {
		return err
	} else if ok {
		path := auth.JoinPath(token)
		scan, here := ownerLinks(opts, path)
		args := []any{"url", scan}
		if here != "" {
			args = append(args, "on_this_computer", here)
		}
		logger.Warn("open this single-use link within 30 minutes to become the owner", args...)
		if !strings.EqualFold(osEnv.get("KOOKBOX_LOG_FORMAT"), "json") {
			printLink(os.Stderr, opts, path)
		}
	}
	opts.auth = authn

	var rooms atomic.Pointer[room.Registry]
	stopLibrary, err := startLibrary(ctx, logger, st, func() {
		if r := rooms.Load(); r != nil {
			r.LibraryChanged()
		}
	}, func(a library.Additions) {
		if r := rooms.Load(); r != nil {
			r.MusicAdded(&kookboxv1.MusicAdded{Tracks: uint32(a.Tracks), Album: validUTF8(a.Album), Artist: validUTF8(a.Artist)})
		}
	})
	if err != nil {
		return err
	}
	defer stopLibrary()

	streams := mixer.NewStreams()
	context.AfterFunc(ctx, streams.Close)
	var remoteSources []source.MusicSource
	for _, src := range remote {
		go func() { _ = src.Probe(ctx) }()
		remoteSources = append(remoteSources, src)
	}
	if !spotifyCfg.key.Valid() {
		if spotifyCfg.key, err = secretKeyFromDir(dataDir, logger); err != nil {
			return err
		}
	}
	spotifyCfg.public, _ = url.Parse(opts.publicURL)
	spot, err := newSpotifyService(ctx, spotifyCfg, st, authn, authn.Access().ForRoom, logger.With("source", "spotify"), func() {
		if r := rooms.Load(); r != nil {
			r.LibraryChanged()
		}
	})
	if err != nil {
		return err
	}
	opts.spotify = spot.handler()
	opts.sources = &sourceStatuses{auth: authn, roots: musicRoots(), subsonic: remote, spotify: spot.acct.Status, log: logger}
	if spot.clientID() != "" {
		logger.Info("spotify enabled; link it under Admin > Spotify account", "redirect_uri", spotifyCfg.redirect.String())
	} else {
		logger.Info("spotify not set up; the server owner can enter a client ID under Admin > Spotify account", "redirect_uri", spotifyCfg.redirect.String())
	}
	cat := newCatalog(st, logger, local.New(st, ""), remoteSources, spot)
	cat.art = newArtFiller(st, cat.playableIn, logger.With("component", "artwork"))
	speaker := &speakers{auth: authn, st: st, stream: opts.streamURL(authn), candidates: opts.speakerCandidates, log: logger.With("component", "speakers")}
	opts.speakers = speaker.handler()
	reg, stopRooms, err := startRooms(ctx, logger, st, streams, authn.Access(), authn.UserBanned, cat, spot, speaker)
	if err != nil {
		return err
	}
	defer stopRooms()
	defer authn.OnMemberChange(reg.MemberChanged)()
	defer authn.OnProfileChange(reg.ProfileChanged)()
	rooms.Store(reg)
	reg.LibraryChanged()
	cat.art.notify = reg.ArtChanged
	artCtx, stopArt := context.WithCancel(ctx)
	artDone := make(chan struct{})
	go func() { defer close(artDone); cat.art.run(artCtx) }()
	defer func() { stopArt(); <-artDone }()
	opts.hub = reg
	searcher := &sourceSearcher{lib: local.New(st, ""), cat: cat, access: authn.Access(), roomID: authn.RoomID, users: st, cache: newSearchCache(), limits: reg.Limit}
	opts.searcher, opts.browser = searcher, searcher
	opts.rater = &rater{st: st, access: authn.Access(), roomID: authn.RoomID, log: logger, now: time.Now}
	opts.charter = &charter{st: st, access: authn.Access(), log: logger}
	opts.tagger = &tagger{st: st, access: authn.Access(), changed: reg.TagsChanged, log: logger, now: time.Now}
	spot.imports.listingsChanged = reg.TagsChanged
	opts.art = authn.MemberGate(newSourceSet(st, cat.sources...).serveArt(logger))
	opts.pictures = authn.MemberGate(authn.PictureHandler())

	ln, err := net.Listen("tcp", addr)
	if err != nil {
		return err
	}
	mux, gw := newMux(files, version, opts)
	streams.Register(mux, authn.StreamGate(authn.RoomID))
	lns := []net.Listener{ln}
	if httpsLn != nil {
		lns = append(lns, httpsLn)
	}
	return serve(ctx, logger, mux, gw.Shutdown, lns...)
}

func serve(ctx context.Context, logger *slog.Logger, handler http.Handler, onShutdown func(context.Context) error, lns ...net.Listener) error {
	srv := &http.Server{
		Handler:           handler,
		ReadHeaderTimeout: 10 * time.Second,
	}

	errc := make(chan error, len(lns))
	for _, ln := range lns {
		go func() { errc <- srv.Serve(ln) }()
		logger.Info("kookbox listening", "addr", ln.Addr().String(), "version", version)
	}

	select {
	case err := <-errc:
		_ = srv.Close()
		return err
	case <-ctx.Done():
	}

	shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	hookErr := make(chan error, 1)
	go func() { hookErr <- onShutdown(shutdownCtx) }()
	if err := errors.Join(srv.Shutdown(shutdownCtx), <-hookErr); err != nil {
		return err
	}
	for range lns {
		if err := <-errc; !errors.Is(err, http.ErrServerClosed) {
			return err
		}
	}
	return nil
}

type options struct {
	hub             gateway.Hub
	searcher        gateway.Searcher
	browser         gateway.Browser
	rater           *rater
	tagger          *tagger
	charter         gateway.Charter
	art             http.Handler
	pictures        http.Handler
	spotify         http.Handler
	sources         http.Handler
	speakers        http.Handler
	auth            *auth.Service
	ping            func(context.Context) error
	devAuth         bool
	devProxy        *url.URL
	allowedOrigins  []string
	lanIP           func() (netip.Addr, bool)
	nameLANIP       func() (netip.Addr, bool)
	port            string
	forceBootstrap  bool
	disablePasskeys bool
	publicURL       string
	joinURL         string
	lanURL          string
	httpsJoin       func() string
	nameService     string
	httpsAddr       string
	trustedProxies  []netip.Prefix
}

func optionsFromEnv(addr string) (options, error) {
	opts := options{
		devAuth:         os.Getenv("KOOKBOX_DEV_AUTH") == "1",
		forceBootstrap:  os.Getenv("KOOKBOX_BOOTSTRAP") == "1",
		disablePasskeys: os.Getenv("KOOKBOX_PASSKEYS") == "0",
		publicURL:       os.Getenv("KOOKBOX_PUBLIC_URL"),
		joinURL:         os.Getenv("KOOKBOX_JOIN_URL"),
		lanURL:          strings.TrimSuffix(os.Getenv("KOOKBOX_LAN_URL"), "/"),
		httpsAddr:       envOr("KOOKBOX_HTTPS_ADDR", ":8443"),
	}
	svc := os.Getenv("KOOKBOX_NAME_SERVICE")
	if svc == "" && plainInstall(addr, opts) {
		svc = "https://api.kookbox.direct"
	}
	if svc != "" && svc != "off" {
		if u, err := url.Parse(svc); err != nil || u.Host == "" || (u.Scheme != "https" && (u.Scheme != "http" || !isLocalhost(svc))) {
			return opts, fmt.Errorf("KOOKBOX_NAME_SERVICE: want off, https://host or http://localhost:port, got %q", svc)
		}
		opts.nameService = svc
	}
	auto, err := hostLANIP(os.Getenv("KOOKBOX_LAN_IP"))
	if err != nil {
		return opts, err
	}
	opts.nameLANIP = auto
	opts.port, opts.lanIP = lanAddr(addr, auto)
	if opts.publicURL == "" {
		opts.publicURL = "http://localhost:" + opts.port
	}
	for _, kv := range [][2]string{{"KOOKBOX_PUBLIC_URL", opts.publicURL}, {"KOOKBOX_JOIN_URL", cmp.Or(opts.joinURL, opts.publicURL)}} {
		if !isOrigin(kv[1]) {
			return opts, fmt.Errorf("%s: want http(s)://host[:port], got %q", kv[0], kv[1])
		}
	}
	if opts.lanURL != "" && (!isOrigin(opts.lanURL) || !strings.HasPrefix(opts.lanURL, "http://")) {
		return opts, fmt.Errorf("KOOKBOX_LAN_URL: want http://host[:port], got %q", opts.lanURL)
	}
	proxies, err := auth.ParseProxies(os.Getenv("KOOKBOX_TRUSTED_PROXIES"))
	if err != nil {
		return opts, fmt.Errorf("KOOKBOX_TRUSTED_PROXIES: %w", err)
	}
	opts.trustedProxies = proxies
	if raw := os.Getenv("KOOKBOX_DEV_PROXY"); raw != "" {
		u, err := url.Parse(raw)
		if err != nil || (u.Scheme != "http" && u.Scheme != "https") || u.Host == "" {
			return opts, fmt.Errorf("KOOKBOX_DEV_PROXY: want http(s)://host:port, got %q", raw)
		}
		opts.devProxy = u
	}
	origins, err := gateway.ParseOrigins(os.Getenv("KOOKBOX_ALLOWED_ORIGINS"))
	if err != nil {
		return opts, fmt.Errorf("KOOKBOX_ALLOWED_ORIGINS: %w", err)
	}
	opts.allowedOrigins = origins
	return opts, nil
}

func newMux(files fs.FS, version string, opts options) (*http.ServeMux, *gateway.Gateway) {
	var authn gateway.Authenticator = auth.Deny{}
	var revocations gateway.Revocations
	mux := http.NewServeMux()
	if opts.auth != nil {
		authn, revocations = opts.auth, opts.auth
		mux.Handle("/api/", opts.auth.Handler())
	}
	var hub gateway.Hub = gateway.NoRooms{}
	if opts.hub != nil {
		hub = opts.hub
	}
	gw := gateway.New(gateway.Config{
		Hub:            hub,
		Searcher:       opts.searcher,
		Browser:        opts.browser,
		Rater:          opts.rater.service(),
		Tagger:         opts.tagger.service(),
		Charter:        opts.charter,
		Projector:      opts.rater.projectorFunc(),
		Auth:           authn,
		Revocations:    revocations,
		AllowedOrigins: opts.allowedOrigins,
		BuildID:        web.BuildID(files),
	})
	mux.Handle("GET /ws", gw)
	if opts.art != nil {
		mux.Handle("GET /art/{source}/{id}", opts.art)
	}
	if opts.pictures != nil {
		mux.Handle("GET /avatar/{hash}", opts.pictures)
	}
	if opts.spotify != nil {
		for _, pattern := range []string{"/api/spotify", "/api/spotify/", "/api/rooms/{room}/spotify", "/api/rooms/{room}/spotify/devices"} {
			mux.Handle(pattern, opts.spotify)
		}
	}
	if opts.speakers != nil {
		mux.Handle("/api/rooms/{room}/speaker", opts.speakers)
	}
	if opts.sources != nil {
		mux.Handle("GET /api/sources", opts.sources)
	}
	mux.Handle("GET /healthz", healthz(version, opts.ping))
	var pages http.Handler
	if opts.devProxy != nil {
		pages = web.NewDevProxy(opts.devProxy)
	} else {
		pages = web.NewHandler(files)
	}
	signedOut := func(w http.ResponseWriter, r *http.Request) bool {
		if opts.auth == nil || r.Header.Get("Cookie") == "" {
			return true
		}
		_, err := opts.auth.Authenticate(w, r)
		return errors.Is(err, auth.ErrUnauthenticated)
	}
	mux.Handle("/", toLocalhost(opts.publicURL, signedOut, pages))
	return mux, gw
}

// toLocalhost moves signed-out app navigations on a loopback IP to an http://localhost public URL, the only local
// origin passkeys accept. Displays pair without passkeys, so they keep their own host.
func toLocalhost(publicURL string, signedOut func(http.ResponseWriter, *http.Request) bool, h http.Handler) http.Handler {
	pub, err := url.Parse(publicURL)
	if err != nil || pub.Scheme != "http" || !strings.EqualFold(pub.Hostname(), "localhost") {
		return h
	}
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		host := url.URL{Host: r.Host}
		if r.Method == http.MethodGet && navigation(r) && isLoopbackIP(host.Hostname()) &&
			cmp.Or(host.Port(), "80") == cmp.Or(pub.Port(), "80") && signedOut(w, r) {
			http.Redirect(w, r, "http://"+pub.Host+r.URL.RequestURI(), http.StatusTemporaryRedirect)
			return
		}
		h.ServeHTTP(w, r)
	})
}

func healthz(version string, ping func(context.Context) error) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("Cache-Control", "no-store")
		if ping != nil {
			ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
			defer cancel()
			if err := ping(ctx); err != nil {
				slog.Default().Warn("health check: database unreachable", "err", err)
				w.WriteHeader(http.StatusServiceUnavailable)
				_ = json.NewEncoder(w).Encode(map[string]string{"status": "unavailable", "version": version})
				return
			}
		}
		_ = json.NewEncoder(w).Encode(map[string]string{"status": "ok", "version": version})
	}
}

func navigation(r *http.Request) bool {
	if path.Ext(r.URL.Path) != "" || r.URL.Path == "/display" || strings.HasPrefix(r.URL.Path, "/display/") {
		return false
	}
	if mode := r.Header.Get("Sec-Fetch-Mode"); mode != "" {
		return mode == "navigate"
	}
	return strings.Contains(r.Header.Get("Accept"), "text/html")
}

func isOrigin(raw string) bool {
	u, err := url.Parse(raw)
	return err == nil && (u.Scheme == "http" || u.Scheme == "https") && u.Hostname() != "" && u.User == nil &&
		(u.Path == "" || u.Path == "/") && u.RawQuery == "" && !u.ForceQuery && u.Fragment == "" && !strings.Contains(raw, "#")
}

func plainInstall(addr string, o options) bool {
	host, port, _ := net.SplitHostPort(addr)
	_, httpsPort, _ := net.SplitHostPort(o.httpsAddr)
	return o.joinURL == "" && (o.publicURL == "" || isLocalhost(o.publicURL)) &&
		!strings.EqualFold(host, "localhost") && !isLoopbackIP(host) && port != httpsPort
}

func isLocalhost(raw string) bool {
	u, err := url.Parse(raw)
	return err == nil && (strings.EqualFold(u.Hostname(), "localhost") || isLoopbackIP(u.Hostname()))
}

func envOr(key, fallback string) string {
	if v, ok := os.LookupEnv(key); ok && v != "" {
		return v
	}
	return fallback
}
