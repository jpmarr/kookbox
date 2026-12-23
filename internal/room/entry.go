// Package room runs one actor per room: the queue, shuffle-bag filler, requests and seq-numbered events (ADR-0004).
package room

import (
	"strconv"
	"strings"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/source"
)

// Track is a library track as the room sees it.
type Track struct {
	ID        int64
	Source    string
	SourceRef string
	ISRC      string
	Title     string
	ArtistID  int64
	Artist    string
	Album     string
	Duration  time.Duration
	Link      string
	ArtID     string
	ArtRev    string
	// Pending tracks were fetched for a request but join the library only when one is accepted.
	Pending bool
}

// Ref is the track's public id: the source's own id, or the library id for local files.
func (t Track) Ref() string {
	if t.SourceRef != "" {
		return t.SourceRef
	}
	return strconv.FormatInt(t.ID, 10)
}

// Kind says how an entry got into the queue.
type Kind string

// Entry kinds.
const (
	Request Kind = "request"
	Filler  Kind = "filler"
)

// Entry is one queue entry. ID is zero until the entry is persisted.
type Entry struct {
	ID          int64
	Track       Track
	Kind        Kind
	RequestedBy string
	Dedication  string
	DedicatedTo string
	Locked      bool
	NonAutoplay bool
	CreatedAt   time.Time
}

func text(s string) string { return strings.ToValidUTF8(s, "\uFFFD") }

func entryKey(id int64) string { return strconv.FormatInt(id, 10) }

func (e *Entry) key() string { return entryKey(e.ID) }

func (e *Entry) proto() *kookboxv1.QueueEntry {
	if e == nil {
		return nil
	}
	return &kookboxv1.QueueEntry{
		Id: e.key(),
		Track: &kookboxv1.Track{
			Ref:        &kookboxv1.TrackRef{Source: e.Track.Source, Id: e.Track.Ref()},
			Title:      text(e.Track.Title),
			Artist:     text(e.Track.Artist),
			Album:      text(e.Track.Album),
			DurationMs: uint32(e.Track.Duration.Milliseconds()),
			Link:       e.Track.Link,
			ArtUrl:     (&source.ArtRef{Source: e.Track.Source, ID: e.Track.ArtID, Rev: e.Track.ArtRev}).Path(),
		},
		RequestedByUserId: e.RequestedBy,
		Dedication:        text(e.Dedication),
		DedicatedToUserId: e.DedicatedTo,
		Locked:            e.Locked,
		NonAutoplay:       e.NonAutoplay,
	}
}
