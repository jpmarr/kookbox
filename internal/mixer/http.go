package mixer

import (
	"encoding/json"
	"errors"
	"net/http"
	"regexp"
	"strconv"
	"sync"
	"time"
)

const (
	writeTimeout   = 5 * time.Second
	firstFrameWait = 5 * time.Second
	anchorTTL      = time.Minute
	maxAnchors     = 4 * maxListeners
)

var sidPattern = regexp.MustCompile(`^[A-Za-z0-9_-]{1,64}$`)

// Anchor ties a listener's first received byte to the stream clock.
type Anchor struct {
	FirstFrameStreamPosMs int64  `json:"firstFrameStreamPosMs"`
	Epoch                 uint64 `json:"epoch"`
}

type anchorEntry struct {
	Anchor
	fan     *fanout
	token   uint64
	expires time.Time
}

type anchors struct {
	mu   sync.Mutex
	m    map[string]anchorEntry
	next uint64
}

func (a *anchors) set(sid string, an Anchor, fan *fanout) uint64 {
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.m == nil {
		a.m = map[string]anchorEntry{}
	}
	now := time.Now()
	victim := ""
	for k, e := range a.m {
		switch {
		case e.expires.IsZero():
			if victim == "" {
				victim = k
			}
		case now.After(e.expires):
			delete(a.m, k)
		case victim == "" || a.m[victim].expires.IsZero() || e.expires.Before(a.m[victim].expires):
			victim = k
		}
	}
	if len(a.m) >= maxAnchors {
		delete(a.m, victim)
	}
	a.next++
	a.m[sid] = anchorEntry{Anchor: an, fan: fan, token: a.next}
	return a.next
}

func (a *anchors) release(sid string, token uint64) {
	a.mu.Lock()
	defer a.mu.Unlock()
	if e, ok := a.m[sid]; ok && e.token == token {
		e.expires = time.Now().Add(anchorTTL)
		a.m[sid] = e
	}
}

func (a *anchors) get(sid string) (anchorEntry, bool) {
	a.mu.Lock()
	defer a.mu.Unlock()
	e, ok := a.m[sid]
	if !ok || (!e.expires.IsZero() && time.Now().After(e.expires)) {
		return anchorEntry{}, false
	}
	return e, true
}

func streamHeaders(h http.Header) {
	h.Set("Content-Type", "audio/mpeg")
	h.Set("Cache-Control", "no-store")
	h.Set("Cross-Origin-Resource-Policy", "same-origin")
	h.Set("X-Content-Type-Options", "nosniff")
}

