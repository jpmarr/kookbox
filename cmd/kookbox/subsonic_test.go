package main

import (
	"fmt"
	"os"
	"strings"
	"testing"
)

type fakeEnv map[string]string

func (f fakeEnv) env() env {
	return env{
		lookup: func(k string) (string, bool) { v, ok := f[k]; return v, ok },
		environ: func() []string {
			var out []string
			for k, v := range f {
				out = append(out, k+"="+v)
			}
			return out
		},
		readFile: func(p string) ([]byte, error) {
			if p == "/run/secrets/nd" {
				return []byte("nds_fromfile\n"), nil
			}
			return nil, os.ErrNotExist
		},
		unset: func(k string) error { delete(f, k); return nil },
	}
}

func TestSubsonicFromEnv(t *testing.T) {
	e := fakeEnv{
		"KOOKBOX_SUBSONIC":                     "home=http://nas.lan:4533, club-2=https://music.example/nd/",
		"KOOKBOX_SUBSONIC_HOME_API_KEY":        "nds_home",
		"KOOKBOX_SUBSONIC_HOME_FORMAT":         "mp3",
		"KOOKBOX_SUBSONIC_HOME_MAX_BITRATE":    "320",
		"KOOKBOX_SUBSONIC_CLUB_2_API_KEY_FILE": "/run/secrets/nd",
		"KOOKBOX_SUBSONIC_STALE_API_KEY":       "nds_unused",
	}
	srcs, err := subsonicFromEnv(e.env(), "/usr/bin/ffmpeg", discard())
	if err != nil {
		t.Fatal(err)
	}
	if len(srcs) != 2 || srcs[0].ID() != "subsonic:home" || srcs[1].ID() != "subsonic:club-2" {
		t.Fatalf("sources: %v", srcs)
	}
	for k := range e {
		if strings.HasSuffix(k, "_API_KEY") {
			t.Errorf("%s left in the environment", k)
		}
	}
	if s := fmt.Sprintf("%v %+v %#v", srcs[0], srcs[0], srcs[0]); strings.Contains(s, "nds_home") {
		t.Errorf("source formats with its key: %s", s)
	}
}

func TestSubsonicFromEnvErrors(t *testing.T) {
	for name, e := range map[string]fakeEnv{
		"bad name":            {"KOOKBOX_SUBSONIC": "Home=http://x", "KOOKBOX_SUBSONIC_HOME_API_KEY": "k"},
		"no url":              {"KOOKBOX_SUBSONIC": "home", "KOOKBOX_SUBSONIC_HOME_API_KEY": "k"},
		"bad scheme":          {"KOOKBOX_SUBSONIC": "home=ftp://x", "KOOKBOX_SUBSONIC_HOME_API_KEY": "k"},
		"credentials":         {"KOOKBOX_SUBSONIC": "home=http://u:p@x", "KOOKBOX_SUBSONIC_HOME_API_KEY": "k"},
		"query":               {"KOOKBOX_SUBSONIC": "home=http://x/?apiKey=k", "KOOKBOX_SUBSONIC_HOME_API_KEY": "k"},
		"empty query":         {"KOOKBOX_SUBSONIC": "home=http://x/?", "KOOKBOX_SUBSONIC_HOME_API_KEY": "k"},
		"fragment":            {"KOOKBOX_SUBSONIC": "home=http://x/#/library", "KOOKBOX_SUBSONIC_HOME_API_KEY": "k"},
		"no hostname":         {"KOOKBOX_SUBSONIC": "home=http://:4533", "KOOKBOX_SUBSONIC_HOME_API_KEY": "k"},
		"duplicate":           {"KOOKBOX_SUBSONIC": "home=http://x,home=http://y", "KOOKBOX_SUBSONIC_HOME_API_KEY": "k"},
		"missing key":         {"KOOKBOX_SUBSONIC": "home=http://x"},
		"both keys":           {"KOOKBOX_SUBSONIC": "home=http://x", "KOOKBOX_SUBSONIC_HOME_API_KEY": "k", "KOOKBOX_SUBSONIC_HOME_API_KEY_FILE": "/run/secrets/nd"},
		"bad key file":        {"KOOKBOX_SUBSONIC": "home=http://x", "KOOKBOX_SUBSONIC_HOME_API_KEY_FILE": "/nope"},
		"bad bitrate":         {"KOOKBOX_SUBSONIC": "home=http://x", "KOOKBOX_SUBSONIC_HOME_API_KEY": "k", "KOOKBOX_SUBSONIC_HOME_MAX_BITRATE": "-1"},
		"nonnum bitrate":      {"KOOKBOX_SUBSONIC": "home=http://x", "KOOKBOX_SUBSONIC_HOME_API_KEY": "k", "KOOKBOX_SUBSONIC_HOME_MAX_BITRATE": "fast"},
		"raw and cap":         {"KOOKBOX_SUBSONIC": "home=http://x", "KOOKBOX_SUBSONIC_HOME_API_KEY": "k", "KOOKBOX_SUBSONIC_HOME_FORMAT": "raw", "KOOKBOX_SUBSONIC_HOME_MAX_BITRATE": "128"},
		"bad name with creds": {"KOOKBOX_SUBSONIC": "Home=https://user:nds_fromfile@nas/", "KOOKBOX_SUBSONIC_HOME_API_KEY": "k"},
	} {
		t.Run(name, func(t *testing.T) {
			if _, err := subsonicFromEnv(e.env(), "", discard()); err == nil {
				t.Fatal("want error")
			} else if strings.Contains(err.Error(), "nds_fromfile") {
				t.Fatalf("error leaks a key: %v", err)
			}
			if _, ok := e["KOOKBOX_SUBSONIC_HOME_API_KEY"]; ok {
				t.Error("key left in the environment after a config error")
			}
		})
	}
	srcs, err := subsonicFromEnv(fakeEnv{}.env(), "", discard())
	if err != nil || srcs != nil {
		t.Fatalf("unset: %v %v", srcs, err)
	}
}

func TestSubsonicFormatDefaults(t *testing.T) {
	for _, tc := range []struct {
		format, bitrate, want string
	}{{"", "", "raw"}, {"", "128", ""}, {"mp3", "128", "mp3"}, {"opus", "", "opus"}} {
		e := fakeEnv{"KOOKBOX_SUBSONIC_HOME_API_KEY": "k"}
		if tc.format != "" {
			e["KOOKBOX_SUBSONIC_HOME_FORMAT"] = tc.format
		}
		if tc.bitrate != "" {
			e["KOOKBOX_SUBSONIC_HOME_MAX_BITRATE"] = tc.bitrate
		}
		cfg, err := subsonicConfig(e.env(), "home", "http://nas.lan")
		if err != nil || cfg.Format != tc.want {
			t.Errorf("format %q bitrate %q: got %q, %v; want %q", tc.format, tc.bitrate, cfg.Format, err, tc.want)
		}
	}
}
