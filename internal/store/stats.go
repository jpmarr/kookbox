package store

import (
	"context"
	"database/sql"
)

// Stats counts what happened to a track, album, artist or user's requests in a room.
type Stats struct {
	Played    int
	Requested int
	Skipped   int
	VotedOff  int
}

const statColumns = `SELECT
    count(*) FILTER (WHERE pe.kind = 'played'),
    count(*) FILTER (WHERE pe.kind = 'requested'),
    count(*) FILTER (WHERE pe.kind = 'skipped'),
    count(*) FILTER (WHERE pe.kind = 'voted_off')
FROM play_events pe `

func (s *Store) stats(ctx context.Context, query string, args ...any) (Stats, error) {
	var st Stats
	err := s.DB.QueryRowContext(ctx, statColumns+query, args...).Scan(&st.Played, &st.Requested, &st.Skipped, &st.VotedOff)
	return st, err
}

// TrackStats rolls up a library track's events in a room.
func (s *Store) TrackStats(ctx context.Context, roomID, trackID int64) (Stats, error) {
	return s.stats(ctx, `WHERE pe.room_id = :room AND pe.track_id = :id`, sql.Named("room", roomID), sql.Named("id", trackID))
}

// AlbumStats rolls up the events of an album's tracks in a room.
func (s *Store) AlbumStats(ctx context.Context, roomID, albumID int64) (Stats, error) {
	return s.stats(ctx, `JOIN tracks t ON t.id = pe.track_id WHERE pe.room_id = :room AND t.album_id = :id`,
		sql.Named("room", roomID), sql.Named("id", albumID))
}

// ArtistStats rolls up the events of an artist's tracks in a room: its loose tracks and those on its albums.
func (s *Store) ArtistStats(ctx context.Context, roomID, artistID int64) (Stats, error) {
	cond, args := RateTarget{ArtistID: artistID}.cond()
	return s.stats(ctx, `JOIN tracks t ON t.id = pe.track_id WHERE pe.room_id = :room AND `+cond,
		append(args, sql.Named("room", roomID))...)
}

// UserStats rolls up what happened to a user's requests in a room, and how many they made.
func (s *Store) UserStats(ctx context.Context, roomID int64, userID string) (Stats, error) {
	return s.stats(ctx, `WHERE pe.room_id = :room AND pe.subject_user_id = :id`,
		sql.Named("room", roomID), sql.Named("id", userID))
}
