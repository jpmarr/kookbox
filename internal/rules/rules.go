// Package rules holds the jukebox request rules as pure functions over a queue view.
package rules

import "slices"

// Permission is one action a user may be allowed to take.
type Permission int

// Permissions a user may hold.
const (
	RequestTrack Permission = iota + 1
	RequestAlbum
	RequestLocked
	RequestConsecutiveArtistTracks
	Skip
	Vote
	Transport
	Volume
	BanUser
	BanTrack
	Join
	Invite
	ManageMembers
	ManageRoom
	ModerateDedications
	lastPermission = ModerateDedications
)

// Permissions decides what a user may do in one room.
type Permissions interface {
	Allows(userID string, p Permission) bool
	// Role is the user's role in the room; false for non-members.
	Role(userID string) (Role, bool)
	// Outranks reports whether actor may act on target: ban, change role or remove.
	Outranks(actorID, targetID string) bool
	// Spectator reports whether the user may only watch the room, even where Join alone would let them act.
	Spectator(userID string) bool
}

// Listener grants a plain listener's rights to everyone and outranks no one.
type Listener struct{}

// Allows implements Permissions.
func (Listener) Allows(_ string, p Permission) bool { return RoleListener.Permissions().Has(p) }

// Role implements Permissions.
func (Listener) Role(string) (Role, bool) { return RoleListener, true }

// Outranks implements Permissions.
func (Listener) Outranks(string, string) bool { return false }

// Spectator implements Permissions.
func (Listener) Spectator(string) bool { return false }

// Item is one queue entry as the rules see it. ArtistID 0 and an empty ISRC mean unknown.
type Item struct {
	TrackID  int64
	ISRC     string
	ArtistID int64
	Request  bool
}

// SameSong reports whether both are one track, or releases of one recording.
func (it Item) SameSong(o Item) bool {
	return it.TrackID == o.TrackID || it.ISRC != "" && it.ISRC == o.ISRC
}

// Rejection says why a track can't be requested.
type Rejection int

// Rejections.
const (
	Accepted Rejection = iota
	Playing
	AlreadyRequested
)

// Check rejects the playing song and songs already requested.
func Check(playing *Item, upcoming []Item, song Item) Rejection {
	if playing != nil && playing.SameSong(song) {
		return Playing
	}
	for _, it := range upcoming {
		if it.Request && it.SameSong(song) {
			return AlreadyRequested
		}
	}
	return Accepted
}

// FillerCopy returns the index of the song's first upcoming filler copy, or -1.
func FillerCopy(upcoming []Item, song Item) int {
	for i, it := range upcoming {
		if !it.Request && it.SameSong(song) {
			return i
		}
	}
	return -1
}

// RequestIndex is where the next request goes: after the last request.
func RequestIndex(upcoming []Item) int {
	idx := 0
	for i, it := range upcoming {
		if it.Request {
			idx = i + 1
		}
	}
	return idx
}

// Placement is where a request goes. With NeedSeparator, a filler by another artist must go at Index and the request after it.
type Placement struct {
	Index         int
	NeedSeparator bool
}

// Place puts a request after the last request, pushed past the next filler by another artist when the request before it is by the same artist.
func Place(playing *Item, upcoming []Item, artistID int64) Placement {
	i := RequestIndex(upcoming)
	prev := playing
	if i > 0 {
		prev = &upcoming[i-1]
	}
	if !sameArtistRequest(prev, artistID) {
		return Placement{Index: i}
	}
	for j := i; j < len(upcoming); j++ {
		if upcoming[j].ArtistID != artistID {
			return Placement{Index: j + 1}
		}
	}
	return Placement{Index: i, NeedSeparator: true}
}

// Separates reports whether the filler at i is the only filler by another artist between two requests by one artist, and that artist.
func Separates(playing *Item, upcoming []Item, i int) (int64, bool) {
	if i < 0 || i >= len(upcoming) || upcoming[i].Request {
		return 0, false
	}
	return keepsApart(playing, upcoming, i)
}

// Joins reports whether the request at i is the only track by another artist between two requests by one artist, and that artist.
func Joins(playing *Item, upcoming []Item, i int) (int64, bool) {
	if i < 0 || i >= len(upcoming) || !upcoming[i].Request {
		return 0, false
	}
	return keepsApart(playing, upcoming, i)
}

func keepsApart(playing *Item, upcoming []Item, i int) (int64, bool) {
	lo, hi := i, i+1
	for lo > 0 && !upcoming[lo-1].Request {
		lo--
	}
	for hi < len(upcoming) && !upcoming[hi].Request {
		hi++
	}
	if hi == len(upcoming) {
		return 0, false
	}
	prev := playing
	if lo > 0 {
		prev = &upcoming[lo-1]
	}
	artist := upcoming[hi].ArtistID
	if !sameArtistRequest(prev, artist) || upcoming[i].ArtistID == artist {
		return 0, false
	}
	for j := lo; j < hi; j++ {
		if j != i && upcoming[j].ArtistID != artist {
			return 0, false
		}
	}
	return artist, true
}

// FrontGap reports whether the first upcoming request follows the playing request's artist with no filler by another artist between them.
func FrontGap(playing *Item, upcoming []Item) (int64, bool) {
	if playing == nil {
		return 0, false
	}
	for _, it := range upcoming {
		if it.Request {
			return playing.ArtistID, sameArtistRequest(playing, it.ArtistID)
		}
		if it.ArtistID != playing.ArtistID {
			return 0, false
		}
	}
	return 0, false
}

// Unseparated reports whether a filler not by artist is still needed at slot i, and the index of the request it would separate.
func Unseparated(playing *Item, upcoming []Item, i int, artist int64) (int, bool) {
	if i < 0 || i > len(upcoming) {
		return 0, false
	}
	lo, hi := i, i
	for lo > 0 && !upcoming[lo-1].Request {
		lo--
	}
	for hi < len(upcoming) && !upcoming[hi].Request {
		hi++
	}
	if hi == len(upcoming) || upcoming[hi].ArtistID != artist {
		return 0, false
	}
	prev := playing
	if lo > 0 {
		prev = &upcoming[lo-1]
	}
	if !sameArtistRequest(prev, artist) {
		return 0, false
	}
	for j := lo; j < hi; j++ {
		if upcoming[j].ArtistID != artist {
			return 0, false
		}
	}
	return hi, true
}

// AssignSpares gives each gap a candidate whose artist differs from the gap's, filling as many gaps as possible; -1 marks a gap left open.
func AssignSpares(gaps, candidates []int64) []int {
	pick := make([]int, len(gaps))
	used := make([]bool, len(candidates))
	for g, artist := range gaps {
		pick[g] = -1
		for c, ca := range candidates {
			if !used[c] && ca != artist {
				pick[g], used[c] = c, true
				break
			}
		}
	}
	// First-fit leaves a gap open only when every free candidate shares its artist; trade one with a pair that shares neither.
	for g, artist := range gaps {
		if pick[g] >= 0 {
			continue
		}
		free := slices.Index(used, false)
		if free < 0 {
			break
		}
		for h, c := range pick {
			if c >= 0 && gaps[h] != artist && candidates[c] != artist {
				pick[g], pick[h], used[free] = c, free, true
				break
			}
		}
	}
	return pick
}

func sameArtistRequest(prev *Item, artistID int64) bool {
	return artistID != 0 && prev != nil && prev.Request && prev.ArtistID == artistID
}