// ServeHTTP streams the room's MP3. An optional sid query parameter records the listener's anchor,
// and level=full selects the stream before the room volume.
func (m *Mixer) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	sid := r.URL.Query().Get("sid")
	if sid != "" && !sidPattern.MatchString(sid) {
		http.Error(w, "invalid sid", http.StatusBadRequest)
		return
	}
	out := m.out
	switch r.URL.Query().Get("level") {
	case "":
	case "full":
		out = m.full
	default:
		http.Error(w, "invalid level", http.StatusBadRequest)
		return
	}
	if out.err() != nil {
		http.Error(w, "stream unavailable", http.StatusServiceUnavailable)
		return
	}
	if r.Method == http.MethodHead {
		streamHeaders(w.Header())
		w.WriteHeader(http.StatusOK)
		return
	}
	l, burst, epoch, err := out.fan.subscribe()
	if err != nil {
		http.Error(w, "stream unavailable", http.StatusServiceUnavailable)
		return
	}
	defer out.fan.unsubscribe(l)

	if len(burst) == 0 {
		t := time.NewTimer(firstFrameWait)
		defer t.Stop()
		select {
		case f := <-l.ch:
			burst = append(burst, f)
		case <-l.gone:
			http.Error(w, "stream unavailable", http.StatusServiceUnavailable)
			return
		case <-t.C:
			http.Error(w, "stream unavailable", http.StatusServiceUnavailable)
			return
		case <-r.Context().Done():
			return
		}
	}
	an := Anchor{FirstFrameStreamPosMs: burst[0].pos.Millis(), Epoch: epoch}
	if sid != "" {
		token := m.anchors.set(sid, an, out.fan)
		defer m.anchors.release(sid, token)
	}
	h := w.Header()
	streamHeaders(h)
	h.Set("X-Kookbox-Stream-Pos", strconv.FormatInt(an.FirstFrameStreamPosMs, 10))
	h.Set("X-Kookbox-Stream-Epoch", strconv.FormatUint(an.Epoch, 10))
	w.WriteHeader(http.StatusOK)

	rc := http.NewResponseController(w)
	write := func(frames []frame) bool {
		if err := rc.SetWriteDeadline(time.Now().Add(writeTimeout)); err != nil && !errors.Is(err, http.ErrNotSupported) {
			return false
		}
		for _, f := range frames {
			if _, err := w.Write(f.data); err != nil {
				return false
			}
		}
		return rc.Flush() == nil
	}
	if !write(burst) {
		return
	}
	batch := make([]frame, 0, listenerFrames)
	for {
		select {
		case f := <-l.ch:
			batch = append(batch[:0], f)
			for len(l.ch) > 0 {
				batch = append(batch, <-l.ch)
			}
			if !write(batch) {
				return
			}
		case <-l.gone:
			return
		case <-r.Context().Done():
			return
		}
	}
}

func (m *Mixer) serveAnchor(w http.ResponseWriter, r *http.Request) {
	an, ok := m.anchors.get(r.URL.Query().Get("sid"))
	if !ok {
		http.Error(w, "unknown sid", http.StatusNotFound)
		return
	}
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Cache-Control", "no-store")
	_ = json.NewEncoder(w).Encode(struct {
		Anchor
		LiveStreamPosMs int64  `json:"liveStreamPosMs"`
		LiveEpoch       uint64 `json:"liveEpoch"`
	}{an.Anchor, m.Position().Millis(), an.fan.currentEpoch()})
}

// Streams maps room ids to their mixers for HTTP.
type Streams struct {
	mu    sync.RWMutex
	rooms map[string]*Mixer
}

// NewStreams returns an empty registry.
func NewStreams() *Streams { return &Streams{rooms: map[string]*Mixer{}} }

// Add registers a room's mixer.
func (s *Streams) Add(roomID string, m *Mixer) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.rooms[roomID] = m
}

// Remove unregisters a room and disconnects its listeners.
func (s *Streams) Remove(roomID string) {
	s.mu.Lock()
	m := s.rooms[roomID]
	delete(s.rooms, roomID)
	s.mu.Unlock()
	if m != nil {
		m.closeStreams()
	}
}

// Close disconnects every listener and refuses new ones.
func (s *Streams) Close() {
	s.mu.RLock()
	defer s.mu.RUnlock()
	for _, m := range s.rooms {
		m.closeStreams()
	}
}

func (s *Streams) lookup(w http.ResponseWriter, r *http.Request) *Mixer {
	s.mu.RLock()
	m := s.rooms[r.PathValue("id")]
	s.mu.RUnlock()
	if m == nil {
		http.NotFound(w, r)
	}
	return m
}

// Register mounts GET /rooms/{id}/stream.mp3 and GET /rooms/{id}/stream/anchor on mux, each wrapped by gate.
func (s *Streams) Register(mux *http.ServeMux, gate func(http.Handler) http.Handler) {
	if gate == nil {
		gate = func(h http.Handler) http.Handler { return h }
	}
	mux.Handle("GET /rooms/{id}/stream.mp3", gate(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if m := s.lookup(w, r); m != nil {
			m.ServeHTTP(w, r)
		}
	})))
	mux.Handle("GET /rooms/{id}/stream/anchor", gate(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if m := s.lookup(w, r); m != nil {
			m.serveAnchor(w, r)
		}
	})))
}
