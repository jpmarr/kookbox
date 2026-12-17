package library

import (
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/dhowden/tag"
)

// Meta is what the scanner learns from one audio file.
type Meta struct {
	Title       string
	Artist      string
	AlbumArtist string
	Album       string
	TrackNo     int
	DiscNo      int
	Year        int
	ISRC        string
	Duration    time.Duration
	HasPicture  bool
	NeedsProbe  bool
	TagErr      error
}

var (
	isrcPattern   = regexp.MustCompile(`^[A-Z]{2}[A-Z0-9]{3}\d{7}$`)
	leadingNumber = regexp.MustCompile(`^(\d{1,3})(?:\s*[-.]\s*|\s+)(.+)$`)
	yearSuffix    = regexp.MustCompile(`^(.+?)\s*[(\[](\d{4})[)\]]$`)
	yearPrefix    = regexp.MustCompile(`^(\d{4})\s+-\s+(.+)$`)
)

func readMeta(root, path string) (Meta, error) {
	f, err := os.Open(path)
	if err != nil {
		return Meta{}, err
	}
	defer f.Close()
	st, err := f.Stat()
	if err != nil {
		return Meta{}, err
	}

	m, err := safeTags(f)
	if err != nil && !errors.Is(err, tag.ErrNoTagsFound) {
		m.TagErr = err
	}
	fillFromPath(&m, root, path)

	if isNativeDuration(path) {
		if d, err := headerDuration(f, st.Size()); err == nil {
			m.Duration = d
		}
	}
	m.NeedsProbe = m.Duration <= 0
	return m, nil
}

func isNativeDuration(path string) bool {
	switch strings.ToLower(filepath.Ext(path)) {
	case ".mp3", ".flac":
		return true
	}
	return false
}

// safeTags converts parser panics on malformed files into errors.
func safeTags(r io.ReadSeeker) (m Meta, err error) {
	defer func() {
		if p := recover(); p != nil {
			m, err = Meta{}, fmt.Errorf("tag parser panic: %v", p)
		}
	}()
	md, err := tag.ReadFrom(r)
	if err != nil {
		return Meta{}, err
	}
	return fromTags(md), nil
}

func fromTags(md tag.Metadata) Meta {
	m := Meta{
		Title:       clean(md.Title()),
		Artist:      clean(md.Artist()),
		AlbumArtist: clean(md.AlbumArtist()),
		Album:       clean(md.Album()),
		Year:        md.Year(),
		HasPicture:  md.Picture() != nil,
	}
	m.TrackNo, _ = md.Track()
	m.DiscNo, _ = md.Disc()
	raw := md.Raw()
	if md.Format() == tag.VORBIS {
		if m.TrackNo == 0 {
			m.TrackNo = leadingInt(rawString(raw, "tracknumber"))
		}
		if m.DiscNo == 0 {
			m.DiscNo = leadingInt(rawString(raw, "discnumber"))
		}
	}
	m.ISRC = findISRC(raw)
	return m
}

func findISRC(raw map[string]any) string {
	for _, k := range []string{"TSRC", "isrc", "ISRC"} {
		if v := normaliseISRC(rawString(raw, k)); v != "" {
			return v
		}
	}
	for k, v := range raw {
		if c, ok := v.(*tag.Comm); ok && strings.HasPrefix(k, "TXXX") && strings.EqualFold(c.Description, "ISRC") {
			if isrc := normaliseISRC(c.Text); isrc != "" {
				return isrc
			}
		}
	}
	return ""
}

func rawString(raw map[string]any, key string) string {
	switch v := raw[key].(type) {
	case string:
		return v
	case []string:
		if len(v) > 0 {
			return v[0]
		}
	}
	return ""
}

func leadingInt(s string) int {
	s = strings.TrimSpace(s)
	end := 0
	for end < len(s) && s[end] >= '0' && s[end] <= '9' {
		end++
	}
	n, _ := strconv.Atoi(s[:end])
	return n
}

// NormaliseISRC returns s as a bare 12-character ISRC, or "" if it isn't one.
func NormaliseISRC(s string) string { return normaliseISRC(s) }

func normaliseISRC(s string) string {
	s = strings.ToUpper(strings.Map(func(r rune) rune {
		if r == '-' || r == ' ' || r < 0x20 {
			return -1
		}
		return r
	}, s))
	if isrcPattern.MatchString(s) {
		return s
	}
	if len(s) > 12 && isrcPattern.MatchString(s[len(s)-12:]) {
		return s[len(s)-12:]
	}
	return ""
}

func clean(s string) string {
	s = strings.TrimRight(s, "\x00")
	if !utf8.ValidString(s) {
		s = strings.ToValidUTF8(s, "�")
	}
	return strings.TrimSpace(s)
}

func fillFromPath(m *Meta, root, path string) {
	rel, err := filepath.Rel(root, path)
	if err != nil {
		rel = filepath.Base(path)
	}
	parts := strings.Split(filepath.ToSlash(rel), "/")
	name := strings.TrimSuffix(parts[len(parts)-1], filepath.Ext(path))

	if m.Title == "" {
		m.Title = name
		if g := leadingNumber.FindStringSubmatch(name); g != nil {
			m.Title = g[2]
			if m.TrackNo == 0 {
				m.TrackNo, _ = strconv.Atoi(g[1])
			}
		}
	}
	if len(parts) >= 2 && m.Album == "" {
		album := parts[len(parts)-2]
		year := 0
		if g := yearSuffix.FindStringSubmatch(album); g != nil {
			album, year = g[1], atoi(g[2])
		} else if g := yearPrefix.FindStringSubmatch(album); g != nil {
			album, year = g[2], atoi(g[1])
		}
		m.Album = album
		if m.Year == 0 {
			m.Year = year
		}
	}
	if len(parts) >= 3 && m.Artist == "" && m.AlbumArtist == "" {
		m.Artist = parts[len(parts)-3]
	}
}

func atoi(s string) int {
	n, _ := strconv.Atoi(s)
	return n
}
