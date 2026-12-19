package library

import (
	"sync"
	"time"
)

// Additions summarizes net new tracks and their shared album or artist, if any.
type Additions struct {
	Tracks        int
	Album, Artist string
}

func (a Additions) merge(o Additions) Additions {
	if a.Album != o.Album {
		a.Album = ""
	}
	if a.Artist != o.Artist {
		a.Artist = ""
	}
	a.Tracks += o.Tracks
	return a
}

// summarize nets removals against additions, so moved or re-encoded files announce nothing.
func summarize(albums map[int64]AlbumDelta) Additions {
	total, positive := 0, 0
	var gained []AlbumDelta
	for _, d := range albums {
		total += d.Tracks
		if d.Tracks > 0 {
			positive += d.Tracks
			gained = append(gained, d)
		}
	}
	n := min(total, positive)
	if n <= 0 {
		return Additions{}
	}
	out := Additions{Tracks: n}
	if len(gained) == 1 {
		out.Album, out.Artist = gained[0].Album, gained[0].Artist
		return out
	}
	out.Artist = gained[0].Artist
	for _, d := range gained[1:] {
		if d.Artist != out.Artist || d.mixedArtists {
			out.Artist = ""
			break
		}
	}
	return out
}

// announcer gathers album deltas until they stop arriving for quiet, or for at most max after the first.
type announcer struct {
	quiet, max time.Duration
	out        chan Additions

	mu       sync.Mutex
	pending  Result
	held     bool
	gen      int
	quietGen int
	quietT   *time.Timer
	maxT     *time.Timer
}

// newAnnouncer starts held: additions gather without a deadline until release.
func newAnnouncer(quiet, limit time.Duration) *announcer {
	return &announcer{quiet: quiet, max: limit, out: make(chan Additions, 1), held: true}
}

func (a *announcer) release() {
	a.mu.Lock()
	defer a.mu.Unlock()
	a.held = false
	if len(a.pending.Albums) > 0 {
		a.arm()
	}
}

func (a *announcer) add(albums map[int64]AlbumDelta) {
	if len(albums) == 0 {
		return
	}
	a.mu.Lock()
	defer a.mu.Unlock()
	for id, d := range albums {
		a.pending.album(id, d)
	}
	if !a.held {
		a.arm()
	}
}

const fromMax = -1

func (a *announcer) arm() {
	gen := a.gen
	if a.maxT == nil {
		a.maxT = time.AfterFunc(a.max, func() { a.flush(gen, fromMax) })
	}
	if a.quietT != nil {
		a.quietT.Stop()
	}
	a.quietGen++
	quiet := a.quietGen
	a.quietT = time.AfterFunc(a.quiet, func() { a.flush(gen, quiet) })
}

func (a *announcer) flush(gen, quiet int) {
	a.mu.Lock()
	if gen != a.gen || (quiet != fromMax && quiet != a.quietGen) {
		a.mu.Unlock()
		return
	}
	a.reset()
	albums := a.pending.Albums
	a.pending = Result{}
	a.mu.Unlock()
	if s := summarize(albums); s.Tracks > 0 {
		a.deliver(s)
	}
}

func (a *announcer) deliver(s Additions) {
	for {
		select {
		case a.out <- s:
			return
		default:
		}
		select {
		case old := <-a.out:
			s = old.merge(s)
		default:
		}
	}
}

func (a *announcer) stop() {
	a.mu.Lock()
	defer a.mu.Unlock()
	a.reset()
	a.pending = Result{}
}

func (a *announcer) reset() {
	a.gen++
	for _, t := range []*time.Timer{a.quietT, a.maxT} {
		if t != nil {
			t.Stop()
		}
	}
	a.quietT, a.maxT = nil, nil
}
