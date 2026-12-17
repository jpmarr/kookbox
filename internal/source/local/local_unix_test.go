//go:build unix

package local

import (
	"context"
	"path/filepath"
	"syscall"
	"testing"
	"time"

	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/source/decode"
)

func TestCancelledDecodeIsReapedWithoutRead(t *testing.T) {
	ffmpeg := ffmpegOrSkip(t)
	_, st, root := setup(t)
	src := New(st, ffmpeg)
	encodeSine(t, ffmpeg, filepath.Join(root, "long", "long.flac"), 30)
	scanAll(t, st, root)
	res, _ := src.Search(t.Context(), source.Query{Text: "tone"}, source.Page{Limit: 1})

	ctx, cancel := context.WithCancel(t.Context())
	r, err := src.Open(ctx, res.Tracks[0].Ref, 0)
	if err != nil {
		t.Fatal(err)
	}
	defer r.Close()
	pid := r.(*decode.Decoder).PID()
	cancel()
	deadline := time.Now().Add(5 * time.Second)
	for syscall.Kill(pid, 0) == nil {
		if time.Now().After(deadline) {
			t.Fatal("cancelled ffmpeg was not reaped")
		}
		time.Sleep(10 * time.Millisecond)
	}
}
