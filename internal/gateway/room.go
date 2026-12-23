package gateway

import (
	"context"
	"errors"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
)

// ErrNoRoom is returned by Hub.Room for an unknown id.
var ErrNoRoom = errors.New("gateway: no such room")

// Hub finds rooms by id.
type Hub interface {
	Room(id string) (Room, error)
}

// Room answers Join within one actor turn: Joined(ok, nil), then a replay of
// at most ReplayBudget events or one Snapshot, then live events; or
// Joined(nil, err) alone. Drop sub once Joined or Deliver returns false.
// Join and Leave must not block; a later Join on the same connection
// supersedes an earlier one.
type Room interface {
	Join(sub Subscription, epoch string, lastSeq uint64)
	Leave(sub Subscription)
	Request(ctx context.Context, p auth.Principal, req *kookboxv1.Request) (*kookboxv1.RequestResult, *kookboxv1.Error)
	Skip(ctx context.Context, p auth.Principal, req *kookboxv1.Skip) (*kookboxv1.SkipResult, *kookboxv1.Error)
	ClearDedication(ctx context.Context, p auth.Principal, req *kookboxv1.ClearDedication) (*kookboxv1.ClearDedicationResult, *kookboxv1.Error)
	Vote(ctx context.Context, p auth.Principal, req *kookboxv1.Vote) (*kookboxv1.VoteResult, *kookboxv1.Error)
	SetTransport(ctx context.Context, p auth.Principal, req *kookboxv1.SetTransport) (*kookboxv1.SetTransportResult, *kookboxv1.Error)
	SetVolume(ctx context.Context, p auth.Principal, req *kookboxv1.SetVolume) (*kookboxv1.SetVolumeResult, *kookboxv1.Error)
	Ban(ctx context.Context, p auth.Principal, req *kookboxv1.Ban) (*kookboxv1.BanResult, *kookboxv1.Error)
	Unban(ctx context.Context, p auth.Principal, req *kookboxv1.Unban) (*kookboxv1.UnbanResult, *kookboxv1.Error)
	GetPolicies(ctx context.Context, p auth.Principal, req *kookboxv1.GetPolicies) (*kookboxv1.GetPoliciesResult, *kookboxv1.Error)
	SetPolicy(ctx context.Context, p auth.Principal, req *kookboxv1.SetPolicy) (*kookboxv1.SetPolicyResult, *kookboxv1.Error)
	SetRoomTimeZone(ctx context.Context, p auth.Principal, req *kookboxv1.SetRoomTimeZone) (*kookboxv1.SetRoomTimeZoneResult, *kookboxv1.Error)
	UpdateRoomTheme(ctx context.Context, p auth.Principal, req *kookboxv1.UpdateRoomTheme) (*kookboxv1.UpdateRoomThemeResult, *kookboxv1.Error)
	ListSavedThemes(ctx context.Context, p auth.Principal, req *kookboxv1.ListSavedThemes) (*kookboxv1.ListSavedThemesResult, *kookboxv1.Error)
	SaveTheme(ctx context.Context, p auth.Principal, req *kookboxv1.SaveTheme) (*kookboxv1.SaveThemeResult, *kookboxv1.Error)
	RenameSavedTheme(ctx context.Context, p auth.Principal, req *kookboxv1.RenameSavedTheme) (*kookboxv1.RenameSavedThemeResult, *kookboxv1.Error)
	DeleteSavedTheme(ctx context.Context, p auth.Principal, req *kookboxv1.DeleteSavedTheme) (*kookboxv1.DeleteSavedThemeResult, *kookboxv1.Error)
	PutRoomEvent(ctx context.Context, p auth.Principal, req *kookboxv1.PutRoomEvent) (*kookboxv1.PutRoomEventResult, *kookboxv1.Error)
	DeleteRoomEvent(ctx context.Context, p auth.Principal, req *kookboxv1.DeleteRoomEvent) (*kookboxv1.DeleteRoomEventResult, *kookboxv1.Error)
	ListRoomEvents(ctx context.Context, p auth.Principal, req *kookboxv1.ListRoomEvents) (*kookboxv1.ListRoomEventsResult, *kookboxv1.Error)
	GetRoomTagFilter(ctx context.Context, p auth.Principal, req *kookboxv1.GetRoomTagFilter) (*kookboxv1.RoomTagFilterResult, *kookboxv1.Error)
	SetRoomTagFilter(ctx context.Context, p auth.Principal, req *kookboxv1.SetRoomTagFilter) (*kookboxv1.RoomTagFilterResult, *kookboxv1.Error)
}

