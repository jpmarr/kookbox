package main

import (
	"cmp"
	"context"
	"slices"
	"strings"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/library"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/local"
	"github.com/jpmarr/kookbox/internal/source/spotify"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/theme"
)

const (
	libraryGroup      = "library"
	defaultSearchPage = 20
	maxSearchPage     = 50
	remoteSearchPage  = 10
	maxRemotePage     = 20
	searchBudget      = 1500 * time.Millisecond
	recentlyAdded     = 7 * 24 * time.Hour
)

type librarySearch interface {
	SearchLibrary(ctx context.Context, q local.LibraryQuery, page source.Page) (source.Results, error)
	BrowseLibrary(ctx context.Context, q local.LibraryBrowse, page source.Page) (local.LibraryListing, error)
}

type sourceSearcher struct {
	lib    librarySearch
	cat    *catalog
	access *auth.Access
	roomID func(ctx context.Context, slug string) (int64, error)
	users  userLookup
	limits func(slug string) theme.ActiveLimit
	cache  *searchCache
	budget time.Duration
	now    func() time.Time
}

var _ gateway.Searcher = (*sourceSearcher)(nil)

type group struct {
	source string
	nodes  []source.Node
	tracks []source.Track
	more   bool
	status kookboxv1.SearchGroupStatus
	detail string
	offset int
}

// libFilter narrows a library listing; any part of it but within keeps the listing to the library.
type libFilter struct {
	filter  kookboxv1.SearchFilter
	ratings store.Ratings
	tag     string
	within  store.TagLimit
}

func (f libFilter) set() bool {
	return f.filter != kookboxv1.SearchFilter_SEARCH_FILTER_UNSPECIFIED || f.tag != ""
}

func searchErr(code kookboxv1.ErrorCode, detail string) *kookboxv1.Error {
	return &kookboxv1.Error{Code: code, Detail: detail}
}

// Search answers one group, or with Merged one group per source usable in the room, library first.
// A non-merged Total is a lower bound: sources only report whether more results exist.
func (s *sourceSearcher) Search(ctx context.Context, p auth.Principal, roomSlug string, q *kookboxv1.Search) (*kookboxv1.SearchResult, *kookboxv1.Error) {
	if s.access != nil && !s.access.CanSearch(p.UserID) {
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "join a room to search")
	}
	text := strings.TrimSpace(q.GetQuery())
	f := libFilter{filter: effectiveFilter(q.GetFilter(), q.GetRatedBy()), tag: q.GetTag()}
	if f.tag != "" && !theme.ValidSlug(f.tag) {
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown tag")
	}
	if text == "" && !f.set() {
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "empty query")
	}
	merged := q.GetMerged() && q.GetSource() == ""
	if src := q.GetSource(); merged || (src != "" && src != libraryGroup && src != library.Source) {
		var cancel context.CancelFunc
		ctx, cancel = context.WithTimeout(ctx, cmp.Or(s.budget, searchBudget))
		defer cancel()
	}
	var e *kookboxv1.Error
	if f.ratings, e = s.ratings(ctx, p, f.filter, q.GetRatedBy()); e != nil {
		return nil, e
	}
	limit := s.limit(roomSlug)
	f.within = libraryWithin(limit)
	if merged {
		return s.merged(ctx, roomSlug, text, f, limit.SearchOnly), nil
	}
	if src := q.GetSource(); limit.SearchOnly && src != "" && src != libraryGroup && src != library.Source {
		return nil, libraryOnly(limit)
	}
	return s.single(ctx, roomSlug, text, f, q)
}

func (s *sourceSearcher) single(ctx context.Context, roomSlug, text string, f libFilter,
	q *kookboxv1.Search) (*kookboxv1.SearchResult, *kookboxv1.Error) {
	src := cmp.Or(q.GetSource(), libraryGroup)
	if src == library.Source {
		src = libraryGroup
	}
	switch {
	case src != libraryGroup && f.set():
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "filters apply to the library only")
	case src != libraryGroup && s.cat.byID[src] == nil:
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown source")
	}
	roomID, e := s.room(ctx, roomSlug, src)
	if e != nil {
		return nil, e
	}
	playable := s.playable(ctx, roomID)
	if reason := playable[src]; src != libraryGroup && reason != "" {
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, reason)
	}
	g := s.search(ctx, src, text, f, playable, int(q.GetPage()), int(q.GetPageSize()))
	switch {
	case g.status == kookboxv1.SearchGroupStatus_SEARCH_GROUP_STATUS_OK:
	case src == libraryGroup && g.status == kookboxv1.SearchGroupStatus_SEARCH_GROUP_STATUS_TIMED_OUT:
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "search took too long, try again")
	case src == libraryGroup:
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "search failed")
	default:
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, cmp.Or(g.detail, sourceLabel(src)+" search failed"))
	}
	rendered := render(&g, alsoOnIndex([]*group{&g}))
	out := &kookboxv1.SearchResult{Page: q.GetPage(), Tracks: rendered.Tracks, Groups: []*kookboxv1.SearchGroup{rendered}}
	if n := len(out.Tracks); n > 0 {
		out.Total = uint32(g.offset + n)
		if g.more {
			out.Total++
		}
	}
	return out, nil
}

