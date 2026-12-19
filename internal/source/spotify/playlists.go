package spotify

import (
	"cmp"
	"context"
	"errors"
	"net/http"
	"net/url"
	"regexp"
	"strconv"
	"strings"

	"github.com/jpmarr/kookbox/internal/source"
)

const (
	playlistPage = 50
	itemsPage    = 100
)

var (
	// ErrNotOwnPlaylist is returned for a playlist the linked account neither owns nor collaborates on:
	// Spotify only shares the items of those.
	ErrNotOwnPlaylist = errors.New("spotify: not the linked account's playlist")
	// ErrPlaylistUnavailable is returned when the playlist doesn't exist or is one of Spotify's own.
	ErrPlaylistUnavailable = errors.New("spotify: playlist unavailable")
)

var (
	playlistID  = regexp.MustCompile(`^[0-9A-Za-z]{22}$`)
	playlistURL = regexp.MustCompile(`^https?://open\.spotify\.com/(?:intl-[a-z-]+/)?(?:embed/)?playlist/([0-9A-Za-z]{22})(?:[/?#].*)?$`)
)

// Playlist is one of the linked account's playlists.
type Playlist struct {
	ID            string
	Name          string
	Owner         string
	Collaborative bool
	Tracks        int
	// Own reports a playlist whose items Spotify will share: owned by, or collaborative for, the linked account.
	Own bool
}

// PlaylistPage is a page of the linked account's playlists; Next is the offset of the page after it.
type PlaylistPage struct {
	Playlists []Playlist
	Total     int
	More      bool
	Next      int
}

// ParsePlaylistRef reads a playlist id from an open.spotify.com link, a spotify:playlist: URI or a bare id.
func ParsePlaylistRef(s string) (string, bool) {
	s = strings.TrimSpace(s)
	if id, ok := strings.CutPrefix(s, "spotify:playlist:"); ok {
		return id, playlistID.MatchString(id)
	}
	if m := playlistURL.FindStringSubmatch(s); m != nil {
		return m[1], true
	}
	return s, playlistID.MatchString(s)
}

type apiPlaylist struct {
	ID            string `json:"id"`
	Name          string `json:"name"`
	Collaborative bool   `json:"collaborative"`
	Owner         struct {
		ID          string `json:"id"`
		DisplayName string `json:"display_name"`
	} `json:"owner"`
	Items *struct {
		Total int `json:"total"`
	} `json:"items"`
	Tracks *struct {
		Total int `json:"total"`
	} `json:"tracks"`
}

func (p apiPlaylist) playlist(me string) Playlist {
	out := Playlist{
		ID: p.ID, Name: p.Name, Owner: cmp.Or(p.Owner.DisplayName, p.Owner.ID), Collaborative: p.Collaborative,
		Own: p.Owner.ID == me || p.Collaborative,
	}
	switch {
	case p.Items != nil:
		out.Tracks = p.Items.Total
	case p.Tracks != nil:
		out.Tracks = p.Tracks.Total
	}
	return out
}

func (a *Account) me(ctx context.Context) (string, error) {
	var me struct {
		ID string `json:"id"`
	}
	if _, err := a.call(ctx, http.MethodGet, "/me", nil, nil, &me); err != nil {
		return "", err
	}
	return me.ID, nil
}

// Playlists lists a page of the playlists the linked account owns or follows.
func (a *Account) Playlists(ctx context.Context, offset int) (PlaylistPage, error) {
	me, err := a.me(ctx)
	if err != nil {
		return PlaylistPage{}, err
	}
	var body struct {
		Items []apiPlaylist `json:"items"`
		Total int           `json:"total"`
		Next  *string       `json:"next"`
	}
	q := url.Values{"limit": {strconv.Itoa(playlistPage)}, "offset": {strconv.Itoa(max(0, offset))}}
	if _, err := a.call(ctx, http.MethodGet, "/me/playlists", q, nil, &body); err != nil {
		return PlaylistPage{}, err
	}
	out := PlaylistPage{Playlists: make([]Playlist, 0, len(body.Items)), Total: body.Total,
		More: body.Next != nil && len(body.Items) > 0, Next: max(0, offset) + len(body.Items)}
	for _, p := range body.Items {
		if p.ID != "" {
			out.Playlists = append(out.Playlists, p.playlist(me))
		}
	}
	return out, nil
}

// Playlist reads one playlist's details, refusing one whose items Spotify won't share.
func (a *Account) Playlist(ctx context.Context, id string) (Playlist, error) {
	if !playlistID.MatchString(id) {
		return Playlist{}, ErrPlaylistUnavailable
	}
	me, err := a.me(ctx)
	if err != nil {
		return Playlist{}, err
	}
	var p apiPlaylist
	_, err = a.call(ctx, http.MethodGet, "/playlists/"+id, nil, nil, &p)
	if err != nil {
		return Playlist{}, playlistError(err)
	}
	out := p.playlist(me)
	if !out.Own {
		return out, ErrNotOwnPlaylist
	}
	if p.Owner.ID != me {
		q := url.Values{"limit": {"1"}, "additional_types": {"track"}}
		if _, err := a.call(ctx, http.MethodGet, "/playlists/"+id+"/items", q, nil, nil); err != nil {
			return out, playlistError(err)
		}
	}
	return out, nil
}

// PlaylistItems reads up to 100 tracks from offset. Skipped counts items that aren't importable tracks: episodes,
// local files, and tracks Spotify no longer serves.
func (a *Account) PlaylistItems(ctx context.Context, id string, offset int) (tracks []source.Track, skipped int, more bool, err error) {
	var body struct {
		Items []struct {
			IsLocal bool          `json:"is_local"`
			Item    *playlistItem `json:"item"`
			Track   *playlistItem `json:"track"`
		} `json:"items"`
		Next *string `json:"next"`
	}
	q := url.Values{"limit": {strconv.Itoa(itemsPage)}, "offset": {strconv.Itoa(offset)}, "additional_types": {"track"}}
	if _, err := a.call(ctx, http.MethodGet, "/playlists/"+id+"/items", q, nil, &body); err != nil {
		return nil, 0, false, playlistError(err)
	}
	for _, it := range body.Items {
		item := it.Item
		if item == nil {
			item = it.Track
		}
		if it.IsLocal || item == nil || (item.Type != "" && item.Type != "track") {
			skipped++
			continue
		}
		t, ok := item.track()
		if !ok {
			skipped++
			continue
		}
		tracks = append(tracks, t)
	}
	return tracks, skipped, body.Next != nil && len(body.Items) > 0, nil
}

type playlistItem struct {
	apiTrack
	Type string `json:"type"`
}

func playlistError(err error) error {
	var ae *APIError
	switch {
	case errors.Is(err, source.ErrNotFound):
		return ErrPlaylistUnavailable
	case errors.As(err, &ae) && ae.Status == http.StatusForbidden:
		return ErrNotOwnPlaylist
	}
	return err
}
