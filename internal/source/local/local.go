// Package local is the MusicSource for files indexed by internal/library.
package local

import (
	"bytes"
	"context"
	"database/sql"
	"errors"
	"fmt"
	"io"
	"mime"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"github.com/dhowden/tag"

	"github.com/jpmarr/kookbox/internal/library"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

const (
	unknownTitle = "Unknown artist"
	looseTitle   = "Other tracks"
	loosePrefix  = "loose:"
	maxPage      = 500
)

// Source serves the local library. FFmpeg may be empty, in which case Open returns source.ErrUnavailable.
type Source struct {
	st     *store.Store
	ffmpeg string
}

var _ source.AudioStreamSource = (*Source)(nil)

// New returns the local source over st, decoding with the ffmpeg binary at ffmpeg.
func New(st *store.Store, ffmpeg string) *Source {
	return &Source{st: st, ffmpeg: ffmpeg}
}

// ID returns "local".
func (s *Source) ID() string { return library.Source }

// Capabilities reports search, browse, art and ISRC support.
func (s *Source) Capabilities() source.Caps {
	return source.Caps{Search: true, Browse: true, Art: true, ISRC: true}
}

// Delivery reports that local tracks are decoded into the room stream.
func (s *Source) Delivery() source.DeliveryKind { return source.AudioStream }

func clampPage(p source.Page) source.Page {
	if p.Limit <= 0 || p.Limit > maxPage {
		p.Limit = maxPage
	}
	p.Offset = max(p.Offset, 0)
	return p
}

func (s *Source) trackRef(id int64) source.TrackRef {
	return source.TrackRef{Source: library.Source, ID: strconv.FormatInt(id, 10)}
}

func (s *Source) artRef(albumID int64, rev string) *source.ArtRef {
	return &source.ArtRef{Source: library.Source, ID: strconv.FormatInt(albumID, 10), Rev: rev}
}

// Search finds local tracks whose title, artist or album match every word of q as a prefix.
func (s *Source) Search(ctx context.Context, q source.Query, page source.Page) (source.Results, error) {
	page = clampPage(page)
	hits, err := s.st.SearchTracks(ctx, store.SearchOpts{Query: q.Text, Source: library.Source, Limit: page.Limit + 1, Offset: page.Offset})
	if err != nil {
		return source.Results{}, err
	}
	res := source.Results{More: len(hits) > page.Limit}
	for _, h := range hits[:min(len(hits), page.Limit)] {
		t := source.Track{
			Ref: s.trackRef(h.ID), Title: h.Title, Artist: h.ArtistName.String, Album: h.AlbumTitle.String,
			Duration: time.Duration(h.DurationMs) * time.Millisecond,
		}
		if h.HasArt {
			t.Art = s.artRef(h.AlbumID.Int64, h.ArtRev)
		}
		res.Tracks = append(res.Tracks, t)
	}
	return res, nil
}

// LibraryQuery searches library tracks from any source. With AddedSince, a rating filter or a Tag set, Text may be
// empty.
type LibraryQuery struct {
	Text       string
	Sources    []string
	AddedSince time.Time
	Ratings    store.Ratings
	Tag        string
	Within     store.TagLimit
}

// SearchLibrary searches every source's tracks in the library. Local tracks are addressed by library id,
// others by their source's own id.
func (s *Source) SearchLibrary(ctx context.Context, q LibraryQuery, page source.Page) (source.Results, error) {
	page = clampPage(page)
	opts := store.SearchOpts{Query: q.Text, Sources: q.Sources, Ratings: q.Ratings, Tag: q.Tag, Within: q.Within, Limit: page.Limit + 1, Offset: page.Offset}
	if !q.AddedSince.IsZero() {
		opts.AddedSince = q.AddedSince.UnixMilli()
	}
	hits, err := s.st.SearchTracks(ctx, opts)
	if err != nil {
		return source.Results{}, err
	}
	res := source.Results{More: len(hits) > page.Limit}
	res.Tracks, err = s.libraryTracks(ctx, hits[:min(len(hits), page.Limit)])
	return res, err
}

func (s *Source) libraryTracks(ctx context.Context, hits []store.SearchHit) ([]source.Track, error) {
	ids := make([]int64, len(hits))
	for i, h := range hits {
		ids[i] = h.ID
	}
	tags, err := s.st.TrackTags(ctx, ids)
	if err != nil {
		return nil, err
	}
	out := make([]source.Track, len(hits))
	for i, h := range hits {
		out[i] = s.libraryTrack(h)
		out[i].Tags = tags[h.ID]
	}
	return out, nil
}

func (s *Source) libraryTrack(h store.SearchHit) source.Track {
	t := source.Track{
		Ref: source.TrackRef{Source: h.Source, ID: h.SourceRef}, Title: h.Title, Artist: h.ArtistName.String,
		Album: h.AlbumTitle.String, Duration: time.Duration(h.DurationMs) * time.Millisecond, ISRC: h.ISRC,
		AddedAt: time.UnixMilli(h.AddedAt), Rating: h.Rating,
	}
	switch {
	case h.Source == library.Source:
		t.Ref = s.trackRef(h.ID)
		if h.HasArt {
			t.Art = s.artRef(h.AlbumID.Int64, h.ArtRev)
		}
	case h.ArtRef != "":
		t.Art = &source.ArtRef{Source: h.Source, ID: h.ArtRef}
	}
	return t
}

// Browse lists artists (root), an artist's albums, or an album's tracks.
func (s *Source) Browse(ctx context.Context, node source.NodeRef, page source.Page) (source.Results, error) {
	if node.Source != library.Source {
		return source.Results{}, source.ErrNotFound
	}
	page = clampPage(page)
	switch node.Kind {
	case source.NodeRoot:
		return s.browseRoot(ctx, page)
	case source.NodeArtist:
		id, err := parseID(node.ID)
		if err != nil {
			return source.Results{}, err
		}
		return s.browseArtist(ctx, id, page)
	case source.NodeAlbum:
		if rest, ok := strings.CutPrefix(node.ID, loosePrefix); ok {
			id, err := parseID(rest)
			if err != nil {
				return source.Results{}, err
			}
			return s.browseLoose(ctx, id, page)
		}
		id, err := parseID(node.ID)
		if err != nil {
			return source.Results{}, err
		}
		return s.browseAlbum(ctx, id, page)
	}
	return source.Results{}, source.ErrNotFound
}

func parseID(s string) (int64, error) {
	id, err := strconv.ParseInt(s, 10, 64)
	if err != nil || id < 0 {
		return 0, source.ErrNotFound
	}
	return id, nil
}

// withLead pages over one optional synthetic node followed by a query's rows.
func withLead[T any](page source.Page, lead *source.Node, list func(off, lim int64) ([]T, error), conv func(T) source.Node) ([]source.Node, bool, error) {
	var nodes []source.Node
	off, lim := page.Offset, page.Limit
	if lead != nil {
		if off == 0 {
			nodes = append(nodes, *lead)
			lim--
		} else {
			off--
		}
	}
	rows, err := list(int64(off), int64(lim+1))
	if err != nil {
		return nil, false, err
	}
	more := len(rows) > lim
	for _, r := range rows[:min(len(rows), lim)] {
		nodes = append(nodes, conv(r))
	}
	return nodes, more, nil
}

func (s *Source) browseRoot(ctx context.Context, page source.Page) (source.Results, error) {
	unknown, err := s.st.HasUnknownArtist(ctx, library.Source)
	if err != nil {
		return source.Results{}, err
	}
	var lead *source.Node
	if unknown {
		lead = &source.Node{Ref: source.NodeRef{Source: library.Source, Kind: source.NodeArtist, ID: "0"}, Title: unknownTitle}
	}
	nodes, more, err := withLead(page, lead,
		func(off, lim int64) ([]db.ListArtistsForSourceRow, error) {
			return s.st.ListArtistsForSource(ctx, db.ListArtistsForSourceParams{Source: library.Source, Off: off, Lim: lim})
		},
		func(r db.ListArtistsForSourceRow) source.Node {
			return source.Node{Ref: source.NodeRef{Source: library.Source, Kind: source.NodeArtist, ID: strconv.FormatInt(r.ID, 10)}, Title: r.Name}
		})
	return source.Results{Nodes: nodes, More: more}, err
}

func (s *Source) browseArtist(ctx context.Context, artistID int64, page source.Page) (source.Results, error) {
	artist := sql.NullInt64{Int64: artistID, Valid: true}
	loose, err := s.st.HasLooseTracks(ctx, db.HasLooseTracksParams{ArtistID: artist, Source: library.Source})
	if err != nil {
		return source.Results{}, err
	}
	var lead *source.Node
	if loose {
		lead = &source.Node{Ref: source.NodeRef{Source: library.Source, Kind: source.NodeAlbum, ID: loosePrefix + strconv.FormatInt(artistID, 10)}, Title: looseTitle}
	}
	nodes, more, err := withLead(page, lead,
		func(off, lim int64) ([]db.ListAlbumsForArtistRow, error) {
			return s.st.ListAlbumsForArtist(ctx, db.ListAlbumsForArtistParams{ArtistID: artist, Source: library.Source, Off: off, Lim: lim})
		},
		func(r db.ListAlbumsForArtistRow) source.Node {
			return source.Node{Ref: source.NodeRef{Source: library.Source, Kind: source.NodeAlbum, ID: strconv.FormatInt(r.ID, 10)}, Title: r.Title, Year: int(r.Year.Int64)}
		})
	if err == nil && len(nodes) == 0 && page.Offset == 0 {
		return source.Results{}, source.ErrNotFound
	}
	return source.Results{Nodes: nodes, More: more}, err
}

func (s *Source) browseAlbum(ctx context.Context, albumID int64, page source.Page) (source.Results, error) {
	rows, err := s.st.ListTracksForAlbum(ctx, db.ListTracksForAlbumParams{
		AlbumID: sql.NullInt64{Int64: albumID, Valid: true}, Source: library.Source, Off: int64(page.Offset), Lim: int64(page.Limit + 1),
	})
	if err != nil {
		return source.Results{}, err
	}
	if len(rows) == 0 && page.Offset == 0 {
		return source.Results{}, source.ErrNotFound
	}
	album, err := s.st.GetAlbumArt(ctx, albumID)
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		return source.Results{}, err
	}
	res := source.Results{More: len(rows) > page.Limit}
	for _, r := range rows[:min(len(rows), page.Limit)] {
		t := source.Track{
			Ref: s.trackRef(r.ID), Title: r.Title, Artist: r.ArtistName.String,
			DiscNo: int(r.DiscNo.Int64), TrackNo: int(r.TrackNo.Int64), Duration: time.Duration(r.DurationMs) * time.Millisecond,
		}
		if album.ArtPath.Valid {
			t.Art = s.artRef(albumID, album.ArtRev)
		}
		res.Tracks = append(res.Tracks, t)
	}
	return res, nil
}