func (s *sourceSearcher) room(ctx context.Context, slug, src string) (int64, *kookboxv1.Error) {
	var id int64
	err := context.Canceled
	if slug != "" && s.roomID != nil {
		id, err = s.roomID(ctx, slug)
	}
	if err != nil && src != libraryGroup {
		return 0, searchErr(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "join a room to search "+sourceLabel(src))
	}
	if err != nil {
		return 0, nil
	}
	return id, nil
}

// playable maps each configured source to "" when it can play in the room, or the reason it can't.
func (s *sourceSearcher) playable(ctx context.Context, roomID int64) map[string]string {
	out := map[string]string{}
	for _, src := range s.cat.sources {
		id := src.ID()
		if id == spotify.ID && roomID == 0 {
			out[id] = "join a room to search Spotify"
			continue
		}
		out[id] = s.cat.searchReason(ctx, roomID, id)
	}
	return out
}

func (s *sourceSearcher) merged(ctx context.Context, roomSlug, text string, f libFilter, libraryOnly bool) *kookboxv1.SearchResult {
	roomID, _ := s.room(ctx, roomSlug, libraryGroup)
	playable := s.playable(ctx, roomID)
	order := []string{libraryGroup}
	if !f.set() && !libraryOnly && roomID != 0 {
		for _, src := range s.cat.Remote() {
			if playable[src.ID()] == "" {
				order = append(order, src.ID())
			}
		}
	}
	type answer struct {
		i int
		g group
	}
	answers := make(chan answer, len(order))
	for i, src := range order {
		go func() { answers <- answer{i, s.search(ctx, src, text, f, playable, 0, 0)} }()
	}
	groups := make([]*group, len(order))
	collect := func(a answer) { groups[a.i] = &a.g }
	for pending := len(order); pending > 0; pending-- {
		select {
		case a := <-answers:
			collect(a)
			continue
		case <-ctx.Done():
		}
		for drained := false; !drained; {
			select {
			case a := <-answers:
				collect(a)
			default:
				drained = true
			}
		}
		break
	}
	for i, src := range order {
		if groups[i] == nil {
			groups[i] = &group{source: src, status: kookboxv1.SearchGroupStatus_SEARCH_GROUP_STATUS_TIMED_OUT}
		}
	}
	dropShown(groups)
	idx := alsoOnIndex(groups)
	out := &kookboxv1.SearchResult{}
	for _, g := range groups {
		out.Groups = append(out.Groups, render(g, idx))
	}
	return out
}

func (s *sourceSearcher) search(ctx context.Context, src, text string, f libFilter,
	playable map[string]string, page, size int) group {
	g := group{source: src}
	var (
		res source.Results
		err error
	)
	if src == libraryGroup {
		size = clampSize(size, defaultSearchPage, maxSearchPage)
		g.offset = page * size
		q := local.LibraryQuery{Text: text, Sources: playableSources(playable), Ratings: f.ratings, Tag: f.tag, Within: f.within}
		if f.filter == kookboxv1.SearchFilter_SEARCH_FILTER_RECENTLY_ADDED {
			q.AddedSince = s.clock().Add(-recentlyAdded)
		}
		res, err = s.lib.SearchLibrary(ctx, q, source.Page{Offset: g.offset, Limit: size})
	} else {
		size = clampSize(size, remoteSearchPage, maxRemotePage)
		g.offset = page * size
		res, err = s.cache.search(ctx, s.cat.byID[src], text, source.Page{Offset: g.offset, Limit: size})
		if err == nil && s.cat.art != nil {
			s.cat.art.harvest(res.Tracks)
		}
	}
	switch {
	case err == nil:
		g.nodes, g.tracks, g.more, g.status = res.Nodes, slices.Clone(res.Tracks), res.More, kookboxv1.SearchGroupStatus_SEARCH_GROUP_STATUS_OK
	case ctx.Err() != nil:
		g.status = kookboxv1.SearchGroupStatus_SEARCH_GROUP_STATUS_TIMED_OUT
	case src == libraryGroup:
		s.cat.log.Error("library search failed", "err", err)
		g.status = kookboxv1.SearchGroupStatus_SEARCH_GROUP_STATUS_FAILED
	default:
		s.cat.log.Warn("search failed", "source", src, "err", err)
		g.status = kookboxv1.SearchGroupStatus_SEARCH_GROUP_STATUS_FAILED
		if g.detail = s.cat.searchError(src, err); g.detail != "" {
			g.status = kookboxv1.SearchGroupStatus_SEARCH_GROUP_STATUS_UNAVAILABLE
		}
	}
	return g
}

