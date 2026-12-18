package kookbot

import (
	"context"
	"fmt"
	"math/rand/v2"
	"strings"
	"sync"
	"time"
	"unicode"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
)

const poolPage = 50

// Pool is the library the requesters pick from, learned through search.
type Pool struct {
	mu     sync.RWMutex
	tracks []*kookboxv1.TrackRef
	words  []string
}

func (p *Pool) track(rng *rand.Rand) *kookboxv1.TrackRef {
	p.mu.RLock()
	defer p.mu.RUnlock()
	if len(p.tracks) == 0 {
		return nil
	}
	t := p.tracks[rng.IntN(len(p.tracks))]
	return &kookboxv1.TrackRef{Source: t.GetSource(), Id: t.GetId()}
}

func (p *Pool) word(rng *rand.Rand) string {
	p.mu.RLock()
	defer p.mu.RUnlock()
	if len(p.words) == 0 {
		return "a"
	}
	return p.words[rng.IntN(len(p.words))]
}

func (p *Pool) size() int {
	p.mu.RLock()
	defer p.mu.RUnlock()
	return len(p.tracks)
}

func (p *Pool) fill(ctx context.Context, c *Conn, query string, limit int) error {
	var tracks []*kookboxv1.TrackRef
	seen := map[string]bool{}
	words := map[string]bool{}
	for page := uint32(0); len(tracks) < limit && ctx.Err() == nil; page++ {
		before := len(tracks)
		res, err := c.Do(&kookboxv1.Command{Kind: &kookboxv1.Command_Search{Search: &kookboxv1.Search{
			Query: query, Page: page, PageSize: poolPage}}})
		if err != nil {
			return err
		}
		if e := res.GetError(); e != nil {
			return fmt.Errorf("search %q: %s %s", query, e.GetCode(), e.GetDetail())
		}
		for _, t := range res.GetSearch().GetTracks() {
			key := t.GetRef().GetSource() + "/" + t.GetRef().GetId()
			if seen[key] {
				continue
			}
			seen[key] = true
			tracks = append(tracks, t.GetRef())
			for _, w := range strings.FieldsFunc(strings.ToLower(t.GetTitle()+" "+t.GetArtist()), func(r rune) bool {
				return !unicode.IsLetter(r)
			}) {
				if len(w) >= 3 {
					words[w] = true
				}
			}
		}
		groups := res.GetSearch().GetGroups()
		if len(tracks) == before || len(groups) == 0 || !groups[0].GetMore() {
			break
		}
	}
	p.mu.Lock()
	defer p.mu.Unlock()
	p.tracks = tracks
	p.words = p.words[:0]
	for w := range words {
		p.words = append(p.words, w)
	}
	return nil
}

type nopHandler struct{}

func (nopHandler) Joined(*kookboxv1.JoinRoom, *kookboxv1.Result) {}
func (nopHandler) Event(*kookboxv1.Event)                        {}

// learn waits until search finds at least cfg.MinTracks tracks, joining the room first so its actor is running.
func learn(ctx context.Context, cfg *Config) (*Pool, error) {
	pool := &Pool{}
	var last error
	for {
		c, err := Dial(ctx, cfg.URL, "kookbot-setup", cfg.CommandTimeout, nopHandler{})
		if err == nil {
			res, jerr := c.Do(&kookboxv1.Command{Kind: &kookboxv1.Command_JoinRoom{JoinRoom: &kookboxv1.JoinRoom{RoomId: cfg.Room}}})
			switch {
			case jerr != nil:
				err = jerr
			case res.GetError() != nil:
				err = fmt.Errorf("join %q: %s", cfg.Room, res.GetError().GetDetail())
			default:
				err = pool.fill(ctx, c, cfg.PoolQuery, cfg.MaxTracks)
			}
			c.Close(true)
		}
		switch {
		case err == nil && pool.size() >= cfg.MinTracks:
			return pool, nil
		case err == nil:
			last = fmt.Errorf("search %q found %d tracks, want %d", cfg.PoolQuery, pool.size(), cfg.MinTracks)
		default:
			last = err
		}
		if !sleep(ctx, time.Second) {
			return nil, fmt.Errorf("library not ready: %w", last)
		}
	}
}
