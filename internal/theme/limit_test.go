package theme

import (
	"testing"

	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

func TestCombineLimits(t *testing.T) {
	xmas := Event{ID: "xmas", Name: "Christmas", Priority: 1, Limit: Limit{Filter: TagFilter{Only: []string{"xmas"}}, Library: true}}
	party := Event{ID: "party", Priority: 5, Limit: Limit{Filter: TagFilter{Never: []string{"slow"}}}}
	quiz := Event{ID: "quiz", Name: "Quiz", Priority: 3, Limit: Limit{SearchOnly: true}}
	plain := Event{ID: "plain", Priority: 9}
	for name, c := range map[string]struct {
		events []Event
		want   *kookboxv1.LibraryLimit
		filter TagFilter
	}{
		"none":                      {[]Event{plain}, nil, TagFilter{}},
		"no filter above a filter":  {[]Event{plain, xmas}, &kookboxv1.LibraryLimit{EventName: "Christmas", OnlyTags: []string{"xmas"}}, xmas.Limit.Filter},
		"filler-only filter wins":   {[]Event{xmas, party}, nil, party.Limit.Filter},
		"search only from any":      {[]Event{party, quiz}, &kookboxv1.LibraryLimit{EventName: "Quiz", LibrarySearchOnly: true}, party.Limit.Filter},
		"two events limit together": {[]Event{quiz, xmas}, &kookboxv1.LibraryLimit{EventName: "Christmas and Quiz", OnlyTags: []string{"xmas"}, LibrarySearchOnly: true}, xmas.Limit.Filter},
	} {
		if got := CombineLimits(c.events); !got.Filter.Equal(c.filter) || !proto.Equal(got.proto(), c.want) {
			t.Errorf("%s: filter %v, limit %v", name, got.Filter, got.proto())
		}
	}
}
