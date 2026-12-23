package spotify

import (
	"context"
	"net/http"
	"net/url"
	"strconv"

	"github.com/jpmarr/kookbox/internal/source"
)

const albumPage = 50

// Album is the Spotify album a track belongs to.
type Album struct {
	ID     string
	Name   string
	Tracks int
	Art    *source.ArtRef
}

// TrackAlbum reads the album a track belongs to.
func (a *Account) TrackAlbum(ctx context.Context, trackID string) (Album, error) {
	if !ValidTrackID(trackID) {
		return Album{}, source.ErrNotFound
	}
	var t apiTrack
	if _, err := a.call(ctx, http.MethodGet, "/tracks/"+trackID, nil, nil, &t); err != nil {
		return Album{}, err
	}
	if !idPattern.MatchString(t.Album.ID) {
		return Album{}, source.ErrNotFound
	}
	return t.Album.album(), nil
}

// AlbumItems reads up to 50 of an album's tracks from offset. Skipped counts tracks Spotify no longer serves.
func (a *Account) AlbumItems(ctx context.Context, al Album, offset int) (tracks []source.Track, skipped int, more bool, err error) {
	var body apiTracks
	q := url.Values{"limit": {strconv.Itoa(albumPage)}, "offset": {strconv.Itoa(offset)}}
	if _, err := a.call(ctx, http.MethodGet, "/albums/"+al.ID+"/tracks", q, nil, &body); err != nil {
		return nil, 0, false, err
	}
	tracks, skipped = body.of(al)
	return tracks, skipped, body.more(), nil
}

type apiTracks struct {
	Items []apiTrack `json:"items"`
	Next  *string    `json:"next"`
}

func (p apiTracks) more() bool { return p.Next != nil && len(p.Items) > 0 }

func (p apiTracks) of(al Album) (tracks []source.Track, skipped int) {
	for _, it := range p.Items {
		t, ok := it.track()
		if !ok {
			skipped++
			continue
		}
		t.Album, t.Art = al.Name, al.Art
		tracks = append(tracks, t)
	}
	return tracks, skipped
}
