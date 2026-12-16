package room

import (
	"context"
	"errors"
	"time"
)

// ErrGone means the track is not in the library (or was removed).
var ErrGone = errors.New("room: track gone")

// Eligible reports whether a track may be drawn as filler now.
type Eligible func(trackID int64, now time.Time) bool

// DrawOpts narrows a filler draw. Exclusions never start a new shuffle cycle.
type DrawOpts struct {
	Eligible      Eligible
	ExcludeArtist int64
	ExcludeTracks []int64
}

// Change is one turn's queue mutation. Order is the whole queue, head first; zero-ID entries are inserted.
// Requested are existing fillers that became requests.
type Change struct {
	Removed   []*Entry
	Requested []*Entry
	Order     []*Entry
	Drawn     []int64
}

// Store persists a room's queue and shuffle bag.
type Store interface {
	// Load prunes entries whose tracks are gone and returns the queue, head first.
	Load(ctx context.Context, roomID int64) ([]*Entry, error)
	Track(ctx context.Context, trackID int64) (Track, error)
	// Draw picks an unplayed, unqueued filler, starting a new shuffle cycle when the current one is used up.
	Draw(ctx context.Context, roomID int64, opts DrawOpts, now time.Time) (t Track, ok bool, err error)
	// AlbumTracks returns an album's live tracks in disc and track order.
	AlbumTracks(ctx context.Context, source string, albumID int64) ([]Track, error)
	Commit(ctx context.Context, roomID int64, c Change, now time.Time) error
	// Refresh adds new library tracks to the current cycle and returns entries whose tracks are gone.
	Refresh(ctx context.Context, roomID int64) (gone []int64, err error)
}
