// Package fixture writes synthetic tagged audio files for scanner tests and benchmarks.
//
// Files carry real tag blocks and duration headers but almost no audio, so a 50k-track library stays small.
package fixture

import (
	"bytes"
	"encoding/binary"
	"fmt"
	"os"
	"path/filepath"
	"time"
)

// Track describes one file to write.
type Track struct {
	Path        string
	Title       string
	Artist      string
	AlbumArtist string
	Album       string
	TrackNo     int
	DiscNo      int
	Year        int
	ISRC        string
	Duration    time.Duration
	Picture     []byte
	NoTags      bool
}

// Write creates t under root, choosing the format from the file extension (.mp3 or .flac).
func Write(root string, t Track) error {
	path := filepath.Join(root, t.Path)
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	var b []byte
	switch filepath.Ext(path) {
	case ".mp3":
		b = MP3(t)
	case ".flac":
		b = FLAC(t)
	default:
		return fmt.Errorf("fixture: unsupported extension %q", filepath.Ext(path))
	}
	return os.WriteFile(path, b, 0o644)
}

const (
	mp3FrameSize    = 417
	mp3FrameSamples = 1152
	mp3Rate         = 44100
)

// MP3 returns an ID3v2.4-tagged MPEG-1 Layer III stream whose Xing header declares t.Duration.
func MP3(t Track) []byte {
	var buf bytes.Buffer
	if !t.NoTags {
		buf.Write(id3v2(t))
	}
	frames := int(t.Duration * mp3Rate / time.Second / mp3FrameSamples)
	header := []byte{0xff, 0xfb, 0x90, 0x00}
	xing := make([]byte, mp3FrameSize)
	copy(xing, header)
	copy(xing[36:], "Xing")
	binary.BigEndian.PutUint32(xing[40:], 1)
	binary.BigEndian.PutUint32(xing[44:], uint32(frames))
	buf.Write(xing)
	silent := make([]byte, mp3FrameSize)
	copy(silent, header)
	for range 4 {
		buf.Write(silent)
	}
	return buf.Bytes()
}

func id3v2(t Track) []byte {
	var frames bytes.Buffer
	text := func(id, v string) {
		if v == "" {
			return
		}
		id3Frame(&frames, id, append([]byte{3}, v...))
	}
	text("TIT2", t.Title)
	text("TPE1", t.Artist)
	text("TPE2", t.AlbumArtist)
	text("TALB", t.Album)
	if t.TrackNo > 0 {
		text("TRCK", fmt.Sprint(t.TrackNo))
	}
	if t.DiscNo > 0 {
		text("TPOS", fmt.Sprint(t.DiscNo))
	}
	if t.Year > 0 {
		text("TDRC", fmt.Sprint(t.Year))
	}
	text("TSRC", t.ISRC)
	if len(t.Picture) > 0 {
		var p bytes.Buffer
		p.WriteByte(0)
		p.WriteString("image/jpeg\x00")
		p.WriteByte(3)
		p.WriteByte(0)
		p.Write(t.Picture)
		id3Frame(&frames, "APIC", p.Bytes())
	}
	var out bytes.Buffer
	out.WriteString("ID3\x04\x00\x00")
	out.Write(syncsafe(frames.Len()))
	out.Write(frames.Bytes())
	return out.Bytes()
}

func id3Frame(w *bytes.Buffer, id string, body []byte) {
	w.WriteString(id)
	w.Write(syncsafe(len(body)))
	w.Write([]byte{0, 0})
	w.Write(body)
}

func syncsafe(n int) []byte {
	return []byte{byte(n >> 21 & 0x7f), byte(n >> 14 & 0x7f), byte(n >> 7 & 0x7f), byte(n & 0x7f)}
}

const flacRate = 44100

type flacBlock struct {
	typ  byte
	body []byte
}

// FLAC returns a FLAC stream with STREAMINFO declaring t.Duration, a Vorbis comment and an optional picture.
func FLAC(t Track) []byte {
	var blocks []flacBlock
	si := make([]byte, 34)
	binary.BigEndian.PutUint16(si[0:], 4096)
	binary.BigEndian.PutUint16(si[2:], 4096)
	samples := uint64(t.Duration * flacRate / time.Second)
	v := uint64(flacRate)<<44 | uint64(1)<<41 | uint64(15)<<36 | samples
	binary.BigEndian.PutUint64(si[10:], v)
	blocks = append(blocks, flacBlock{0, si})
	if !t.NoTags {
		blocks = append(blocks, flacBlock{4, vorbisComment(t)})
		if len(t.Picture) > 0 {
			blocks = append(blocks, flacBlock{6, flacPicture(t.Picture)})
		}
	}
	var buf bytes.Buffer
	buf.WriteString("fLaC")
	for i, b := range blocks {
		typ, body := b.typ, b.body
		if i == len(blocks)-1 {
			typ |= 0x80
		}
		buf.WriteByte(typ)
		buf.Write([]byte{byte(len(body) >> 16), byte(len(body) >> 8), byte(len(body))})
		buf.Write(body)
	}
	return buf.Bytes()
}

func vorbisComment(t Track) []byte {
	var comments []string
	add := func(k, v string) {
		if v != "" {
			comments = append(comments, k+"="+v)
		}
	}
	add("TITLE", t.Title)
	add("ARTIST", t.Artist)
	add("ALBUMARTIST", t.AlbumArtist)
	add("ALBUM", t.Album)
	if t.TrackNo > 0 {
		add("TRACKNUMBER", fmt.Sprintf("%d/12", t.TrackNo))
	}
	if t.DiscNo > 0 {
		add("DISCNUMBER", fmt.Sprint(t.DiscNo))
	}
	if t.Year > 0 {
		add("DATE", fmt.Sprint(t.Year))
	}
	add("ISRC", t.ISRC)
	var buf bytes.Buffer
	le := func(n int) { _ = binary.Write(&buf, binary.LittleEndian, uint32(n)) }
	vendor := "kookbox-fixture"
	le(len(vendor))
	buf.WriteString(vendor)
	le(len(comments))
	for _, c := range comments {
		le(len(c))
		buf.WriteString(c)
	}
	return buf.Bytes()
}

func flacPicture(data []byte) []byte {
	var buf bytes.Buffer
	be := func(n int) { _ = binary.Write(&buf, binary.BigEndian, uint32(n)) }
	be(3)
	mime := "image/jpeg"
	be(len(mime))
	buf.WriteString(mime)
	be(0)
	be(1)
	be(1)
	be(24)
	be(0)
	be(len(data))
	buf.Write(data)
	return buf.Bytes()
}
