package main

import (
	"database/sql"
	"path/filepath"
	"testing"

	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/store"
)

func TestAdmitPendingStoresArtRef(t *testing.T) {
	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	ref := source.TrackRef{Source: "spotify", ID: "4uLU6hMCjMI75M1A2tKUQC"}
	artOf := func(tr source.Track) sql.NullString {
		t.Helper()
		id, err := admitPending(t.Context(), st, tr)
		if err != nil {
			t.Fatal(err)
		}
		var art sql.NullString
		if err := st.DB.QueryRowContext(t.Context(), `SELECT art_ref FROM tracks WHERE id = ?`, id).Scan(&art); err != nil {
			t.Fatal(err)
		}
		return art
	}
	if got := artOf(source.Track{Ref: ref, Title: "Song", Art: &source.ArtRef{Source: "spotify", ID: "ab67"}}); got.String != "ab67" {
		t.Fatalf("art_ref %v", got)
	}
	if got := artOf(source.Track{Ref: ref, Title: "Song", Art: &source.ArtRef{Source: "local", ID: "7"}}); got.Valid {
		t.Fatalf("art from another source stored: %v", got)
	}
	if got := artOf(source.Track{Ref: ref, Title: "Song"}); got.Valid {
		t.Fatalf("art_ref kept without art: %v", got)
	}
}

func TestAdmitPendingNormalisesISRC(t *testing.T) {
	st, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "k.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	for in, want := range map[string]sql.NullString{
		"gb-aaa-00-00001": {String: "GBAAA0000001", Valid: true},
		"unknown":         {},
	} {
		id, err := admitPending(t.Context(), st, source.Track{Ref: source.TrackRef{Source: "subsonic:home", ID: in}, Title: "Song", ISRC: in})
		if err != nil {
			t.Fatal(err)
		}
		var got sql.NullString
		if err := st.DB.QueryRowContext(t.Context(), `SELECT isrc FROM tracks WHERE id = ?`, id).Scan(&got); err != nil || got != want {
			t.Errorf("isrc %q stored as %v, want %v (%v)", in, got, want, err)
		}
	}
}
