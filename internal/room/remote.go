package room

import "context"

// RemoteTracks admits tracks from sources that are searched live rather than scanned into the library.
type RemoteTracks interface {
	// Admit resolves a source's track, adds it to the library and returns its library id.
	Admit(ctx context.Context, roomID int64, source, id string) (int64, error)
	// Playable returns nil if tracks from source can play in the room now, or an *UnavailableError.
	Playable(ctx context.Context, roomID int64, source string) error
}

// UnavailableError explains to a requester why a source cannot be used right now.
type UnavailableError struct {
	Reason string
}

func (e *UnavailableError) Error() string { return e.Reason }
