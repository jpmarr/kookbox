package main

import (
	"fmt"
	"log/slog"
	"net/url"
	"os"
	"regexp"
	"strconv"
	"strings"

	"github.com/jpmarr/kookbox/internal/source/subsonic"
)

const subsonicEnv = "KOOKBOX_SUBSONIC"

var subsonicName = regexp.MustCompile(`^[a-z0-9][a-z0-9-]*$`)

type env struct {
	lookup   func(string) (string, bool)
	environ  func() []string
	readFile func(string) ([]byte, error)
	unset    func(string) error
}

var osEnv = env{lookup: os.LookupEnv, environ: os.Environ, readFile: os.ReadFile, unset: os.Unsetenv}

// scrubKeys removes every Subsonic API key variable, including ones for servers not listed.
func (e env) scrubKeys() {
	for _, kv := range e.environ() {
		k, _, _ := strings.Cut(kv, "=")
		if strings.HasPrefix(k, subsonicEnv+"_") && strings.HasSuffix(k, "_API_KEY") {
			_ = e.unset(k)
		}
	}
}

func (e env) get(key string) string {
	v, _ := e.lookup(key)
	return strings.TrimSpace(v)
}

// subsonicFromEnv reads KOOKBOX_SUBSONIC=name=url,… and each server's KOOKBOX_SUBSONIC_<NAME>_* settings.
// Key variables are removed from the environment afterwards so child processes never inherit them.
func subsonicFromEnv(e env, ffmpeg string, logger *slog.Logger) ([]*subsonic.Source, error) {
	defer e.scrubKeys()
	raw := e.get(subsonicEnv)
	if raw == "" {
		return nil, nil
	}
	var out []*subsonic.Source
	seen := map[string]bool{}
	n := 0
	for entry := range strings.SplitSeq(raw, ",") {
		entry = strings.TrimSpace(entry)
		if entry == "" {
			continue
		}
		n++
		name, rawURL, ok := strings.Cut(entry, "=")
		if !ok || !subsonicName.MatchString(name) {
			return nil, fmt.Errorf("%s: entry %d: want name=url with a lowercase name", subsonicEnv, n)
		}
		if seen[name] {
			return nil, fmt.Errorf("%s: server %q listed twice", subsonicEnv, name)
		}
		seen[name] = true
		cfg, err := subsonicConfig(e, name, rawURL)
		if err != nil {
			return nil, err
		}
		cfg.FFmpeg, cfg.Logger = ffmpeg, logger
		out = append(out, subsonic.New(cfg))
	}
	return out, nil
}

func subsonicConfig(e env, name, rawURL string) (subsonic.Config, error) {
	prefix := subsonicEnv + "_" + strings.ToUpper(strings.ReplaceAll(name, "-", "_")) + "_"
	cfg := subsonic.Config{Name: name, Format: e.get(prefix + "FORMAT")}
	u, err := url.Parse(strings.TrimSpace(rawURL))
	if err != nil || (u.Scheme != "http" && u.Scheme != "https") || u.Hostname() == "" || u.User != nil ||
		u.RawQuery != "" || u.ForceQuery || u.Fragment != "" || strings.Contains(rawURL, "#") {
		return cfg, fmt.Errorf("%s: server %q: want an http(s) base URL without credentials, query or fragment", subsonicEnv, name)
	}
	cfg.BaseURL = u
	key, err := subsonicKey(e, prefix+"API_KEY")
	if err != nil {
		return cfg, err
	}
	cfg.APIKey = key
	if v := e.get(prefix + "MAX_BITRATE"); v != "" {
		n, err := strconv.Atoi(v)
		if err != nil || n < 0 {
			return cfg, fmt.Errorf("%sMAX_BITRATE: want kbps ≥ 0, got %q", prefix, v)
		}
		cfg.MaxBitRate = n
	}
	switch {
	case cfg.MaxBitRate > 0 && cfg.Format == "raw":
		return cfg, fmt.Errorf("%sFORMAT=raw disables transcoding, so %sMAX_BITRATE cannot apply", prefix, prefix)
	case cfg.MaxBitRate == 0 && cfg.Format == "":
		cfg.Format = "raw"
	}
	return cfg, nil
}

func subsonicKey(e env, name string) (subsonic.Secret, error) {
	file := e.get(name + "_FILE")
	key := e.get(name)
	switch {
	case key != "" && file != "":
		return "", fmt.Errorf("set %s or %s_FILE, not both", name, name)
	case file != "":
		b, err := e.readFile(file)
		if err != nil {
			return "", fmt.Errorf("%s_FILE: %w", name, err)
		}
		key = strings.TrimSpace(string(b))
	}
	if key == "" {
		return "", fmt.Errorf("%s (or %s_FILE) is required", name, name)
	}
	return subsonic.Secret(key), nil
}
