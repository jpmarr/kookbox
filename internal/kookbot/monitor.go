package kookbot

import (
	"bufio"
	"context"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"
)

// Sample is one reading of the server's goroutines and live heap.
type Sample struct {
	At         time.Time `json:"at"`
	Goroutines int64     `json:"goroutines"`
	HeapInuse  int64     `json:"heap_inuse_bytes"`
}

type monitor struct {
	base   string
	client *http.Client

	mu      sync.Mutex
	samples []Sample
	errors  []string
}

func newMonitor(base string) *monitor {
	return &monitor{base: strings.TrimSuffix(base, "/"), client: &http.Client{Timeout: 10 * time.Second}}
}

func (m *monitor) get(ctx context.Context, path string) (string, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, m.base+path, nil)
	if err != nil {
		return "", err
	}
	resp, err := m.client.Do(req)
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return "", err
	}
	if resp.StatusCode != http.StatusOK {
		return "", fmt.Errorf("%s: %s", path, resp.Status)
	}
	return string(body), nil
}

func (m *monitor) goroutines(ctx context.Context) (int64, error) {
	body, err := m.get(ctx, "/debug/pprof/goroutine?debug=1")
	if err != nil {
		return 0, err
	}
	first, _, _ := strings.Cut(body, "\n")
	n, ok := strings.CutPrefix(first, "goroutine profile: total ")
	if !ok {
		return 0, fmt.Errorf("goroutine profile: unexpected header %q", first)
	}
	return strconv.ParseInt(strings.TrimSpace(n), 10, 64)
}

func (m *monitor) heapInuse(ctx context.Context) (int64, error) {
	body, err := m.get(ctx, "/debug/pprof/heap?debug=1&gc=1")
	if err != nil {
		return 0, err
	}
	sc := bufio.NewScanner(strings.NewReader(body))
	sc.Buffer(make([]byte, 64<<10), 4<<20)
	for sc.Scan() {
		if v, ok := strings.CutPrefix(sc.Text(), "# HeapInuse = "); ok {
			return strconv.ParseInt(strings.TrimSpace(v), 10, 64)
		}
	}
	return 0, fmt.Errorf("heap profile: no HeapInuse line")
}

func (m *monitor) sample(ctx context.Context) (Sample, error) {
	g, err := m.goroutines(ctx)
	if err != nil {
		return Sample{}, err
	}
	h, err := m.heapInuse(ctx)
	if err != nil {
		return Sample{}, err
	}
	return Sample{At: time.Now(), Goroutines: g, HeapInuse: h}, nil
}

func (m *monitor) run(ctx context.Context, every time.Duration) {
	for sleep(ctx, every) {
		s, err := m.sample(ctx)
		m.mu.Lock()
		if err != nil {
			if ctx.Err() == nil {
				m.errors = append(m.errors, err.Error())
			}
		} else {
			m.samples = append(m.samples, s)
		}
		m.mu.Unlock()
	}
}

func (m *monitor) results() ([]Sample, []string) {
	m.mu.Lock()
	defer m.mu.Unlock()
	return append([]Sample(nil), m.samples...), append([]string(nil), m.errors...)
}

// settle waits for the goroutine count to fall to limit, returning the last reading.
func (m *monitor) settle(ctx context.Context, limit int64, wait time.Duration) (int64, error) {
	deadline := time.Now().Add(wait)
	for {
		n, err := m.goroutines(ctx)
		if err != nil || n <= limit || time.Now().After(deadline) {
			return n, err
		}
		if !sleep(ctx, time.Second) {
			return n, ctx.Err()
		}
	}
}

func (m *monitor) dump(ctx context.Context, dir string) error {
	for name, path := range map[string]string{
		"goroutines.txt": "/debug/pprof/goroutine?debug=2",
		"heap.txt":       "/debug/pprof/heap?debug=1",
	} {
		body, err := m.get(ctx, path)
		if err != nil {
			return err
		}
		if err := os.WriteFile(filepath.Join(dir, name), []byte(body), 0o644); err != nil {
			return err
		}
	}
	return nil
}
