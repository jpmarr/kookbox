package main

import (
	"cmp"
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"net/netip"
	"net/url"
	"slices"
	"sync"
	"sync/atomic"
	"time"

	"github.com/jpmarr/kookbox/internal/sink"
	"github.com/jpmarr/kookbox/internal/sink/sonos"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

const sinkTitle = "Kookbox"

var (
	errSpeakerGone  = errors.New("that speaker is no longer there; look again")
	errSpeakerTaken = errors.New("another room plays on that speaker")
	errSpeakerFixed = errors.New("this room's speaker is set by KOOKBOX_SINKS on the server")
)

// speakers plays rooms on the Sonos speakers chosen for them in Admin.
type speakers struct {
	auth       spotifyAuth
	st         *store.Store
	stream     streamURL
	candidates func() []string
	log        *slog.Logger

	env        roomSinks
	noStream   bool
	setLatency func(slug string, d time.Duration)

	switching sync.Mutex

	mu     sync.Mutex
	rooms  map[string]*roomSpeaker
	chosen map[string]db.ListRoomSpeakersRow
	known  []sonos.Group
}

// roomSpeaker is a running room's chosen speaker, if it has one.
type roomSpeaker struct {
	ctx  context.Context
	log  *slog.Logger
	sink atomic.Pointer[sonos.Sink]
	stop func()
}

func (r *roomSpeaker) reclaim() {
	if s := r.sink.Load(); s != nil {
		s.Reclaim()
	}
}

func (r *roomSpeaker) end() {
	if r.stop != nil {
		r.stop()
		r.stop = nil
	}
	r.sink.Store(nil)
}

func (o options) speakerCandidates() []string {
	if o.lanIP != nil {
		if ip, ok := o.lanIP(); ok {
			return sonos.Neighbours(ip)
		}
	}
	if u, err := url.Parse(o.lanURL); err == nil {
		if ip, err := netip.ParseAddr(u.Hostname()); err == nil {
			return sonos.Neighbours(ip)
		}
	}
	return nil
}

func (s *speakers) load(ctx context.Context, env roomSinks) error {
	rows, err := s.st.ListRoomSpeakers(ctx)
	if err != nil {
		return err
	}
	s.env, s.rooms, s.chosen = env, map[string]*roomSpeaker{}, map[string]db.ListRoomSpeakersRow{}
	for _, r := range rows {
		s.chosen[r.Slug] = r
	}
	return nil
}

// attach starts the room's chosen speaker and keeps up with changes to it until detach.
func (s *speakers) attach(ctx context.Context, slug string, log *slog.Logger) (reclaim, detach func()) {
	s.switching.Lock()
	defer s.switching.Unlock()
	r := &roomSpeaker{ctx: ctx, log: log}
	s.mu.Lock()
	s.rooms[slug] = r
	row, ok := s.chosen[slug]
	s.mu.Unlock()
	if ok && s.fixedAddr(slug) == "" && s.envRoom(func(addr string) bool { return addr == row.Addr }) == "" {
		s.play(r, row, false)
	}
	return r.reclaim, func() {
		s.switching.Lock()
		defer s.switching.Unlock()
		s.mu.Lock()
		delete(s.rooms, slug)
		s.mu.Unlock()
		r.end()
	}
}

func (s *speakers) play(r *roomSpeaker, row db.ListRoomSpeakersRow, claim bool) {
	r.end()
	stream := func(ctx context.Context) (string, error) { return s.stream(ctx, row.Slug) }
	k := sonos.Follow(row.Uuid, row.Addr, sinkTitle, stream, s.search, r.log)
	if claim {
		k.Reclaim()
	}
	r.sink.Store(k)
	r.stop = startSinks(r.ctx, []sink.Sink{k}, nil, r.log)
}

// fixedAddr is the address of the Sonos speaker KOOKBOX_SINKS gives the room.
func (s *speakers) fixedAddr(slug string) string {
	for _, spec := range s.env[slug] {
		if spec.kind == "sonos" {
			return spec.addr
		}
	}
	return ""
}

func (s *speakers) envRoom(match func(addr string) bool) string {
	for slug, specs := range s.env {
		if slices.ContainsFunc(specs, func(spec sinkSpec) bool { return spec.kind == "sonos" && match(spec.addr) }) {
			return slug
		}
	}
	return ""
}

// latency is how far behind the stream the room is heard; see roomSinks.latency.
func (s *speakers) latency(slug string) time.Duration {
	s.mu.Lock()
	defer s.mu.Unlock()
	if _, ok := s.chosen[slug]; ok && len(s.env[slug]) == 0 {
		return sonos.DefaultLatency
	}
	return s.env.latency(slug)
}

func (s *speakers) search(ctx context.Context) []sonos.Group {
	groups := sonos.Discover(ctx, s.candidates())
	s.mu.Lock()
	s.known = groups
	s.mu.Unlock()
	return groups
}

func (s *speakers) groups(ctx context.Context, look bool) []sonos.Group {
	if !look {
		s.mu.Lock()
		var addrs []string
		for _, g := range s.known {
			addrs = append(addrs, g.Addr)
		}
		s.mu.Unlock()
		if groups := sonos.Discover(ctx, addrs); len(groups) > 0 {
			s.mu.Lock()
			s.known = groups
			s.mu.Unlock()
			return groups
		}
	}
	return s.search(ctx)
}

// usedBy is the slug of another room that plays on one of the group's speakers.
func (s *speakers) usedBy(g sonos.Group, slug string) string {
	if other := s.envRoom(func(addr string) bool {
		return g.Has(func(m sonos.Member) bool { return m.Addr == addr })
	}); other != "" && other != slug {
		return other
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	for other, row := range s.chosen {
		if other != slug && s.fixedAddr(other) == "" && g.Has(func(m sonos.Member) bool { return m.UUID == row.Uuid }) {
			return other
		}
	}
	return ""
}

// choose moves the room to the group coordinated by uuid, taking it over from whatever it plays, or to no speaker for "".
func (s *speakers) choose(ctx context.Context, slug string, roomID int64, uuid string) error {
	s.switching.Lock()
	defer s.switching.Unlock()
	if s.fixedAddr(slug) != "" {
		return errSpeakerFixed
	}
	row := db.ListRoomSpeakersRow{Slug: slug, Uuid: uuid}
	if uuid == "" {
		if err := s.st.ClearRoomSpeaker(ctx, roomID); err != nil {
			return err
		}
	} else {
		s.mu.Lock()
		g, addr, ok := sonos.Find(s.known, uuid)
		s.mu.Unlock()
		if !ok {
			return errSpeakerGone
		}
		if s.usedBy(g, slug) != "" {
			return errSpeakerTaken
		}
		row.Name, row.Addr = g.Name(), addr
		if err := s.st.SetRoomSpeaker(ctx, db.SetRoomSpeakerParams{RoomID: roomID, Uuid: uuid, Name: row.Name, Addr: addr}); err != nil {
			return err
		}
	}
	s.mu.Lock()
	r, was := s.rooms[slug], s.chosen[slug]
	if uuid == "" {
		delete(s.chosen, slug)
	} else {
		s.chosen[slug] = row
	}
	s.mu.Unlock()
	switch {
	case r == nil:
	case uuid == "":
		r.end()
	case was.Uuid == uuid && r.sink.Load() != nil:
		r.reclaim()
	default:
		s.play(r, row, true)
	}
	s.setLatency(slug, s.latency(slug))
	return nil
}

type speakerJSON struct {
	UUID   string `json:"uuid"`
	Name   string `json:"name"`
	Size   int    `json:"size"`
	Pair   bool   `json:"pair"`
	State  string `json:"state"`
	Chosen bool   `json:"chosen"`
	Room   string `json:"room,omitempty"`
}

type roomSpeakerJSON struct {
	Problem  string        `json:"problem,omitempty"`
	Fixed    bool          `json:"fixed"`
	Missing  string        `json:"missing,omitempty"`
	Speakers []speakerJSON `json:"speakers"`
}

func (s *speakers) handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /api/rooms/{room}/speaker", s.owner(s.serveGet))
	mux.HandleFunc("PUT /api/rooms/{room}/speaker", s.owner(s.servePut))
	return jsonAPI(mux)
}

func (s *speakers) owner(h func(w http.ResponseWriter, r *http.Request, slug string, roomID int64)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		p, ok := apiPrincipal(s.auth, w, r)
		if !ok {
			return
		}
		if !p.ServerOwner {
			writeAPIError(w, http.StatusForbidden, "only the server owner can choose speakers")
			return
		}
		slug := r.PathValue("room")
		id, err := s.auth.RoomID(r.Context(), slug)
		if err != nil {
			writeAPIError(w, http.StatusNotFound, "not found")
			return
		}
		h(w, r, slug, id)
	}
}

