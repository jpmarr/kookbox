package kookbot

import (
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/coder/websocket"
	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/protocol"
)

func TestParseMix(t *testing.T) {
	mix, err := ParseMix("lemming=3, voter=0,skipper=1")
	if err != nil || len(mix) != 2 || mix[0] != (MixPart{"lemming", 3}) || mix[1] != (MixPart{"skipper", 1}) {
		t.Fatalf("mix %v %v", mix, err)
	}
	for _, bad := range []string{"", "lemming", "lemming=x", "lemming=-1", "nobody=1", "voter=1,voter=2", "voter=0"} {
		if _, err := ParseMix(bad); err == nil {
			t.Errorf("ParseMix(%q) accepted", bad)
		}
	}
}

func TestValidate(t *testing.T) {
	ok := Defaults()
	ok.Mix = []MixPart{{"lemming", 1}}
	if err := ok.Validate(); err != nil {
		t.Fatal(err)
	}
	for name, edit := range map[string]func(*Config){
		"no mix":         func(c *Config) { c.Mix = nil },
		"flap stay":      func(c *Config) { c.FlapStay = -time.Second },
		"audit interval": func(c *Config) { c.AuditEvery = 0 },
		"sample":         func(c *Config) { c.SampleEvery = 0 },
		"ramp":           func(c *Config) { c.Ramp = -1 },
	} {
		c := ok
		edit(&c)
		if c.Validate() == nil {
			t.Errorf("%s accepted", name)
		}
	}
}

func TestExpectedOutcomes(t *testing.T) {
	for _, tc := range []struct {
		kind, outcome string
		want          bool
	}{
		{"request", "CONFLICT", true},
		{"skip", "QUOTA", true},
		{"vote", "INVALID", true},
		{"vote_start", "INVALID", false},
		{"request", "INTERNAL", false},
		{"skip", "UNAVAILABLE", false},
		{"join", OutcomeTimeout, false},
	} {
		if got := expected(tc.kind, tc.outcome); got != tc.want {
			t.Errorf("expected(%s, %s) = %v", tc.kind, tc.outcome, got)
		}
	}
}

func TestJudge(t *testing.T) {
	start := time.Unix(1000, 0)
	samples := func(heaps ...int64) []Sample {
		var out []Sample
		for i, h := range heaps {
			out = append(out, Sample{At: start.Add(time.Duration(i+1) * time.Second), Goroutines: 20, HeapInuse: h << 20})
		}
		return out
	}
	base := func() *Report {
		return &Report{Started: start, Baseline: &Sample{Goroutines: 20, HeapInuse: 10 << 20}, Settled: 25,
			Samples: samples(10, 10, 10, 10, 10, 10, 10, 10),
			Totals: Totals{Outcomes: map[string]map[string]int64{"join": {OutcomeOK: 3}},
				All: Latency{P99: 50}, Counters: map[string]int64{}, ViolationCounts: map[string]int64{}}}
	}
	cfg := Defaults()
	cfg.Mix = []MixPart{{"lemming", 1}}
	cfg.Ramp, cfg.MaxHeapMiB = 0, 64

	for _, tc := range []struct {
		name     string
		edit     func(*Report)
		advisory bool
		want     string
	}{
		{"pass", func(*Report) {}, false, ""},
		{"violation", func(r *Report) { r.ViolationCounts["gap"] = 2 }, false, "2 gap violation(s)"},
		{"slow", func(r *Report) { r.All.P99 = 1500 }, false, "p99"},
		{"leak", func(r *Report) { r.Settled = 31 }, false, "goroutine leak"},
		{"leak is never advisory", func(r *Report) { r.Settled = 31 }, true, "goroutine leak"},
		{"heap cap", func(r *Report) { r.Samples = samples(10, 10, 10, 10, 10, 10, 10, 70) }, false, "peaked"},
		{"heap growth", func(r *Report) { r.Samples = samples(10, 10, 12, 14, 16, 18, 20, 22) }, false, "grew"},
		{"heap growth advisory", func(r *Report) { r.Samples = samples(10, 10, 12, 14, 16, 18, 20, 22) }, true, ""},
		{"monitor errors", func(r *Report) { r.MonitorErrors = []string{"refused"} }, false, "monitoring failed"},
		{"no samples", func(r *Report) { r.Samples = nil }, true, "no profile samples"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			r := base()
			r.Outcomes["request"] = map[string]int64{OutcomeOK: 1}
			tc.edit(r)
			c := cfg
			c.AdvisoryResources = tc.advisory
			judge(&c, r, nil)
			got := strings.Join(r.Failures, "; ")
			if tc.want == "" && !r.Pass || tc.want != "" && !strings.Contains(got, tc.want) {
				t.Fatalf("failures %q, want %q", got, tc.want)
			}
		})
	}

	r := base()
	judge(&cfg, r, errors.New("down"))
	if got := strings.Join(r.Failures, "; "); !strings.Contains(got, "no successful requests") || !strings.Contains(got, "unhealthy") {
		t.Fatalf("failures %q", got)
	}
}