func (s *Source) browseLoose(ctx context.Context, artistID int64, page source.Page) (source.Results, error) {
	rows, err := s.st.ListLooseTracks(ctx, db.ListLooseTracksParams{
		ArtistID: sql.NullInt64{Int64: artistID, Valid: true}, Source: library.Source, Off: int64(page.Offset), Lim: int64(page.Limit + 1),
	})
	if err != nil {
		return source.Results{}, err
	}
	res := source.Results{More: len(rows) > page.Limit}
	for _, r := range rows[:min(len(rows), page.Limit)] {
		res.Tracks = append(res.Tracks, source.Track{
			Ref: s.trackRef(r.ID), Title: r.Title, Artist: r.ArtistName.String,
			DiscNo: int(r.DiscNo.Int64), TrackNo: int(r.TrackNo.Int64), Duration: time.Duration(r.DurationMs) * time.Millisecond,
		})
	}
	return res, nil
}

func (s *Source) lookup(ctx context.Context, ref source.TrackRef) (db.GetTrackViewRow, error) {
	if ref.Source != library.Source {
		return db.GetTrackViewRow{}, source.ErrNotFound
	}
	id, err := parseID(ref.ID)
	if err != nil {
		return db.GetTrackViewRow{}, err
	}
	v, err := s.st.GetTrackView(ctx, id)
	if errors.Is(err, sql.ErrNoRows) || (err == nil && (v.RemovedAt.Valid || v.Source != library.Source)) {
		return db.GetTrackViewRow{}, source.ErrNotFound
	}
	return v, err
}