func (s *speakers) problem() string {
	switch {
	case s.noStream:
		return "Playing on a speaker needs ffmpeg on the server."
	case s.stream == nil || len(s.candidates()) == 0:
		return "The server doesn't know its own network address. Set KOOKBOX_LAN_IP and restart it."
	}
	return ""
}

func (s *speakers) serveGet(w http.ResponseWriter, r *http.Request, slug string, _ int64) {
	ctx := r.Context()
	out := roomSpeakerJSON{Problem: s.problem(), Fixed: s.fixedAddr(slug) != "", Speakers: []speakerJSON{}}
	if out.Problem != "" {
		writeAPI(w, http.StatusOK, out)
		return
	}
	stream, err := s.stream(ctx, slug)
	if err != nil {
		s.fail(w, err)
		return
	}
	rooms, err := s.st.ListRooms(ctx)
	if err != nil {
		s.fail(w, err)
		return
	}
	names := map[string]string{}
	for _, row := range rooms {
		names[row.Slug] = cmp.Or(row.Name, row.Slug)
	}

	groups := s.groups(ctx, r.URL.Query().Has("look"))
	s.mu.Lock()
	row, running := s.chosen[slug], s.rooms[slug]
	s.mu.Unlock()
	isChosen := func(m sonos.Member) bool { return m.UUID == row.Uuid }
	out.Missing = row.Name
	if addr := s.fixedAddr(slug); addr != "" {
		isChosen = func(m sonos.Member) bool { return m.Addr == addr }
		out.Missing = addr
	}

	out.Speakers = make([]speakerJSON, len(groups))
	var wg sync.WaitGroup
	for i, g := range groups {
		wg.Go(func() {
			j := speakerJSON{UUID: g.UUID, Name: g.Name(), Size: len(g.Names), Pair: g.Pair, Chosen: g.Has(isChosen)}
			if j.Chosen {
				j.State = chosenState(g.State(ctx, stream), running)
			} else {
				j.Room = names[s.usedBy(g, slug)]
				j.State = string(g.State(ctx, stream))
			}
			out.Speakers[i] = j
		})
	}
	wg.Wait()
	if slices.ContainsFunc(out.Speakers, func(j speakerJSON) bool { return j.Chosen }) {
		out.Missing = ""
	}
	writeAPI(w, http.StatusOK, out)
}

