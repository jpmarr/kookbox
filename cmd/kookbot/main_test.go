package main

import (
	"io"
	"testing"
	"time"
)

func TestParse(t *testing.T) {
	cfg, err := parse([]string{"-bots", "50", "-duration", "2m", "-url", "http://127.0.0.1:1"}, io.Discard)
	if err != nil || cfg.Bots() != 50 || cfg.Duration != 2*time.Minute || cfg.URL != "http://127.0.0.1:1" {
		t.Fatalf("parse: %+v %v", cfg, err)
	}
	for _, args := range [][]string{
		{"-bots", "10"},
		{"-mix", "skipper=x"},
		{"-duration", "0s"},
		{"-flap-stay", "-1s"},
		{"extra"},
	} {
		if _, err := parse(args, io.Discard); err == nil {
			t.Errorf("parse(%q) accepted", args)
		}
	}
}

func TestRunSetupErrorExitsTwo(t *testing.T) {
	code := run(t.Context(), []string{"-url", "http://127.0.0.1:1", "-ready-timeout", "300ms"}, io.Discard, io.Discard)
	if code != 2 {
		t.Fatalf("exit %d", code)
	}
}
