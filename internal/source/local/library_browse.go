package local

import (
	"context"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/store"
)

// LibraryLevel is what a library listing lists.
type LibraryLevel int

// Library listing levels.
const (
	LibraryArtists LibraryLevel = iota
	LibraryArtist
	LibraryAlbum
	LibraryLoose
)

// LibraryBrowse selects one library listing. ID is the artist's (0: unknown) or the album's. Seek applies to
// LibraryArtists and replaces the page offset.
type LibraryBrowse struct {
	Level      LibraryLevel
	ID         int64
	Sources    []string
	AddedSince time.Time
	Ratings    store.Ratings
	Tag        string
	Within     store.TagLimit
	Seek       string
}

// LibraryNode is an artist, an album or an artist's loose tracks. AlbumSource is set for an album whose tracks all
// come from one source.
type LibraryNode struct {
	Level       LibraryLevel
	ID          int64
	Title       string
	Year        int
	NewestAdded time.Time
	AlbumSource string
}

// LibraryListing is one page of a library listing starting at Offset. Matched reports a seek that found an artist
// starting with the prefix.
type LibraryListing struct {
	Nodes   []LibraryNode
	Tracks  []source.Track
	More    bool
	Offset  int
	Matched bool
}

// BrowseLibrary lists the library's artists, an artist's loose tracks and albums, or an album's or loose tracks.
func (s *Source) BrowseLibrary(ctx context.Context, q LibraryBrowse, page source.Page) (LibraryListing, error) {
	page = clampPage(page)
	opts := store.BrowseOpts{Sources: q.Sources, Ratings: q.Ratings, Tag: q.Tag, Within: q.Within, Limit: page.Limit + 1, Offset: page.Offset}
	if !q.AddedSince.IsZero() {
		opts.AddedSince = q.AddedSince.UnixMilli()
	}
	out := LibraryListing{Offset: page.Offset}
	switch q.Level {
	case LibraryArtists:
		if q.Seek != "" {
			pos, matched, err := s.st.SeekArtist(ctx, opts, q.Seek)
			if err != nil {
				return out, err
			}
			out.Offset, out.Matched, opts.Offset = pos, matched, pos
		}
		rows, err := s.st.BrowseArtists(ctx, opts)
		if err != nil {
			return out, err
		}
		out.More = len(rows) > page.Limit
		for _, r := range rows[:min(len(rows), page.Limit)] {
			title := r.Name
			if r.ID == 0 {
				title = unknownTitle
			}
			out.Nodes = append(out.Nodes, LibraryNode{Level: LibraryArtist, ID: r.ID, Title: title, NewestAdded: time.UnixMilli(r.NewestAdded)})
		}
	case LibraryArtist:
		return s.browseLibraryArtist(ctx, q.ID, opts, page)
	case LibraryAlbum, LibraryLoose:
		var (
			hits []store.SearchHit
			err  error
		)
		if q.Level == LibraryAlbum {
			hits, err = s.st.BrowseAlbumTracks(ctx, q.ID, opts)
		} else {
			hits, err = s.st.BrowseLooseTracks(ctx, q.ID, opts)
		}
		if err != nil {
			return out, err
		}
		out.More = len(hits) > page.Limit
		if out.Tracks, err = s.libraryTracks(ctx, hits[:min(len(hits), page.Limit)]); err != nil {
			return out, err
		}
	}
	return out, nil
}

// browseLibraryArtist lists the artist's loose tracks node, when it has any, ahead of its albums.
func (s *Source) browseLibraryArtist(ctx context.Context, artistID int64, opts store.BrowseOpts, page source.Page) (LibraryListing, error) {
	out := LibraryListing{Offset: page.Offset}
	newest, loose, err := s.st.LooseNewest(ctx, artistID, opts)
	if err != nil {
		return out, err
	}
	limit := page.Limit
	if loose {
		if page.Offset == 0 {
			out.Nodes = append(out.Nodes, LibraryNode{Level: LibraryLoose, ID: artistID, Title: looseTitle, NewestAdded: time.UnixMilli(newest)})
			limit--
		} else {
			opts.Offset--
		}
	}
	opts.Limit = limit + 1
	rows, err := s.st.BrowseAlbums(ctx, artistID, opts)
	if err != nil {
		return out, err
	}
	out.More = len(rows) > limit
	for _, r := range rows[:min(len(rows), limit)] {
		out.Nodes = append(out.Nodes, LibraryNode{
			Level: LibraryAlbum, ID: r.ID, Title: r.Title, Year: int(r.Year), NewestAdded: time.UnixMilli(r.NewestAdded), AlbumSource: r.Source,
		})
	}
	return out, nil
}
