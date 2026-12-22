package main

import (
	"bytes"
	"context"
	"errors"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"testing/fstest"
	"time"

	"github.com/prometheus/client_golang/prometheus/testutil"

	"github.com/jpmarr/kookbox/internal/store"
)

func TestBackupFromEnv(t *testing.T) {
	cfg, err := backupFromEnv(fakeEnv{}.env(), "/data")
	if err != nil {
		t.Fatal(err)
	}
	if !cfg.enabled || cfg.dir != filepath.Join("/data", "backups") || cfg.hour != 3 || cfg.minute != 30 || cfg.keep != 7 {
		t.Fatalf("defaults %+v", cfg)
	}
	cfg, err = backupFromEnv(fakeEnv{"KOOKBOX_BACKUP": "0", "KOOKBOX_BACKUP_DIR": "/b", "KOOKBOX_BACKUP_AT": "23:05", "KOOKBOX_BACKUP_KEEP": "2"}.env(), "/data")
	if err != nil {
		t.Fatal(err)
	}
	if cfg.enabled || cfg.dir != "/b" || cfg.hour != 23 || cfg.minute != 5 || cfg.keep != 2 {
		t.Fatalf("overrides %+v", cfg)
	}
	for _, bad := range []fakeEnv{{"KOOKBOX_BACKUP_AT": "25:00"}, {"KOOKBOX_BACKUP_AT": "3am"}, {"KOOKBOX_BACKUP_KEEP": "0"}, {"KOOKBOX_BACKUP_KEEP": "x"}} {
		if _, err := backupFromEnv(bad.env(), "/data"); err == nil {
			t.Errorf("%v accepted", bad)
		}
	}
}

func TestBackupNext(t *testing.T) {
	london, err := time.LoadLocation("Europe/London")
	if err != nil {
		t.Fatal(err)
	}
	cfg := backupConfig{hour: 3, minute: 30, loc: london}
	at := func(s string) time.Time {
		t.Helper()
		v, err := time.ParseInLocation("2006-01-02 15:04", s, london)
		if err != nil {
			t.Fatal(err)
		}
		return v
	}
	for _, tc := range []struct{ now, want string }{
		{"2026-12-18 01:00", "2026-12-18 03:30"},
		{"2026-12-18 03:30", "2026-12-19 03:30"},
		{"2026-12-18 22:00", "2026-12-19 03:30"},
		{"2027-03-27 12:00", "2027-03-28 03:30"},
	} {
		if got := cfg.next(at(tc.now)); !got.Equal(at(tc.want)) {
			t.Errorf("next(%s) = %v, want %s", tc.now, got.In(london), tc.want)
		}
	}

	gap := backupConfig{hour: 1, minute: 30, loc: london}
	now := at("2027-03-27 12:00")
	got := gap.next(now)
	if !got.After(now) || got.Sub(now) > 24*time.Hour {
		t.Errorf("next across the spring-forward gap = %v", got.In(london))
	}
}

func TestPruneBackupsKeepsNewestAndIgnoresOthers(t *testing.T) {
	dir := t.TempDir()
	names := []string{"kookbox-20261201-033000.db", "kookbox-20261202-033000.db", "kookbox-20261203-033000.db", "notes.txt", "kookbox.db"}
	for _, n := range names {
		if err := os.WriteFile(filepath.Join(dir, n), nil, 0o600); err != nil {
			t.Fatal(err)
		}
	}
	if err := pruneBackups(dir, 2); err != nil {
		t.Fatal(err)
	}
	var left []string
	entries, _ := os.ReadDir(dir)
	for _, e := range entries {
		left = append(left, e.Name())
	}
	want := []string{"kookbox-20261202-033000.db", "kookbox-20261203-033000.db", "kookbox.db", "notes.txt"}
	if !slices.Equal(left, want) {
		t.Fatalf("left %v, want %v", left, want)
	}
}

type failingBackupper struct{}

func (failingBackupper) Backup(context.Context, string) error { return errors.New("disk full") }

func TestBackupSchedulerOnce(t *testing.T) {
	dir := t.TempDir()
	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "kookbox.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = st.Close() }()
	clock := time.Date(2026, 12, 18, 3, 30, 0, 0, time.UTC)
	b := &backupScheduler{cfg: backupConfig{dir: dir, keep: 1, loc: time.UTC}, st: st, log: discard(), now: func() time.Time { return clock }}
	if err := b.once(t.Context()); err != nil {
		t.Fatal(err)
	}
	clock = clock.Add(24 * time.Hour)
	if err := b.once(t.Context()); err != nil {
		t.Fatal(err)
	}
	entries, _ := os.ReadDir(dir)
	if len(entries) != 1 || entries[0].Name() != "kookbox-20261219-033000.db" {
		t.Fatalf("backups %v", entries)
	}
	if got := testutil.ToFloat64(backupLastSuccess); got != float64(clock.Unix()) {
		t.Errorf("last success %v", got)
	}

	failures := testutil.ToFloat64(backupFailures)
	b.st = failingBackupper{}
	if err := b.once(t.Context()); err == nil {
		t.Fatal("want failure")
	}
	if got := testutil.ToFloat64(backupFailures); got != failures+1 {
		t.Errorf("failures %v, want %v", got, failures+1)
	}
}