// Resolve returns a live local track, or source.ErrNotFound.
func (s *Source) Resolve(ctx context.Context, ref source.TrackRef) (source.Track, error) {
	v, err := s.lookup(ctx, ref)
	if err != nil {
		return source.Track{}, err
	}
	t := source.Track{
		Ref: s.trackRef(v.ID), Title: v.Title, Artist: v.ArtistName.String, Album: v.AlbumTitle.String,
		DiscNo: int(v.DiscNo.Int64), TrackNo: int(v.TrackNo.Int64), Duration: time.Duration(v.DurationMs) * time.Millisecond,
		ISRC: v.Isrc.String,
	}
	if v.AlbumArtPath.Valid {
		t.Art = s.artRef(v.AlbumID.Int64, v.AlbumArtRev.String)
	}
	return t, nil
}

// Art opens an album's sidecar image or embedded picture.
func (s *Source) Art(ctx context.Context, ref source.ArtRef) (io.ReadCloser, string, error) {
	if ref.Source != library.Source {
		return nil, "", source.ErrNotFound
	}
	id, err := parseID(ref.ID)
	if err != nil {
		return nil, "", err
	}
	album, err := s.st.GetAlbumArt(ctx, id)
	path := album.ArtPath
	if errors.Is(err, sql.ErrNoRows) || (err == nil && !path.Valid) {
		return nil, "", source.ErrNotFound
	}
	if err != nil {
		return nil, "", err
	}
	if typ := mime.TypeByExtension(strings.ToLower(filepath.Ext(path.String))); strings.HasPrefix(typ, "image/") {
		f, err := library.OpenRegular(path.String)
		if errors.Is(err, os.ErrNotExist) {
			return nil, "", source.ErrNotFound
		}
		return f, typ, err
	}
	return embeddedPicture(path.String)
}

func embeddedPicture(path string) (io.ReadCloser, string, error) {
	f, err := library.OpenRegular(path)
	if errors.Is(err, os.ErrNotExist) {
		return nil, "", source.ErrNotFound
	}
	if err != nil {
		return nil, "", err
	}
	defer f.Close()
	pic, err := readPicture(f)
	if err != nil {
		return nil, "", errors.Join(source.ErrNotFound, err)
	}
	if pic == nil || len(pic.Data) == 0 {
		return nil, "", source.ErrNotFound
	}
	typ := pic.MIMEType
	if !strings.HasPrefix(typ, "image/") {
		typ = mime.TypeByExtension("." + strings.ToLower(pic.Ext))
	}
	if typ == "" {
		typ = "application/octet-stream"
	}
	return io.NopCloser(bytes.NewReader(pic.Data)), typ, nil
}

func readPicture(r io.ReadSeeker) (pic *tag.Picture, err error) {
	defer func() {
		if p := recover(); p != nil {
			pic, err = nil, fmt.Errorf("tag parser panic: %v", p)
		}
	}()
	md, err := tag.ReadFrom(r)
	if err != nil {
		return nil, err
	}
	return md.Picture(), nil
}