func (s *sourceSearcher) limit(slug string) theme.ActiveLimit {
	if s.limits == nil {
		return theme.ActiveLimit{}
	}
	return s.limits(slug)
}

func libraryWithin(l theme.ActiveLimit) store.TagLimit {
	f := l.LibraryFilter()
	return store.TagLimit{Only: f.Only, Never: f.Never}
}

func (s *sourceSearcher) clock() time.Time {
	if s.now != nil {
		return s.now()
	}
	return time.Now()
}

func playableSources(playable map[string]string) []string {
	var out []string
	for id, reason := range playable {
		if reason == "" {
			out = append(out, id)
		}
	}
	slices.Sort(out)
	return out
}

func clampSize(size, def, most int) int {
	if size <= 0 {
		return def
	}
	return min(size, most)
}

func dropShown(groups []*group) {
	shown := map[source.TrackRef]*source.Track{}
	for i := range groups[0].tracks {
		shown[groups[0].tracks[i].Ref] = &groups[0].tracks[i]
	}
	for _, g := range groups[1:] {
		g.tracks = slices.DeleteFunc(g.tracks, func(t source.Track) bool {
			lib := shown[t.Ref]
			if lib != nil && lib.Art == nil {
				lib.Art = t.Art
			}
			return lib != nil
		})
	}
}

func alsoOnIndex(groups []*group) map[string][]string {
	idx := map[string][]string{}
	for _, g := range groups {
		for _, t := range g.tracks {
			if isrc := library.NormaliseISRC(t.ISRC); isrc != "" && !slices.Contains(idx[isrc], t.Ref.Source) {
				idx[isrc] = append(idx[isrc], t.Ref.Source)
			}
		}
	}
	return idx
}

func alsoOn(idx map[string][]string, t source.Track) []string {
	var out []string
	for _, src := range idx[library.NormaliseISRC(t.ISRC)] {
		if src != t.Ref.Source {
			out = append(out, sourceLabel(src))
		}
	}
	return out
}

func render(g *group, idx map[string][]string) *kookboxv1.SearchGroup {
	label := "Library"
	if g.source != libraryGroup {
		label = sourceLabel(g.source)
	}
	out := &kookboxv1.SearchGroup{Source: g.source, Label: label, More: g.more, Status: g.status, Detail: g.detail}
	for _, n := range g.nodes {
		out.Nodes = append(out.Nodes, renderSourceNode(n))
	}
	for _, t := range g.tracks {
		out.Tracks = append(out.Tracks, renderTrack(t, alsoOn(idx, t)))
	}
	return out
}

func renderTrack(t source.Track, also []string) *kookboxv1.Track {
	out := &kookboxv1.Track{
		Ref:        &kookboxv1.TrackRef{Source: t.Ref.Source, Id: t.Ref.ID},
		Title:      validUTF8(t.Title),
		Artist:     validUTF8(t.Artist),
		Album:      validUTF8(t.Album),
		DurationMs: uint32(t.Duration.Milliseconds()),
		ArtUrl:     t.Art.Path(),
		Link:       remoteLink(t.Ref),
		AlsoOn:     also,
		Tags:       t.Tags,
	}
	if !t.AddedAt.IsZero() {
		added := t.AddedAt.UnixMilli()
		out.AddedUnixMs = &added
	}
	if t.Rating > 0 {
		stars := uint32(t.Rating)
		out.Rating = &stars
	}
	return out
}

func remoteLink(ref source.TrackRef) string {
	if ref.Source == spotify.ID {
		return "https://open.spotify.com/track/" + ref.ID
	}
	return ""
}

func validUTF8(s string) string { return strings.ToValidUTF8(s, "�") }

func libraryOnly(l theme.ActiveLimit) *kookboxv1.Error {
	return searchErr(kookboxv1.ErrorCode_ERROR_CODE_DENIED, l.SearchEvent+" is on: only the library can be searched")
}
