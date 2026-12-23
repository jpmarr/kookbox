package spotify

import (
	"context"
	"fmt"
	"io"
	"mime"
	"net/http"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
)

const (
	pageSize  = 10
	maxOffset = 1000
	maxArt    = 10 << 20
	artWidth  = 640
)

var (
	idPattern = regexp.MustCompile(`^[0-9A-Za-z]{22}$`)
	imageID   = regexp.MustCompile(`^[0-9a-f]{40}$`)
)

// Source is the Spotify catalogue. Its tracks play on a Connect device, never through the mixer.
type Source struct {
	a *Account
}

var _ source.MusicSource = (*Source)(nil)

// NewSource returns the catalogue backed by the host's account.
func NewSource(a *Account) *Source { return &Source{a: a} }

// ID implements source.MusicSource.
func (*Source) ID() string { return ID }

// Capabilities implements source.MusicSource.
func (*Source) Capabilities() source.Caps {
	return source.Caps{Search: true, Browse: true, Art: true, ISRC: true}
}

// Delivery implements source.MusicSource.
func (*Source) Delivery() source.DeliveryKind { return source.ExternalDevice }

// ValidTrackID reports whether id looks like a Spotify track id.
func ValidTrackID(id string) bool { return idPattern.MatchString(id) }

// URI is the Spotify URI for a track id.
func URI(id string) string { return "spotify:track:" + id }

// Search reads exactly the raw window [Offset, Offset+Limit) of Spotify's results, so pages stay disjoint even
// though unplayable tracks are dropped. Spotify's total is unreliable and ignored. Offset 0 also returns matching
// artists and albums.
func (s *Source) Search(ctx context.Context, q source.Query, page source.Page) (source.Results, error) {
	text := strings.TrimSpace(q.Text)
	if text == "" || page.Limit <= 0 {
		return source.Results{}, nil
	}
	var out source.Results
	offset, end := page.Offset, min(page.Offset+page.Limit, maxOffset)
	for offset < end {
		limit := min(pageSize, end-offset)
		var body struct {
			Tracks struct {
				Items []apiTrack `json:"items"`
			} `json:"tracks"`
			Artists struct {
				Items []apiArtist `json:"items"`
			} `json:"artists"`
			Albums struct {
				Items []apiAlbum `json:"items"`
			} `json:"albums"`
		}
		types := "track"
		if offset == 0 {
			types = "track,artist,album"
		}
		qs := url.Values{"q": {text}, "type": {types}, "limit": {strconv.Itoa(limit)}, "offset": {strconv.Itoa(offset)}}
		if _, err := s.a.call(ctx, http.MethodGet, "/search", qs, nil, &body); err != nil {
			return source.Results{}, err
		}
		for _, a := range body.Artists.Items {
			if n, ok := a.node(); ok {
				out.Nodes = append(out.Nodes, n)
			}
		}
		for _, al := range body.Albums.Items {
			if n, ok := al.node(al.artist()); ok {
				out.Nodes = append(out.Nodes, n)
			}
		}
		for _, t := range body.Tracks.Items {
			if tr, ok := t.track(); ok {
				out.Tracks = append(out.Tracks, tr)
			}
		}
		if len(body.Tracks.Items) < limit {
			return out, nil
		}
		offset += limit
	}
	out.More = offset < maxOffset
	return out, nil
}

// Resolve fetches one track.
func (s *Source) Resolve(ctx context.Context, ref source.TrackRef) (source.Track, error) {
	if ref.Source != ID || !ValidTrackID(ref.ID) {
		return source.Track{}, source.ErrNotFound
	}
	var t apiTrack
	if _, err := s.a.call(ctx, http.MethodGet, "/tracks/"+ref.ID, nil, nil, &t); err != nil {
		return source.Track{}, err
	}
	tr, ok := t.track()
	if !ok {
		return source.Track{}, source.ErrNotFound
	}
	return tr, nil
}

// Art fetches cover art from Spotify's image CDN. Only image ids are accepted, never URLs.
func (s *Source) Art(ctx context.Context, ref source.ArtRef) (io.ReadCloser, string, error) {
	if ref.Source != ID || !imageID.MatchString(ref.ID) || s.a.cfg.ClientID() == "" {
		return nil, "", source.ErrNotFound
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, s.a.cfg.ImageURL+"/"+ref.ID, nil)
	if err != nil {
		return nil, "", err
	}
	resp, err := s.a.http.Do(req)
	if err != nil {
		return nil, "", fmt.Errorf("spotify art: %w", redactURLError(err))
	}
	switch {
	case resp.StatusCode == http.StatusNotFound:
		resp.Body.Close()
		return nil, "", source.ErrNotFound
	case resp.StatusCode != http.StatusOK:
		resp.Body.Close()
		return nil, "", fmt.Errorf("spotify art: status %d", resp.StatusCode)
	}
	typ, _, _ := mime.ParseMediaType(resp.Header.Get("Content-Type"))
	return struct {
		io.Reader
		io.Closer
	}{io.LimitReader(resp.Body, maxArt+1), resp.Body}, typ, nil
}

type apiImage struct {
	URL   string `json:"url"`
	Width int    `json:"width"`
}

type apiArtist struct {
	ID     string     `json:"id"`
	Name   string     `json:"name"`
	Images []apiImage `json:"images"`
}

type apiTrack struct {
	ID          string      `json:"id"`
	Name        string      `json:"name"`
	DurationMS  int64       `json:"duration_ms"`
	DiscNumber  int         `json:"disc_number"`
	TrackNumber int         `json:"track_number"`
	IsPlayable  *bool       `json:"is_playable"`
	Artists     []apiArtist `json:"artists"`
	Album       apiAlbum    `json:"album"`
	ExternalIDs struct {
		ISRC string `json:"isrc"`
	} `json:"external_ids"`
}

func (t apiTrack) track() (source.Track, bool) {
	if !ValidTrackID(t.ID) || (t.IsPlayable != nil && !*t.IsPlayable) {
		return source.Track{}, false
	}
	tr := source.Track{
		Ref:      source.TrackRef{Source: ID, ID: t.ID},
		Title:    t.Name,
		Artist:   artistNames(t.Artists),
		Album:    t.Album.Name,
		DiscNo:   t.DiscNumber,
		TrackNo:  t.TrackNumber,
		Duration: time.Duration(t.DurationMS) * time.Millisecond,
		ISRC:     t.ExternalIDs.ISRC,
	}
	tr.Art = artOf(t.Album.Images)
	return tr, true
}

func artistNames(artists []apiArtist) string {
	names := make([]string, 0, len(artists))
	for _, a := range artists {
		if a.Name != "" {
			names = append(names, a.Name)
		}
	}
	return strings.Join(names, ", ")
}

// artOf picks the widest image no wider than artWidth (Spotify lists widest first).
func artOf(images []apiImage) *source.ArtRef {
	best := ""
	for _, img := range images {
		id, ok := strings.CutPrefix(img.URL, "https://i.scdn.co/image/")
		if !ok || !imageID.MatchString(id) {
			continue
		}
		if best == "" || img.Width <= artWidth {
			best = id
			if img.Width <= artWidth {
				break
			}
		}
	}
	if best == "" {
		return nil
	}
	return &source.ArtRef{Source: ID, ID: best}
}
