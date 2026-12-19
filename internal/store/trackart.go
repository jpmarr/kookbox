package store

import (
	"database/sql"
	"strconv"
)

// TrackArtID is the art ID for a track: its album for library tracks with album art, else the source's art ref.
func TrackArtID(source string, ref sql.NullString, albumID sql.NullInt64, albumArt sql.NullString) string {
	if source == localSource {
		if albumID.Valid && albumArt.Valid {
			return strconv.FormatInt(albumID.Int64, 10)
		}
		return ""
	}
	return ref.String
}

// TrackArtRev versions library album art; other sources' art is immutable.
func TrackArtRev(source string, rev sql.NullString) string {
	if source == localSource {
		return rev.String
	}
	return ""
}

// SourceLink is the track's page on its source, for sources whose terms require attribution.
func SourceLink(source, ref string) string {
	if source == "spotify" {
		return "https://open.spotify.com/track/" + ref
	}
	return ""
}
