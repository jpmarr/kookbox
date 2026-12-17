package main

import (
	"context"
	"strings"
	"sync"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
)

const (
	searchCacheTTL  = 30 * time.Second
	searchCacheSize = 256
)

type cacheKey struct {
	source, text  string
	offset, limit int
}

type cachedPage struct {
	res source.Results
	at  time.Time
}

// searchCache keeps remote search pages briefly, so typing and paging spare the sources' rate limits.
type searchCache struct {
	mu      sync.Mutex
	entries map[cacheKey]cachedPage
	now     func() time.Time
}

func newSearchCache() *searchCache {
	return &searchCache{entries: map[cacheKey]cachedPage{}, now: time.Now}
}

func (c *searchCache) search(ctx context.Context, src source.MusicSource, text string, page source.Page) (source.Results, error) {
	if c == nil {
		return src.Search(ctx, source.Query{Text: text}, page)
	}
	key := cacheKey{source: src.ID(), text: strings.ToLower(text), offset: page.Offset, limit: page.Limit}
	c.mu.Lock()
	hit, ok := c.entries[key]
	c.mu.Unlock()
	if ok && c.now().Sub(hit.at) < searchCacheTTL {
		return hit.res, nil
	}
	res, err := src.Search(ctx, source.Query{Text: text}, page)
	if err != nil {
		return res, err
	}
	c.mu.Lock()
	defer c.mu.Unlock()
	if len(c.entries) >= searchCacheSize {
		c.evict()
	}
	c.entries[key] = cachedPage{res: res, at: c.now()}
	return res, nil
}

func (c *searchCache) evict() {
	var oldest cacheKey
	found := false
	for k, v := range c.entries {
		if c.now().Sub(v.at) >= searchCacheTTL {
			delete(c.entries, k)
			continue
		}
		if !found || v.at.Before(c.entries[oldest].at) {
			oldest, found = k, true
		}
	}
	if len(c.entries) >= searchCacheSize {
		delete(c.entries, oldest)
	}
}
