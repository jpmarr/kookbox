package fixture

import (
	"fmt"
	"math/rand/v2"
	"path/filepath"
	"strings"
	"time"
)

const tracksPerAlbum = 12

var words = []string{
	"Blue", "Night", "Echo", "Glass", "River", "Static", "Velvet", "Neon", "Paper", "Gold", "Silent", "Electric",
	"Summer", "Ghost", "Honey", "Iron", "Lunar", "Mirror", "Ocean", "Radio", "Shadow", "Thunder", "Violet", "Wild",
	"Amber", "Crystal", "Desert", "Ember", "Fever", "Harbor", "Jade", "Kite", "Lantern", "Marble", "Orbit", "Pulse",
}

var accented = []string{"Beyoncé", "Sigur Rós", "Mötley Crüe", "Björk", "Céline", "Zoë", "Ólafur", "Røyksopp"}

// Library returns n tracks in a deterministic Artist/Album/NN Title layout of 12-track albums. Every 4th album has
// an embedded picture of pictureBytes, every 20th is a compilation, every 50th is untagged, and accented artists
// appear with case variants so identity folding is exercised. Durations alternate between mp3 and flac files.
func Library(n, pictureBytes int) []Track {
	rng := rand.New(rand.NewPCG(1, 2))
	pick := func() string { return words[rng.IntN(len(words))] }
	pic := make([]byte, pictureBytes)
	for i := range pic {
		pic[i] = byte(rng.IntN(256))
	}
	if len(pic) >= 2 {
		pic[0], pic[1] = 0xff, 0xd8
	}

	tracks := make([]Track, 0, n)
	for album := 0; len(tracks) < n; album++ {
		artistNo := album / 2
		artist := fmt.Sprintf("%s %s %d", pick(), pick(), artistNo)
		if artistNo%25 == 0 {
			artist = accented[(artistNo/25)%len(accented)]
		}
		title := fmt.Sprintf("%s %s", pick(), pick())
		year := 1960 + album%60
		dir := filepath.Join(safe(artist), fmt.Sprintf("%s (%d)", safe(title), year))
		compilation := album%20 == 19
		untagged := album%50 == 49
		withArt := album%4 == 0
		for no := 1; no <= tracksPerAlbum && len(tracks) < n; no++ {
			name := fmt.Sprintf("%s %s %d", pick(), pick(), no)
			ext := ".mp3"
			if no%2 == 0 {
				ext = ".flac"
			}
			t := Track{
				Path:     filepath.Join(dir, fmt.Sprintf("%02d %s%s", no, safe(name), ext)),
				Title:    name,
				Artist:   artist,
				Album:    title,
				TrackNo:  no,
				DiscNo:   1,
				Year:     year,
				ISRC:     fmt.Sprintf("GBKBX%02d%05d", year%100, (album*tracksPerAlbum+no)%100000),
				Duration: time.Duration(120+rng.IntN(240)) * time.Second,
				NoTags:   untagged,
			}
			if artistNo%25 == 0 && no%3 == 0 {
				t.Artist = strings.ToUpper(artist)
			}
			if compilation {
				t.AlbumArtist = "Various Artists"
				t.Artist = fmt.Sprintf("%s Guest %d", pick(), no)
			}
			if withArt {
				t.Picture = pic
			}
			tracks = append(tracks, t)
		}
	}
	return tracks
}

func safe(s string) string {
	out := []rune(s)
	for i, c := range out {
		if c == '/' || c == '\\' || c == ':' {
			out[i] = '_'
		}
	}
	return string(out)
}
