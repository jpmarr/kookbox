package room

import (
	"context"
	"errors"
	"time"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/theme"
)

// ErrGone means the track is not in the library (or was removed).
var ErrGone = errors.New("room: track gone")

// Eligible reports whether a track may be drawn as filler now.
type Eligible func(trackID int64, now time.Time) bool

// DrawOpts narrows a filler draw. Exclusions never start a new shuffle cycle; Avoid tracks are skipped without that limit.
type DrawOpts struct {
	Eligible      Eligible
	ExcludeArtist int64
	ExcludeTracks []int64
	Avoid         []int64
	SkipSources   []string
	Season        Season
}

// Season is what the active events do to filler. Tags, and Filter's Only tags, bring their seasonal tracks into play;
// Boost tries the tracks of Tags before the rest. Filter's Only replaces the room's and its Never adds to the room's.
type Season struct {
	Tags   []string
	Boost  bool
	Filter TagFilter
}

// TagFilter restricts filler to the tracks it keeps.
type TagFilter = theme.TagFilter

// ErrUnknownTag names a filter tag that isn't a library tag.
type ErrUnknownTag struct{ Tag string }

func (e ErrUnknownTag) Error() string { return "room: unknown tag " + e.Tag }

// StoredEvent is an event overlay as saved; Patch is token JSON checked against the room's skin on load.
type StoredEvent struct {
	ID          string
	Name        string
	Priority    int
	Enabled     bool
	Patch       []byte
	Fx          []string
	SeasonTags  []string
	SeasonShare int
	Limit       theme.Limit
	Schedule    theme.Schedule
	// Managed marks a pack's event the owner hasn't edited, which follows the room's skin.
	Managed bool
}

// BanTarget names a banned user or track; exactly one field is set.
type BanTarget struct {
	UserID  string
	TrackID int64
}

// Ban bans a user or track until Until; a zero Until is permanent.
type Ban struct {
	Target      BanTarget
	TrackSource string
	TrackRef    string
	Until       time.Time
	By          string
}

// Active reports whether the ban still applies at now.
func (b Ban) Active(now time.Time) bool { return b.Until.IsZero() || now.Before(b.Until) }

// Change is one turn's queue mutation. Order is the whole queue, head first; zero-ID entries are inserted.
// Requested are existing fillers that became requests.
type Change struct {
	Removed   []*Entry
	Requested []*Entry
	Order     []*Entry
	Drawn     []int64
	Bans      []Ban
	Unbans    []BanTarget
	Charges   []Charge
	Admitted  []Admission
	Events    []PlayEvent
}

// Admission makes a pending track a visible library track, crediting the first requester whose request was accepted.
type Admission struct {
	TrackID  int64
	By       string
	Autoplay bool
}

// Charge is one use counted against a user's quota.
type Charge struct {
	UserID     string
	Permission rules.Permission
	At         time.Time
}

// PolicyScope says whom a policy applies to: one member, one role, or the room by default.
type PolicyScope struct {
	UserID string
	Role   rules.Role
}

// PolicySet is a room's quota policies, keyed by permission.
type PolicySet struct {
	TimeZone string
	Room     map[rules.Permission]rules.Policy
	Roles    map[rules.Role]map[rules.Permission]rules.Policy
	Members  map[string]map[rules.Permission]rules.Policy
}

// ErrNotMember means a member policy named someone outside the room.
var ErrNotMember = errors.New("room: not a member")

