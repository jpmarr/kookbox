package spotify

import (
	"context"
	"net/http"
	"net/url"
	"strconv"

	"github.com/jpmarr/kookbox/internal/source"
)

type apiAlbum struct {
	ID          string      `json:"id"`
	Name        string      `json:"name"`
	Type        string      `json:"album_type"`
	ReleaseDate string      `json:"release_date"`
	TotalTracks int         `json:"total_tracks"`
	Artists     []apiArtist `json:"artists"`
	Images      []apiImage  `json:"images"`
}

func (a apiAlbum) album() Album {
	return Album{ID: a.ID, Name: a.Name, Tracks: a.TotalTracks, Art: artOf(a.Images)}
}

func (a apiAlbum) artist() string { return artistNames(a.Artists) }

func (a apiAlbum) kind() string {
	if a.Type == "single" {
		return "Single"
	}
	return ""
}

func (a apiAlbum) node(subtitle string) (source.Node, bool) {
	year := 0
	if len(a.ReleaseDate) >= 4 {
		year, _ = strconv.Atoi(a.ReleaseDate[:4])
	}
	return source.Node{
		Ref:   source.NodeRef{Source: ID, Kind: source.NodeAlbum, ID: a.ID},
		Title: a.Name, Year: year, Subtitle: subtitle, Art: artOf(a.Images),
	}, idPattern.MatchString(a.ID)
}

func (a apiArtist) node() (source.Node, bool) {
	return source.Node{
		Ref:   source.NodeRef{Source: ID, Kind: source.NodeArtist, ID: a.ID},
		Title: a.Name, Art: artOf(a.Images),
	}, idPattern.MatchString(a.ID)
}

// Browse lists an artist's albums and singles a page at a time, or all of an album's playable tracks from
// page.Offset. Spotify has no root to browse.
func (s *Source) Browse(ctx context.Context, node source.NodeRef, page source.Page) (source.Results, error) {
	if node.Source != ID || !idPattern.MatchString(node.ID) {
		return source.Results{}, source.ErrNotFound
	}
	switch node.Kind {
	case source.NodeArtist:
		return s.artistAlbums(ctx, node.ID, page)
	case source.NodeAlbum:
		return s.albumTracks(ctx, node.ID, page.Offset)
	}
	return source.Results{}, source.ErrNotFound
}

func (s *Source) artistAlbums(ctx context.Context, id string, page source.Page) (source.Results, error) {
	var body struct {
		Items []apiAlbum `json:"items"`
		Next  *string    `json:"next"`
	}
	q := url.Values{
		"include_groups": {"album,single"},
		"limit":          {strconv.Itoa(min(page.Limit, pageSize))},
		"offset":         {strconv.Itoa(page.Offset)},
	}
	if _, err := s.a.call(ctx, http.MethodGet, "/artists/"+id+"/albums", q, nil, &body); err != nil {
		return source.Results{}, err
	}
	out := source.Results{More: body.Next != nil && len(body.Items) > 0}
	for _, al := range body.Items {
		if n, ok := al.node(al.kind()); ok {
			out.Nodes = append(out.Nodes, n)
		}
	}
	return out, nil
}

func (s *Source) albumTracks(ctx context.Context, id string, offset int) (source.Results, error) {
	var body struct {
		apiAlbum
		Tracks apiTracks `json:"tracks"`
	}
	if _, err := s.a.call(ctx, http.MethodGet, "/albums/"+id, nil, nil, &body); err != nil {
		return source.Results{}, err
	}
	al := body.album()
	al.ID = id
	tracks, _ := body.Tracks.of(al)
	for read, more := len(body.Tracks.Items), body.Tracks.more(); more; read += albumPage {
		next, _, m, err := s.a.AlbumItems(ctx, al, read)
		if err != nil {
			return source.Results{}, err
		}
		tracks, more = append(tracks, next...), m
	}
	return source.Results{Tracks: tracks[min(offset, len(tracks)):]}, nil
}
