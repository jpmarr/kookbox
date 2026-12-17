package main

import (
	"context"
	"errors"
	"testing"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/source"
)

type fakeSource struct {
	source.MusicSource
	got  []source.Page
	res  source.Results
	err  error
	text string
}

func (f *fakeSource) Search(_ context.Context, q source.Query, p source.Page) (source.Results, error) {
	f.text = q.Text
	f.got = append(f.got, p)
	return f.res, f.err
}

func TestSourceSearcher(t *testing.T) {
	track := source.Track{Ref: source.TrackRef{Source: "local", ID: "7"}, Title: "T", Artist: "A", Album: "B", Duration: 61500 * time.Millisecond}
	cases := []struct {
		name      string
		q         *kookboxv1.Search
		res       source.Results
		err       error
		wantPage  source.Page
		wantTotal uint32
		wantCode  kookboxv1.ErrorCode
		wantTitle string
	}{
		{name: "default page", q: &kookboxv1.Search{Query: " t "}, res: source.Results{Tracks: []source.Track{track}},
			wantPage: source.Page{Offset: 0, Limit: 20}, wantTotal: 1},
		{name: "more on page 2", q: &kookboxv1.Search{Query: "t", Page: 2, PageSize: 10}, res: source.Results{Tracks: []source.Track{track}, More: true},
			wantPage: source.Page{Offset: 20, Limit: 10}, wantTotal: 22},
		{name: "page size capped", q: &kookboxv1.Search{Query: "t", PageSize: 500},
			wantPage: source.Page{Offset: 0, Limit: 50}, wantTotal: 0},
		{name: "invalid utf-8 replaced", q: &kookboxv1.Search{Query: "t"},
			res:      source.Results{Tracks: []source.Track{{Ref: track.Ref, Title: "a\xffb", Artist: "A", Album: "B", Duration: track.Duration}}},
			wantPage: source.Page{Limit: 20}, wantTotal: 1, wantTitle: "a\uFFFDb"},
		{name: "empty query", q: &kookboxv1.Search{Query: "  "}, wantCode: kookboxv1.ErrorCode_ERROR_CODE_INVALID},
		{name: "source error", q: &kookboxv1.Search{Query: "t"}, err: errors.New("boom"),
			wantPage: source.Page{Limit: 20}, wantCode: kookboxv1.ErrorCode_ERROR_CODE_INTERNAL},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			src := &fakeSource{res: c.res, err: c.err}
			out, e := sourceSearcher{src: src}.Search(t.Context(), auth.Principal{}, "", c.q)
			if c.wantCode != kookboxv1.ErrorCode_ERROR_CODE_UNSPECIFIED {
				if e.GetCode() != c.wantCode || out != nil {
					t.Fatalf("got %v, %v; want code %v", out, e, c.wantCode)
				}
				return
			}
			if e != nil {
				t.Fatalf("error %v", e)
			}
			if len(src.got) != 1 || src.got[0] != c.wantPage || src.text != "t" {
				t.Fatalf("source called with %v %q", src.got, src.text)
			}
			if out.GetTotal() != c.wantTotal || out.GetPage() != c.q.GetPage() || len(out.GetTracks()) != len(c.res.Tracks) {
				t.Fatalf("result %v", out)
			}
			if len(c.res.Tracks) > 0 {
				got := out.GetTracks()[0]
				want := c.wantTitle
				if want == "" {
					want = "T"
				}
				if got.GetRef().GetId() != "7" || got.GetRef().GetSource() != "local" || got.GetTitle() != want ||
					got.GetArtist() != "A" || got.GetAlbum() != "B" || got.GetDurationMs() != 61500 {
					t.Fatalf("track %v", got)
				}
			}
		})
	}
}
