package library

import (
	"bytes"
	"encoding/binary"
	"errors"
	"io"
	"time"
)

var errNoDuration = errors.New("duration not found")

const mp3SyncWindow = 64 << 10

// headerDuration reads the duration from FLAC STREAMINFO or MP3 Xing/Info/VBRI/CBR headers.
func headerDuration(r io.ReadSeeker, size int64) (time.Duration, error) {
	var magic [4]byte
	if _, err := r.Seek(0, io.SeekStart); err != nil {
		return 0, err
	}
	if _, err := io.ReadFull(r, magic[:]); err != nil {
		return 0, err
	}
	if string(magic[:]) == "fLaC" {
		return flacDuration(r)
	}
	return mp3Duration(r, size)
}

func flacDuration(r io.Reader) (time.Duration, error) {
	var hdr [4]byte
	if _, err := io.ReadFull(r, hdr[:]); err != nil {
		return 0, err
	}
	if hdr[0]&0x7f != 0 {
		return 0, errNoDuration
	}
	var si [18]byte
	if _, err := io.ReadFull(r, si[:]); err != nil {
		return 0, err
	}
	v := binary.BigEndian.Uint64(si[10:18])
	rate := v >> 44
	samples := v & (1<<36 - 1)
	if rate == 0 || samples == 0 {
		return 0, errNoDuration
	}
	return time.Duration(samples) * time.Second / time.Duration(rate), nil
}

type mpegHeader struct {
	version   int // 1, 2 or 25 (2.5)
	layer     int
	bitrate   int // bits per second
	rate      int
	mono      bool
	frameSize int
}

var (
	bitratesV1L3 = [16]int{0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0}
	bitratesV2L3 = [16]int{0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0}
	sampleRates  = [3]int{44100, 48000, 32000}
)

func parseMPEGHeader(b []byte) (mpegHeader, bool) {
	if len(b) < 4 || b[0] != 0xff || b[1]&0xe0 != 0xe0 {
		return mpegHeader{}, false
	}
	var h mpegHeader
	switch (b[1] >> 3) & 3 {
	case 0:
		h.version = 25
	case 2:
		h.version = 2
	case 3:
		h.version = 1
	default:
		return h, false
	}
	if (b[1]>>1)&3 != 1 {
		return h, false
	}
	h.layer = 3
	bi, si := b[2]>>4, (b[2]>>2)&3
	if si == 3 {
		return h, false
	}
	h.rate = sampleRates[si]
	if h.version == 1 {
		h.bitrate = bitratesV1L3[bi] * 1000
	} else {
		h.bitrate = bitratesV2L3[bi] * 1000
		h.rate /= 2
		if h.version == 25 {
			h.rate /= 2
		}
	}
	if h.bitrate == 0 {
		return h, false
	}
	h.mono = b[3]>>6 == 3
	padding := int(b[2]>>1) & 1
	coef := 144
	if h.version != 1 {
		coef = 72
	}
	h.frameSize = coef*h.bitrate/h.rate + padding
	return h, true
}

func (h mpegHeader) samplesPerFrame() int {
	if h.version == 1 {
		return 1152
	}
	return 576
}

func (h mpegHeader) sideInfoSize() int {
	switch {
	case h.version == 1 && h.mono:
		return 17
	case h.version == 1:
		return 32
	case h.mono:
		return 9
	default:
		return 17
	}
}

func mp3Duration(r io.ReadSeeker, size int64) (time.Duration, error) {
	start, err := id3v2Size(r)
	if err != nil {
		return 0, err
	}
	if _, err := r.Seek(start, io.SeekStart); err != nil {
		return 0, err
	}
	buf := make([]byte, mp3SyncWindow)
	n, err := io.ReadFull(r, buf)
	if err != nil && !errors.Is(err, io.ErrUnexpectedEOF) {
		return 0, err
	}
	buf = buf[:n]
	for i := 0; i+4 <= len(buf); i++ {
		h, ok := parseMPEGHeader(buf[i:])
		if !ok {
			continue
		}
		next := i + h.frameSize
		if next+4 <= len(buf) {
			if _, ok := parseMPEGHeader(buf[next:]); !ok {
				continue
			}
		}
		if frames := vbrFrames(buf[i:], h); frames > 0 {
			return time.Duration(frames*h.samplesPerFrame()) * time.Second / time.Duration(h.rate), nil
		}
		audio := size - start - int64(i)
		return time.Duration(audio*8) * time.Second / time.Duration(h.bitrate), nil
	}
	return 0, errNoDuration
}

func vbrFrames(frame []byte, h mpegHeader) int {
	off := 4 + h.sideInfoSize()
	if off+12 <= len(frame) {
		tag := string(frame[off : off+4])
		if (tag == "Xing" || tag == "Info") && frame[off+7]&1 != 0 {
			return int(binary.BigEndian.Uint32(frame[off+8:]))
		}
	}
	if 36+18 <= len(frame) && bytes.Equal(frame[36:40], []byte("VBRI")) {
		return int(binary.BigEndian.Uint32(frame[36+14:]))
	}
	return 0
}

func id3v2Size(r io.ReadSeeker) (int64, error) {
	if _, err := r.Seek(0, io.SeekStart); err != nil {
		return 0, err
	}
	var h [10]byte
	if _, err := io.ReadFull(r, h[:]); err != nil {
		if errors.Is(err, io.ErrUnexpectedEOF) || errors.Is(err, io.EOF) {
			return 0, nil
		}
		return 0, err
	}
	if string(h[:3]) != "ID3" {
		return 0, nil
	}
	n := int64(h[6]&0x7f)<<21 | int64(h[7]&0x7f)<<14 | int64(h[8]&0x7f)<<7 | int64(h[9]&0x7f)
	n += 10
	if h[5]&0x10 != 0 {
		n += 10
	}
	return n, nil
}
