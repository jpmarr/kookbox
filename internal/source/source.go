// Package source defines the catalogue contract every music source implements (ADR-0008).
package source

import (
	"context"
	"errors"
	"io"
	"net/url"
	"time"
)

var (
	// ErrNotFound means the referenced track, node or artwork does not exist (or was removed).
	ErrNotFound = errors.New("source: not found")
	// ErrUnavailable means the source cannot serve the request right now, e.g. a decoder is missing.
	ErrUnavailable = errors.New("source: unavailable")
)

// DeliveryKind says how a source's tracks reach a player.
type DeliveryKind int

const (
	// AudioStream sources hand decoded audio to the room mixer.
	AudioStream DeliveryKind = iota + 1
	// ExternalDevice sources play on hardware the source controls.
	ExternalDevice
)

// Caps lists the optional features a source supports.
type Caps struct {
	Search, Browse, Art, ISRC bool
}

// TrackRef identifies a track within one source.
type TrackRef struct {
	Source string
	ID     string
}

// ArtRef identifies artwork within one source. Rev changes the URL when the image changes under the same ID.
type ArtRef struct {
	Source string
	ID     string
	Rev    string
}

// Path is the server URL that proxies this artwork, or "" for no artwork.
func (r *ArtRef) Path() string {
	if r == nil || r.Source == "" || r.ID == "" {
		return ""
	}
	p := "/art/" + url.PathEscape(r.Source) + "/" + url.PathEscape(r.ID)
	if r.Rev != "" {
		p += "?v=" + url.QueryEscape(r.Rev)
	}
	return p
}

// NodeKind is the type of a browse node.
type NodeKind int

// Browse node kinds.
const (
	NodeRoot NodeKind = iota
	NodeArtist
	NodeAlbum
)

// NodeRef identifies a browse node. The zero value (with Source set) is the root.
type NodeRef struct {
	Source string
	Kind   NodeKind
	ID     string
}

// Page selects a window of results.
type Page struct {
	Offset, Limit int
}

// Query is a free-text search.
type Query struct {
	Text string
}

// Track is a resolved, playable track.
type Track struct {
	Ref    TrackRef
	Title  string
	Artist string
	Album  string
	// AlbumArtist files the track's album under another artist than the track's own.
	AlbumArtist string
	DiscNo      int
	TrackNo     int
	Duration    time.Duration
	ISRC        string
	Art         *ArtRef
	// AddedAt is when a library track was added; zero for catalogue results.
	AddedAt time.Time
	// Rating is a library track's stars for the listing's rater; 0 when unrated.
	Rating int
	// Tags are a library track's tags, sorted.
	Tags []string
}

// Node is a browsable container.
type Node struct {
	Ref   NodeRef
	Title string
	Year  int
	// Subtitle is an album's artist or kind.
	Subtitle string
	Art      *ArtRef
}

// Results is one page of browse or search output.
type Results struct {
	Nodes  []Node
	Tracks []Track
	More   bool
}

// PCMFormat is the decoded audio format AudioStream sources produce: signed 16-bit little-endian, interleaved.
type PCMFormat struct {
	SampleRate int
	Channels   int
}

// PCM is the format Open returns.
var PCM = PCMFormat{SampleRate: 48000, Channels: 2}

// MusicSource is a catalogue: search, browse, resolve and artwork. It knows nothing about speakers.
type MusicSource interface {
	ID() string
	Capabilities() Caps
	Delivery() DeliveryKind
	Search(ctx context.Context, q Query, page Page) (Results, error)
	Browse(ctx context.Context, node NodeRef, page Page) (Results, error)
	Resolve(ctx context.Context, ref TrackRef) (Track, error)
	Art(ctx context.Context, ref ArtRef) (io.ReadCloser, string, error)
}

// AudioStreamSource is a MusicSource whose tracks can be decoded to PCM.
type AudioStreamSource interface {
	MusicSource
	Open(ctx context.Context, ref TrackRef, offset time.Duration) (io.ReadCloser, error)
}
