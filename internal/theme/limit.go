package theme

import (
	"slices"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

// TagFilter keeps tracks with any of the Only tags, when there are some, and none of the Never tags.
type TagFilter struct {
	Only  []string
	Never []string
}

// Empty reports whether the filter keeps every track.
func (f TagFilter) Empty() bool { return len(f.Only) == 0 && len(f.Never) == 0 }

// Equal reports whether both filters list the same tags in the same order.
func (f TagFilter) Equal(o TagFilter) bool {
	return slices.Equal(f.Only, o.Only) && slices.Equal(f.Never, o.Never)
}

// Limit is how an event restricts music: Filter applies to filler, and with Library to the library and requests too.
type Limit struct {
	Filter     TagFilter
	Library    bool
	SearchOnly bool
}

// ActiveLimit is the active events' combined limit, naming the event behind each part.
type ActiveLimit struct {
	Limit
	FilterEvent string
	SearchEvent string
}

// CombineLimits takes the filter and its library switch from the highest-priority event with a filter; SearchOnly holds
// while any event sets it.
func CombineLimits(active []Event) ActiveLimit {
	var out ActiveLimit
	for _, e := range byPriority(active) {
		name := e.Name
		if name == "" {
			name = e.ID
		}
		if !e.Limit.Filter.Empty() {
			out.Filter, out.Library, out.FilterEvent = e.Limit.Filter, e.Limit.Library, name
		}
		if e.Limit.SearchOnly {
			out.SearchOnly, out.SearchEvent = true, name
		}
	}
	return out
}

// LibraryFilter is the filter on the library, empty when it isn't limited.
func (l ActiveLimit) LibraryFilter() TagFilter {
	if !l.Library {
		return TagFilter{}
	}
	return l.Filter
}

func (l ActiveLimit) proto() *kookboxv1.LibraryLimit {
	if !l.Library && !l.SearchOnly {
		return nil
	}
	f := l.LibraryFilter()
	out := &kookboxv1.LibraryLimit{OnlyTags: f.Only, NeverTags: f.Never, LibrarySearchOnly: l.SearchOnly}
	switch {
	case !l.SearchOnly:
		out.EventName = l.FilterEvent
	case !l.Library || l.FilterEvent == l.SearchEvent:
		out.EventName = l.SearchEvent
	default:
		out.EventName = l.FilterEvent + " and " + l.SearchEvent
	}
	return out
}