func TestBackupSchedulerRunsAtTheSlotAndStops(t *testing.T) {
	clock := time.Date(2026, 12, 18, 1, 0, 0, 0, time.UTC)
	fire := make(chan time.Time)
	waited := make(chan time.Duration, 1)
	ran := make(chan string, 1)
	b := &backupScheduler{
		cfg: backupConfig{dir: t.TempDir(), hour: 3, minute: 30, keep: 1, loc: time.UTC},
		st:  backupFunc(func(_ context.Context, dest string) error { ran <- dest; return nil }),
		log: discard(), now: func() time.Time { return clock },
		after: func(d time.Duration) <-chan time.Time { waited <- d; return fire },
	}
	ctx, cancel := context.WithCancel(t.Context())
	done := make(chan struct{})
	go func() { defer close(done); b.run(ctx) }()
	if d := <-waited; d != 150*time.Minute {
		t.Fatalf("waited %v, want 2h30m", d)
	}
	clock = clock.Add(150 * time.Minute)
	fire <- clock
	if dest := <-ran; filepath.Base(dest) != "kookbox-20261218-033000.db" {
		t.Fatalf("dest %s", dest)
	}
	<-waited
	cancel()
	<-done
}

type backupFunc func(context.Context, string) error

func (f backupFunc) Backup(ctx context.Context, dest string) error { return f(ctx, dest) }

func TestAdminBackup(t *testing.T) {
	for _, k := range []string{"KOOKBOX_BACKUP_DIR", "KOOKBOX_BACKUP_AT", "KOOKBOX_BACKUP_KEEP"} {
		t.Setenv(k, "")
	}
	dataDir := t.TempDir()
	path := filepath.Join(dataDir, "kookbox.db")
	st, err := store.Open(t.Context(), path)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = st.Close() }()

	dest := filepath.Join(t.TempDir(), "snap.db")
	var out bytes.Buffer
	if err := admin(t.Context(), []string{"backup", dest}, &out, ":0", dataDir); err != nil {
		t.Fatal(err)
	}
	if strings.TrimSpace(out.String()) != dest {
		t.Fatalf("printed %q", out.String())
	}
	if _, err := os.Stat(dest); err != nil {
		t.Fatal(err)
	}
	if err := admin(t.Context(), []string{"backup", path}, io.Discard, ":0", dataDir); err == nil {
		t.Fatal("backed up over the live database")
	}
	out.Reset()
	if err := admin(t.Context(), []string{"backup"}, &out, ":0", dataDir); err != nil {
		t.Fatal(err)
	}
	if got := strings.TrimSpace(out.String()); filepath.Dir(got) != filepath.Join(dataDir, "backups") || !backupName.MatchString(filepath.Base(got)) {
		t.Fatalf("default dest %q", got)
	}
}

func TestNewLogger(t *testing.T) {
	var buf bytes.Buffer
	l, err := newLogger(fakeEnv{"KOOKBOX_LOG_FORMAT": "json", "KOOKBOX_LOG_LEVEL": "warn"}.env(), &buf)
	if err != nil {
		t.Fatal(err)
	}
	l.Info("hidden")
	l.Warn("shown")
	if s := buf.String(); strings.Contains(s, "hidden") || !strings.HasPrefix(s, `{"time"`) {
		t.Fatalf("output %q", s)
	}
	for _, bad := range []fakeEnv{{"KOOKBOX_LOG_FORMAT": "xml"}, {"KOOKBOX_LOG_LEVEL": "loud"}} {
		if _, err := newLogger(bad.env(), io.Discard); err == nil {
			t.Errorf("%v accepted", bad)
		}
	}
}

func TestHealthzReportsUnreachableDatabase(t *testing.T) {
	mux, _ := newMux(fstest.MapFS{}, "dev", options{ping: func(context.Context) error { return errors.New("secret detail") }})
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/healthz", nil))
	if rec.Code != http.StatusServiceUnavailable || strings.Contains(rec.Body.String(), "secret") || !strings.Contains(rec.Body.String(), `"unavailable"`) {
		t.Fatalf("%d %s", rec.Code, rec.Body)
	}
}

func TestHealthcheck(t *testing.T) {
	status := http.StatusOK
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/healthz" {
			http.NotFound(w, r)
			return
		}
		w.WriteHeader(status)
	}))
	defer srv.Close()
	_, port, _ := net.SplitHostPort(srv.Listener.Addr().String())
	if err := healthcheck(t.Context(), ":"+port); err != nil {
		t.Fatal(err)
	}
	status = http.StatusServiceUnavailable
	if err := healthcheck(t.Context(), "0.0.0.0:"+port); err == nil {
		t.Fatal("503 passed")
	}
	if err := healthcheck(t.Context(), "nonsense"); err == nil {
		t.Fatal("bad addr passed")
	}
}

func TestServeMetrics(t *testing.T) {
	stop, err := serveMetrics(t.Context(), discard(), "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	stop()
	if _, err := serveMetrics(t.Context(), discard(), "not-an-addr"); err == nil {
		t.Fatal("bad addr accepted")
	}
}

func TestMetricsRegistry(t *testing.T) {
	reg := metricsRegistry("v9")
	mfs, err := reg.Gather()
	if err != nil {
		t.Fatal(err)
	}
	var names []string
	for _, mf := range mfs {
		names = append(names, mf.GetName())
	}
	for _, want := range []string{"kookbox_build_info", "kookbox_backup_failures_total", "kookbox_backup_last_success_timestamp_seconds", "go_goroutines"} {
		if !slices.Contains(names, want) {
			t.Errorf("missing %s in %v", want, names)
		}
	}
}
