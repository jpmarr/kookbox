package room

import (
	"context"
	"errors"
	"log/slog"
	"sync"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store/db"
	"github.com/jpmarr/kookbox/internal/theme"
)

// DefaultSlug is the room created when there are none.
const DefaultSlug = "main"

// Catalog lists and creates rooms.
type Catalog interface {
	ListRooms(ctx context.Context) ([]db.Room, error)
	CreateRoom(ctx context.Context, arg db.CreateRoomParams) (db.Room, error)
}

// RegistryConfig configures every room the registry starts.
type RegistryConfig struct {
	Rooms    Catalog
	Store    Store
	Players  PlayerFactory
	Eligible Eligible
	Upcoming int
	Logger   *slog.Logger

	// PermissionsFor returns a room's permissions; nil denies everything.
	PermissionsFor          func(roomID int64) rules.Permissions
	Names                   func(userID string) string
	Avatars                 func(userID string) string
	AllowConsecutiveArtists bool
	PollDuration            time.Duration
	CueGrace                time.Duration
	UserBanned              func(roomID int64, userID string)
	Remote                  RemoteTracks
	MissingArt              func()
	Packs                   []theme.Pack
	NoAudioStream           bool
	OutputLatency           func(slug string) time.Duration
}

// Registry runs every room and finds them by slug for the gateway.
type Registry struct {
	cfg RegistryConfig
	wg  sync.WaitGroup

	mu    sync.RWMutex
	rooms map[string]*Room
}

var _ gateway.Hub = (*Registry)(nil)

// NewRegistry returns an empty registry; Start loads the rooms.
func NewRegistry(cfg RegistryConfig) *Registry {
	if cfg.Logger == nil {
		cfg.Logger = slog.Default()
	}
	return &Registry{cfg: cfg, rooms: map[string]*Room{}}
}

// Start creates the default room if there are none and starts every room's actor until ctx ends.
func (g *Registry) Start(ctx context.Context) error {
	rows, err := g.cfg.Rooms.ListRooms(ctx)
	if err != nil {
		return err
	}
	if len(rows) == 0 {
		row, err := g.cfg.Rooms.CreateRoom(ctx, db.CreateRoomParams{Slug: DefaultSlug, Name: "Main", CreatedAt: time.Now().UnixMilli()})
		if err != nil {
			return err
		}
		rows = append(rows, row)
	}
	for _, row := range rows {
		g.start(ctx, row)
	}
	return nil
}

func (g *Registry) start(ctx context.Context, row db.Room) {
	var latency time.Duration
	if g.cfg.OutputLatency != nil {
		latency = g.cfg.OutputLatency(row.Slug)
	}
	r := New(Config{
		ID: row.ID, Slug: row.Slug, Store: g.cfg.Store, Players: g.cfg.Players, Eligible: g.cfg.Eligible,
		Upcoming: g.cfg.Upcoming, Logger: g.cfg.Logger,
		Permissions: g.permissions(row.ID), Names: g.cfg.Names, Avatars: g.cfg.Avatars, AllowConsecutiveArtists: g.cfg.AllowConsecutiveArtists,
		PollDuration: g.cfg.PollDuration, CueGrace: g.cfg.CueGrace, UserBanned: g.cfg.UserBanned, Remote: g.cfg.Remote, LibraryChanged: g.LibraryChanged,
		MissingArt: g.cfg.MissingArt, Packs: g.cfg.Packs, NoAudioStream: g.cfg.NoAudioStream, OutputLatency: latency,
	})
	g.mu.Lock()
	g.rooms[row.Slug] = r
	g.mu.Unlock()
	g.wg.Go(func() {
		err := r.Run(ctx)
		g.mu.Lock()
		delete(g.rooms, row.Slug)
		g.mu.Unlock()
		if err != nil && !errors.Is(err, context.Canceled) {
			g.cfg.Logger.Error("room stopped", "room", row.Slug, "err", err)
		}
	})
}

func (g *Registry) permissions(roomID int64) rules.Permissions {
	if g.cfg.PermissionsFor == nil {
		return denyAll{}
	}
	return g.cfg.PermissionsFor(roomID)
}

type denyAll struct{}

func (denyAll) Allows(string, rules.Permission) bool { return false }
func (denyAll) Outranks(string, string) bool         { return false }
func (denyAll) Role(string) (rules.Role, bool)       { return 0, false }
func (denyAll) Spectator(string) bool                { return false }

// Room implements gateway.Hub.
func (g *Registry) Room(slug string) (gateway.Room, error) {
	g.mu.RLock()
	defer g.mu.RUnlock()
	if r, ok := g.rooms[slug]; ok {
		return r, nil
	}
	return nil, gateway.ErrNoRoom
}

// Limit is how active events limit the room's music; an unknown room has none.
func (g *Registry) Limit(slug string) theme.ActiveLimit {
	g.mu.RLock()
	defer g.mu.RUnlock()
	if r, ok := g.rooms[slug]; ok {
		return r.Limit()
	}
	return theme.ActiveLimit{}
}

// LibraryChanged tells every room the library changed.
func (g *Registry) LibraryChanged() {
	g.mu.RLock()
	defer g.mu.RUnlock()
	for _, r := range g.rooms {
		r.LibraryChanged()
	}
}

// SetOutputLatency tells a room how far its speakers run behind the stream.
func (g *Registry) SetOutputLatency(slug string, d time.Duration) {
	g.mu.RLock()
	defer g.mu.RUnlock()
	if r, ok := g.rooms[slug]; ok {
		r.SetOutputLatency(d)
	}
}

// MusicAdded tells every room new music arrived.
func (g *Registry) MusicAdded(added *kookboxv1.MusicAdded) {
	g.mu.RLock()
	defer g.mu.RUnlock()
	for _, r := range g.rooms {
		r.MusicAdded(added)
	}
}

// TagsChanged tells every room the library's tags changed.
func (g *Registry) TagsChanged() {
	g.mu.RLock()
	defer g.mu.RUnlock()
	for _, r := range g.rooms {
		r.TagsChanged()
	}
}

// MemberChanged tells a room, or every room for 0, that one of its members changed.
func (g *Registry) MemberChanged(roomID int64, userID string) {
	g.mu.RLock()
	defer g.mu.RUnlock()
	for _, r := range g.rooms {
		if roomID == 0 || r.cfg.ID == roomID {
			r.MemberChanged(userID)
		}
	}
}

// ProfileChanged tells every room that a user's name or avatar changed; rooms they are not in ignore it.
func (g *Registry) ProfileChanged(userID string) {
	g.mu.RLock()
	defer g.mu.RUnlock()
	for _, r := range g.rooms {
		r.ProfileChanged(userID)
	}
}

// Wait blocks until every room has stopped.
func (g *Registry) Wait() { g.wg.Wait() }

// ArtChanged tells every room that artwork was stored for some tracks.
func (g *Registry) ArtChanged() {
	g.mu.RLock()
	defer g.mu.RUnlock()
	for _, r := range g.rooms {
		r.ArtChanged()
	}
}
