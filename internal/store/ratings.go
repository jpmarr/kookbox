package store

import (
	"context"
	"database/sql"
	"errors"
)

const localSource = "local"

// ErrNoTracks is returned by Rate when the target has no live library track.
var ErrNoTracks = errors.New("store: no live library tracks to rate")

// Ratings picks whose stars a listing shows and filters on: RatedBy, or Viewer when empty. Another user's stars
// count only while their ratings are public. Min 0 means no filter; otherwise stars must be in [Min, Max].
type Ratings struct {
	Viewer  string
	RatedBy string
	Min     int
	Max     int
}

func (r Ratings) args() []any {
	rater := r.RatedBy
	if rater == "" {
		rater = r.Viewer
	}
	return []any{sql.Named("rater", rater), sql.Named("viewer", r.Viewer), sql.Named("rmin", r.Min), sql.Named("rmax", r.Max)}
}

const visibleRating = `r.user_id = :rater AND r.track_id = t.id
    AND (:rater = :viewer OR EXISTS (SELECT 1 FROM users ru WHERE ru.id = :rater AND ru.public_ratings = 1))`

const (
	ratingColumn = `ifnull((SELECT r.stars FROM ratings r WHERE ` + visibleRating + `), 0)`
	ratingFilter = `(:rmin = 0 OR EXISTS (SELECT 1 FROM ratings r WHERE ` + visibleRating + `
    AND r.stars BETWEEN :rmin AND :rmax))`
)

// RateTarget is what a rating applies to: one track by its public ref, an album, or an artist's tracks (Loose: only
// those without an album). An artist's tracks are its loose tracks and the tracks of its albums, as browsed.
type RateTarget struct {
	TrackID     int64
	TrackSource string
	TrackRef    string
	AlbumID     int64
	ArtistID    int64
	Loose       bool
}

func (t RateTarget) cond() (string, []any) { return t.condAs("") }

// condAs suffixes the parameter names with k so several targets can share one statement.
func (t RateTarget) condAs(k string) (string, []any) {
	target, src, ref := "target"+k, "tsource"+k, "tref"+k
	switch {
	case t.TrackSource == localSource:
		return `t.id = :` + target + ` AND t.source = 'local'`, []any{sql.Named(target, t.TrackID)}
	case t.TrackSource != "":
		return `t.source = :` + src + ` AND t.source_ref = :` + ref, []any{sql.Named(src, t.TrackSource), sql.Named(ref, t.TrackRef)}
	case t.AlbumID != 0:
		return `t.album_id = :` + target, []any{sql.Named(target, t.AlbumID)}
	case t.Loose:
		return `t.artist_id = :` + target + ` AND t.album_id IS NULL`, []any{sql.Named(target, t.ArtistID)}
	default:
		return `((t.artist_id = :` + target + ` AND t.album_id IS NULL)
    OR t.album_id IN (SELECT al.id FROM albums al WHERE al.artist_id = :` + target + `))`, []any{sql.Named(target, t.ArtistID)}
	}
}

// Rate sets userID's stars on the target's live library tracks, or clears them when stars is 0, and reports how
// many tracks the target holds. A nonzero roomID logs a rated play event per track in that room.
func (s *Store) Rate(ctx context.Context, roomID int64, userID string, target RateTarget, stars int, now int64) (int, error) {
	cond, args := target.cond()
	args = append(args, sql.Named("user", userID), sql.Named("stars", stars), sql.Named("now", now), sql.Named("room", roomID))
	live := `FROM tracks t WHERE ` + cond + ` AND t.removed_at IS NULL AND t.admitted = 1`
	tx, err := s.DB.BeginTx(ctx, nil)
	if err != nil {
		return 0, err
	}
	defer func() { _ = tx.Rollback() }()
	var n int
	if err := tx.QueryRowContext(ctx, `SELECT count(*) `+live, args...).Scan(&n); err != nil {
		return 0, err
	}
	if n == 0 {
		return 0, ErrNoTracks
	}
	write := `DELETE FROM ratings WHERE user_id = :user AND track_id IN (SELECT t.id ` + live + `)`
	if stars > 0 {
		write = `INSERT INTO ratings (user_id, track_id, stars, rated_at) SELECT :user, t.id, :stars, :now ` + live + `
ON CONFLICT (user_id, track_id) DO UPDATE SET stars = excluded.stars, rated_at = excluded.rated_at`
	}
	if _, err := tx.ExecContext(ctx, write, args...); err != nil {
		return 0, err
	}
	if roomID != 0 {
		if _, err := tx.ExecContext(ctx, `INSERT INTO play_events (room_id, track_id, user_id, subject_user_id, kind, at, data)
SELECT :room, t.id, :user, :user, 'rated', :now, json_object('stars', :stars) `+live, args...); err != nil {
			return 0, err
		}
	}
	return n, tx.Commit()
}

// TrackRating returns userID's stars on the library track with this public ref, or 0.
func (s *Store) TrackRating(ctx context.Context, userID, source, ref string, trackID int64) (int, error) {
	if source == "" || userID == "" {
		return 0, nil
	}
	cond, args := RateTarget{TrackID: trackID, TrackSource: source, TrackRef: ref}.cond()
	var stars int
	err := s.DB.QueryRowContext(ctx, `SELECT r.stars FROM ratings r JOIN tracks t ON t.id = r.track_id
WHERE r.user_id = :user AND `+cond, append(args, sql.Named("user", userID))...).Scan(&stars)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, nil
	}
	return stars, err
}
