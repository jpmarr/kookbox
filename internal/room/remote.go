package room

import (
	"context"
	"errors"
)

// RemoteTracks admits tracks from sources that are searched live rather than scanned into the library.
type RemoteTracks interface {
	// Admit fetches a source's track into the library as pending and returns its library id.
	// A pending track becomes visible only when a request for it is committed.
	Admit(ctx context.Context, roomID int64, source, id string) (int64, error)
	// Unplayable lists the configured sources that can't play in the room now; their tracks aren't drawn as filler.
	Unplayable(ctx context.Context, roomID int64) []string
	// Playable returns nil if tracks from source can play in the room now, or an *UnavailableError.
	Playable(ctx context.Context, roomID int64, source string) error
}

// UnavailableError explains to a requester why a source cannot be used right now.
type UnavailableError struct {
	Reason string
	// Offline: the source's player is away for now, so queued tracks wait for it.
	Offline bool
}

func (e *UnavailableError) Error() string { return e.Reason }

func offline(err error) *UnavailableError {
	var ue *UnavailableError
	if errors.As(err, &ue) && ue.Offline {
		return ue
	}
	return nil
}