func TestMonitorParsesProfiles(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/debug/pprof/goroutine":
			_, _ = w.Write([]byte("goroutine profile: total 42\n1 @ 0x1\n"))
		case "/debug/pprof/heap":
			_, _ = w.Write([]byte("heap profile: 1: 2 [3: 4] @ heap/1048576\n\n# runtime.MemStats\n# HeapInuse = 1234\n"))
		default:
			http.NotFound(w, r)
		}
	}))
	defer srv.Close()
	s, err := newMonitor(srv.URL).sample(t.Context())
	if err != nil || s.Goroutines != 42 || s.HeapInuse != 1234 {
		t.Fatalf("sample %+v %v", s, err)
	}
	if _, err := newMonitor(srv.URL + "/nope").sample(t.Context()); err == nil {
		t.Fatal("missing profiles accepted")
	}
}

type fakeServer struct {
	t      *testing.T
	handle func(*kookboxv1.Command) (*kookboxv1.Envelope, websocket.StatusCode)
}

func (f fakeServer) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	ws, err := websocket.Accept(w, r, nil)
	if err != nil {
		return
	}
	defer func() { _ = ws.CloseNow() }()
	for {
		_, data, err := ws.Read(r.Context())
		if err != nil {
			return
		}
		var env kookboxv1.Envelope
		if err := proto.Unmarshal(data, &env); err != nil {
			f.t.Error(err)
			return
		}
		reply, status := f.handle(env.GetCommand())
		if reply != nil {
			reply.Protocol = protocol.Version
			out, _ := proto.Marshal(reply)
			_ = ws.Write(r.Context(), websocket.MessageBinary, out)
		}
		if status != 0 {
			_ = ws.Close(status, "bye")
			return
		}
	}
}

type events struct {
	mu  sync.Mutex
	got []string
}

func (e *events) Joined(_ *kookboxv1.JoinRoom, res *kookboxv1.Result) {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.got = append(e.got, "joined:"+res.GetCommandId())
}

func (e *events) Event(*kookboxv1.Event) {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.got = append(e.got, "event")
}

func TestConn(t *testing.T) {
	srv := httptest.NewServer(fakeServer{t: t, handle: func(cmd *kookboxv1.Command) (*kookboxv1.Envelope, websocket.StatusCode) {
		switch {
		case cmd.GetJoinRoom() != nil:
			return &kookboxv1.Envelope{Body: &kookboxv1.Envelope_Result{Result: &kookboxv1.Result{CommandId: cmd.GetId(),
				Outcome: &kookboxv1.Result_JoinRoom{JoinRoom: &kookboxv1.JoinRoomResult{Epoch: "e"}}}}}, 0
		case cmd.GetSkip() != nil:
			return nil, 0
		default:
			return nil, 4001
		}
	}})
	defer srv.Close()
	h := &events{}
	c, err := Dial(t.Context(), srv.URL, "bot", 200*time.Millisecond, h)
	if err != nil {
		t.Fatal(err)
	}
	res, err := c.Do(&kookboxv1.Command{Kind: &kookboxv1.Command_JoinRoom{JoinRoom: &kookboxv1.JoinRoom{RoomId: "main"}}})
	if err != nil || res.GetJoinRoom().GetEpoch() != "e" {
		t.Fatalf("join %v %v", res, err)
	}
	h.mu.Lock()
	if strings.Join(h.got, ",") != "joined:1" {
		t.Fatalf("handler saw %v", h.got)
	}
	h.mu.Unlock()
	if _, err := c.Do(&kookboxv1.Command{Kind: &kookboxv1.Command_Skip{Skip: &kookboxv1.Skip{}}}); !errors.Is(err, ErrTimeout) {
		t.Fatalf("unanswered skip: %v", err)
	}
	if bad, _ := c.Unexpected(); bad {
		t.Fatal("open connection reported as ended")
	}
	if _, err := c.Do(&kookboxv1.Command{Kind: &kookboxv1.Command_Vote{Vote: &kookboxv1.Vote{}}}); !errors.Is(err, ErrClosed) {
		t.Fatalf("vote on a closing connection: %v", err)
	}
	<-c.Done()
	if bad, status := c.Unexpected(); !bad || status != 4001 {
		t.Fatalf("server close: %v %d", bad, status)
	}

	c, err = Dial(t.Context(), srv.URL, "bot", time.Second, h)
	if err != nil {
		t.Fatal(err)
	}
	c.Close(true)
	if bad, _ := c.Unexpected(); bad {
		t.Fatal("our own close reported as unexpected")
	}
}

func TestWSURL(t *testing.T) {
	for in, want := range map[string]string{
		"http://127.0.0.1:8080":   "ws://127.0.0.1:8080/ws?dev_name=a+b",
		"https://kook.example/x/": "wss://kook.example/x/ws?dev_name=a+b",
	} {
		if got, err := WSURL(in, "a b"); err != nil || got != want {
			t.Errorf("WSURL(%q) = %q, %v", in, got, err)
		}
	}
}

func TestHeapGrowthNeedsSteadySamples(t *testing.T) {
	start := time.Unix(0, 0)
	var ss []Sample
	for i := range 6 {
		ss = append(ss, Sample{At: start.Add(time.Duration(i) * time.Second), HeapInuse: int64(i + 1)})
	}
	if _, ok := heapGrowth(ss, start); ok {
		t.Fatal("too few samples judged")
	}
}
