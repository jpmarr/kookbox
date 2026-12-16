// Package qrterm draws QR codes in a terminal with half-block glyphs.
package qrterm

import (
	"bufio"
	"io"

	"rsc.io/qr"
)

// QuietZone is the light border, in modules, drawn around the code.
const QuietZone = 4

// Render writes text as a QR code, two module rows per line, for a dark terminal background:
// light modules are drawn and dark modules are left blank.
func Render(w io.Writer, text string) error {
	c, err := qr.Encode(text, qr.M)
	if err != nil {
		return err
	}
	return draw(w, Matrix(c))
}

// Matrix returns the code's modules, true for dark, with the quiet zone added.
func Matrix(c *qr.Code) [][]bool {
	n := c.Size + 2*QuietZone
	m := make([][]bool, n)
	for y := range m {
		m[y] = make([]bool, n)
		for x := range m[y] {
			m[y][x] = c.Black(x-QuietZone, y-QuietZone)
		}
	}
	return m
}

var glyphs = [2][2]string{
	{"█", "▀"},
	{"▄", " "},
}

func draw(w io.Writer, m [][]bool) error {
	bw := bufio.NewWriter(w)
	for y := 0; y < len(m); y += 2 {
		for x := range m[y] {
			bottom := true
			if y+1 < len(m) {
				bottom = m[y+1][x]
			}
			_, _ = bw.WriteString(glyphs[b2i(m[y][x])][b2i(bottom)])
		}
		_ = bw.WriteByte('\n')
	}
	return bw.Flush()
}

func b2i(b bool) int {
	if b {
		return 1
	}
	return 0
}