// chosenState tells a speaker someone paused from one the room is about to start.
func chosenState(st sonos.State, r *roomSpeaker) string {
	if st != sonos.Free || r == nil {
		return string(st)
	}
	if k := r.sink.Load(); k != nil && !k.Away() {
		return "starting"
	}
	return "paused"
}

func (s *speakers) servePut(w http.ResponseWriter, r *http.Request, slug string, roomID int64) {
	var in struct {
		UUID string `json:"uuid"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 4<<10)).Decode(&in); err != nil {
		writeAPIError(w, http.StatusBadRequest, "bad request")
		return
	}
	if p := s.problem(); p != "" {
		writeAPIError(w, http.StatusConflict, p)
		return
	}
	switch err := s.choose(r.Context(), slug, roomID, in.UUID); {
	case errors.Is(err, errSpeakerGone), errors.Is(err, errSpeakerTaken), errors.Is(err, errSpeakerFixed):
		writeAPIError(w, http.StatusConflict, err.Error())
	case err != nil:
		s.fail(w, err)
	default:
		w.WriteHeader(http.StatusNoContent)
	}
}

func (s *speakers) fail(w http.ResponseWriter, err error) {
	s.log.Error("speakers", "err", err)
	writeAPIError(w, http.StatusInternalServerError, "something went wrong")
}