// Store persists a room's queue and shuffle bag.
type Store interface {
	// Load returns the queue, head first, and the ids of its entries whose tracks are gone.
	Load(ctx context.Context, roomID int64) (entries []*Entry, gone []int64, err error)
	Track(ctx context.Context, trackID int64) (Track, error)
	// TrackID finds a track, removed or not, by its source's own id, or returns ErrGone.
	TrackID(ctx context.Context, source, ref string) (int64, error)
	// Draw picks an unplayed, unqueued, unbanned filler, starting a new shuffle cycle when the current one is used up.
	Draw(ctx context.Context, roomID int64, opts DrawOpts, now time.Time) (t Track, ok bool, err error)
	// AlbumTracks returns an album's live tracks in disc and track order.
	AlbumTracks(ctx context.Context, source string, albumID int64) ([]Track, error)
	Commit(ctx context.Context, roomID int64, c Change, now time.Time) error
	// ClearDedication reports whether the entry was still queued.
	ClearDedication(ctx context.Context, roomID, entryID int64) (bool, error)
	// Refresh adds new library tracks to the current cycle and returns entries whose tracks are gone.
	Refresh(ctx context.Context, roomID int64) (gone []int64, err error)
	Bans(ctx context.Context, roomID int64) ([]Ban, error)
	Volume(ctx context.Context, roomID int64) (int, error)
	SetVolume(ctx context.Context, roomID int64, volume int) error
	Policies(ctx context.Context, roomID int64) (PolicySet, error)
	MemberPolicies(ctx context.Context, roomID int64, userID string) (map[rules.Permission]rules.Policy, error)
	// SetPolicy stores a policy; nil clears it. A member scope fails with ErrNotMember for non-members.
	SetPolicy(ctx context.Context, roomID int64, scope PolicyScope, perm rules.Permission, p *rules.Policy) error
	SetTimeZone(ctx context.Context, roomID int64, zone string) error
	// Theme returns the stored skin and token JSON; ok is false when the room has none.
	Theme(ctx context.Context, roomID int64) (skin string, tokens []byte, ok bool, err error)
	// SetTheme also rewrites the given managed pack events in the same transaction.
	SetTheme(ctx context.Context, roomID int64, skin string, tokens []byte, by string, now time.Time, packs []StoredEvent) error
	// SavedThemes returns the named themes shared by every room, by name; names ignore ASCII letter case.
	SavedThemes(ctx context.Context) ([]SavedTheme, error)
	SaveTheme(ctx context.Context, t SavedTheme) error
	// RenameSavedTheme reports whether from existed; it fails with ErrThemeNameTaken when another theme is called to.
	RenameSavedTheme(ctx context.Context, from, to string) (bool, error)
	DeleteSavedTheme(ctx context.Context, name string) error
	Events(ctx context.Context, roomID int64) ([]StoredEvent, error)
	// PutEvent and DeleteEvent end a pack's management of the event. PutEvent fails with ErrUnknownTag when a tag of
	// the event's filter doesn't exist.
	PutEvent(ctx context.Context, roomID int64, e StoredEvent, by string, now time.Time) error
	// InstallPack adds a built-in, managed event the first time the room sees the pack; an event already using its id is kept.
	InstallPack(ctx context.Context, roomID int64, e StoredEvent, now time.Time) error
	// FollowPacks rewrites managed pack events.
	FollowPacks(ctx context.Context, roomID int64, events []StoredEvent, now time.Time) error
	// DeleteEvent reports whether the event existed.
	DeleteEvent(ctx context.Context, roomID int64, id string) (bool, error)
	// Unfit splits off the tracks a seasonal tag holds back and those the tag filters keep out.
	Unfit(ctx context.Context, roomID int64, trackIDs []int64, s Season) (outOfSeason, filtered []int64, err error)
	// Outside returns the tracks f keeps out.
	Outside(ctx context.Context, trackIDs []int64, f TagFilter) ([]int64, error)
	TagFilter(ctx context.Context, roomID int64) (TagFilter, error)
	// SetTagFilter returns the filter it replaced and FilterMatches for the new one; it fails with ErrUnknownTag
	// when a tag doesn't exist.
	SetTagFilter(ctx context.Context, roomID int64, f TagFilter, s Season, skipSources []string, now time.Time) (old TagFilter, matching int, err error)
	// FilterMatches counts the library tracks the room could draw as filler, ignoring the shuffle cycle and queue.
	FilterMatches(ctx context.Context, roomID int64, s Season, skipSources []string, now time.Time) (int, error)
	// QuotaUses returns charges after since, oldest first.
	QuotaUses(ctx context.Context, roomID int64, since time.Time) ([]Charge, error)
	Charge(ctx context.Context, roomID int64, c Charge) error
	PruneQuotaUses(ctx context.Context, roomID int64, before time.Time) error
}