// Subscription is one connection's membership of one room.
type Subscription interface {
	Principal() auth.Principal
	ReplayBudget() int
	// PolicyWindows reports whether the client asked for PolicyWindow events.
	PolicyWindows() bool
	// Progress reports whether the client asked for ProgressChanged events.
	Progress() bool
	// RoomEvents reports whether the client asked for RoomEventsChanged events.
	RoomEvents() bool
	MusicAdded() bool
	// Tags reports whether the client asked for TagsChanged events.
	Tags() bool
	Joined(ok *kookboxv1.JoinRoomResult, err *kookboxv1.Error) bool
	// Deliver never blocks; events are shared and must not be mutated.
	Deliver(ev *kookboxv1.Event) bool
}

// Searcher answers library searches.
type Searcher interface {
	// Search runs a query for p; room is the slug of the room p's connection has joined, or "".
	Search(ctx context.Context, p auth.Principal, room string, q *kookboxv1.Search) (*kookboxv1.SearchResult, *kookboxv1.Error)
}

// Browser lists the library tree.
type Browser interface {
	// Browse lists one level for p; room is the slug of the room p's connection has joined, or "".
	Browse(ctx context.Context, p auth.Principal, room string, q *kookboxv1.Browse) (*kookboxv1.BrowseResult, *kookboxv1.Error)
}

// Charter answers chart and stats queries; room is the slug of the room p's connection has joined, or "".
type Charter interface {
	ListCharts(ctx context.Context, p auth.Principal, room string, q *kookboxv1.ListCharts) (*kookboxv1.ListChartsResult, *kookboxv1.Error)
	GetChart(ctx context.Context, p auth.Principal, room string, q *kookboxv1.GetChart) (*kookboxv1.GetChartResult, *kookboxv1.Error)
	GetStats(ctx context.Context, p auth.Principal, room string, q *kookboxv1.GetStats) (*kookboxv1.GetStatsResult, *kookboxv1.Error)
}

// Tagger lists and changes library tags; room is the slug of the room p's connection has joined, or "".
type Tagger interface {
	ListTags(ctx context.Context, p auth.Principal, room string, q *kookboxv1.ListTags) (*kookboxv1.ListTagsResult, *kookboxv1.Error)
	CreateTag(ctx context.Context, p auth.Principal, room string, q *kookboxv1.CreateTag) (*kookboxv1.CreateTagResult, *kookboxv1.Error)
	ApplyTags(ctx context.Context, p auth.Principal, room string, q *kookboxv1.ApplyTags) (*kookboxv1.ApplyTagsResult, *kookboxv1.Error)
	TagSummary(ctx context.Context, p auth.Principal, room string, q *kookboxv1.TagSummary) (*kookboxv1.TagSummaryResult, *kookboxv1.Error)
	RenameTag(ctx context.Context, p auth.Principal, room string, q *kookboxv1.RenameTag) (*kookboxv1.RenameTagResult, *kookboxv1.Error)
	DeleteTag(ctx context.Context, p auth.Principal, room string, q *kookboxv1.DeleteTag) (*kookboxv1.DeleteTagResult, *kookboxv1.Error)
	SetTagSeasonal(ctx context.Context, p auth.Principal, room string, q *kookboxv1.SetTagSeasonal) (*kookboxv1.SetTagSeasonalResult, *kookboxv1.Error)
}

// Rater sets a user's track ratings.
type Rater interface {
	// Rate applies q for p; room is the slug of the room p's connection has joined, or "".
	Rate(ctx context.Context, p auth.Principal, room string, q *kookboxv1.Rate) (*kookboxv1.RateResult, *kookboxv1.Error)
}

// NoRooms is a Hub with no rooms.
type NoRooms struct{}

// Room always returns ErrNoRoom.
func (NoRooms) Room(string) (Room, error) { return nil, ErrNoRoom }
