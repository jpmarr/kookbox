package room

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"time"

	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

// SQLStore is the SQLite Store.
type SQLStore struct {
	st *store.Store
}

// NewSQLStore wraps an open store.
func NewSQLStore(st *store.Store) *SQLStore { return &SQLStore{st: st} }

var _ Store = (*SQLStore)(nil)

func (s *SQLStore) tx(ctx context.Context, fn func(q *db.Queries) error) (err error) {
	tx, err := s.st.DB.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	committed := false
	defer func() {
		if !committed {
			err = errors.Join(err, tx.Rollback())
		}
	}()
	if err = fn(s.st.WithTx(tx)); err != nil {
		return err
	}
	committed = true
	return tx.Commit()
}

// Load implements Store.
func (s *SQLStore) Load(ctx context.Context, roomID int64) ([]*Entry, error) {
	var out []*Entry
	err := s.tx(ctx, func(q *db.Queries) error {
		cycle, err := q.GetRoomCycle(ctx, roomID)
		if err != nil {
			return err
		}
		if err := q.FillBag(ctx, db.FillBagParams{RoomID: roomID, Cycle: cycle}); err != nil {
			return err
		}
		gone, err := q.ListGoneQueueEntries(ctx, roomID)
		if err != nil {
			return err
		}
		for _, id := range gone {
			if err := q.DeleteQueueEntry(ctx, id); err != nil {
				return err
			}
		}
		if err := q.ReleaseOrphanReservations(ctx, roomID); err != nil {
			return err
		}
		rows, err := q.ListQueueView(ctx, roomID)
		if err != nil {
			return err
		}
		out = make([]*Entry, 0, len(rows))
		for _, r := range rows {
			out = append(out, &Entry{
				ID: r.ID,
				Track: Track{
					ID: r.TrackID, Source: r.Source, Title: r.Title, ArtistID: r.ArtistID.Int64, Artist: r.ArtistName.String,
					Album: r.AlbumTitle.String, Duration: time.Duration(r.DurationMs) * time.Millisecond,
				},
				Kind:        Kind(r.Kind),
				RequestedBy: r.RequestedBy.String,
				Dedication:  r.Dedication.String,
				Locked:      r.Locked != 0,
				NonAutoplay: r.NonAutoplay != 0,
				CreatedAt:   time.UnixMilli(r.CreatedAt),
			})
		}
		return nil
	})
	return out, err
}

// Track implements Store.
func (s *SQLStore) Track(ctx context.Context, trackID int64) (Track, error) {
	return track(ctx, s.st.Queries, trackID)
}

func track(ctx context.Context, q *db.Queries, id int64) (Track, error) {
	v, err := q.GetTrackView(ctx, id)
	if errors.Is(err, sql.ErrNoRows) || (err == nil && v.RemovedAt.Valid) {
		return Track{}, ErrGone
	}
	if err != nil {
		return Track{}, err
	}
	return Track{
		ID: v.ID, Source: v.Source, Title: v.Title, ArtistID: v.ArtistID.Int64, Artist: v.ArtistName.String, Album: v.AlbumTitle.String,
		Duration: time.Duration(v.DurationMs) * time.Millisecond,
	}, nil
}

// Draw implements Store.
func (s *SQLStore) Draw(ctx context.Context, roomID int64, opts DrawOpts, now time.Time) (t Track, ok bool, err error) {
	exclude, err := json.Marshal(append([]int64{}, opts.ExcludeTracks...))
	if err != nil {
		return Track{}, false, err
	}
	narrowed := opts.ExcludeArtist != 0 || len(opts.ExcludeTracks) > 0
	err = s.tx(ctx, func(q *db.Queries) error {
		cycle, err := q.GetRoomCycle(ctx, roomID)
		if err != nil {
			return err
		}
		filled, rolled := false, false
		for {
			id, err := q.DrawFiller(ctx, db.DrawFillerParams{
				RoomID: roomID, Cycle: cycle, ExcludeArtist: opts.ExcludeArtist, ExcludeTracks: string(exclude),
			})
			if errors.Is(err, sql.ErrNoRows) {
				if rolled {
					return nil
				}
				if !filled {
					filled = true
					if err := q.FillBag(ctx, db.FillBagParams{RoomID: roomID, Cycle: cycle}); err != nil {
						return err
					}
					continue
				}
				if narrowed {
					return nil
				}
				undrawn, err := q.CountUndrawn(ctx, db.CountUndrawnParams{RoomID: roomID, Cycle: cycle})
				if err != nil || undrawn > 0 {
					return err
				}
				if live, err := q.CountBag(ctx, db.CountBagParams{RoomID: roomID, Cycle: cycle}); err != nil || live == 0 {
					return err
				}
				cycle++
				if err := q.SetRoomCycle(ctx, db.SetRoomCycleParams{Cycle: cycle, ID: roomID}); err != nil {
					return err
				}
				if err := q.FillBag(ctx, db.FillBagParams{RoomID: roomID, Cycle: cycle}); err != nil {
					return err
				}
				rolled = true
				continue
			}
			if err != nil {
				return err
			}
			if opts.Eligible != nil && !opts.Eligible(id, now) {
				if err := markPlayed(ctx, q, roomID, id, now); err != nil {
					return err
				}
				continue
			}
			t, err = track(ctx, q, id)
			ok = err == nil
			return err
		}
	})
	return t, ok, err
}

// AlbumTracks implements Store.
func (s *SQLStore) AlbumTracks(ctx context.Context, source string, albumID int64) ([]Track, error) {
	rows, err := s.st.ListAlbumTrackViews(ctx, db.ListAlbumTrackViewsParams{
		AlbumID: sql.NullInt64{Int64: albumID, Valid: true}, Source: source,
	})
	if err != nil {
		return nil, err
	}
	out := make([]Track, len(rows))
	for i, r := range rows {
		out[i] = Track{
			ID: r.ID, Source: r.Source, Title: r.Title, ArtistID: r.ArtistID.Int64, Artist: r.ArtistName.String,
			Album: r.AlbumTitle.String, Duration: time.Duration(r.DurationMs) * time.Millisecond,
		}
	}
	return out, nil
}

func markPlayed(ctx context.Context, q *db.Queries, roomID, trackID int64, now time.Time) error {
	return q.MarkPlayed(ctx, db.MarkPlayedParams{
		At: sql.NullInt64{Int64: now.UnixMilli(), Valid: true}, RoomID: roomID, TrackID: trackID,
	})
}

// Commit implements Store.
func (s *SQLStore) Commit(ctx context.Context, roomID int64, c Change, now time.Time) error {
	ids := make([]int64, len(c.Order))
	err := s.tx(ctx, func(q *db.Queries) error {
		for _, e := range c.Removed {
			if e.ID == 0 {
				continue
			}
			if err := q.DeleteQueueEntry(ctx, e.ID); err != nil {
				return err
			}
			if err := q.ReleaseReservation(ctx, db.ReleaseReservationParams{
				RoomID: roomID, EntryID: sql.NullInt64{Int64: e.ID, Valid: true},
			}); err != nil {
				return err
			}
		}
		for _, e := range c.Requested {
			n, err := q.MakeRequest(ctx, db.MakeRequestParams{
				RequestedBy: sql.NullString{String: e.RequestedBy, Valid: e.RequestedBy != ""},
				Dedication:  sql.NullString{String: e.Dedication, Valid: e.Dedication != ""},
				Locked:      boolInt(e.Locked), NonAutoplay: boolInt(e.NonAutoplay), CreatedAt: e.CreatedAt.UnixMilli(), ID: e.ID,
			})
			if err != nil {
				return err
			}
			if n == 0 {
				return ErrGone
			}
			if err := q.ReleaseReservation(ctx, db.ReleaseReservationParams{
				RoomID: roomID, EntryID: sql.NullInt64{Int64: e.ID, Valid: true},
			}); err != nil {
				return err
			}
		}
		if err := q.ParkQueuePositions(ctx, roomID); err != nil {
			return err
		}
		for i, e := range c.Order {
			ids[i] = e.ID
			if e.ID == 0 {
				id, err := insert(ctx, q, roomID, e, int64(-1_000_000-i))
				if err != nil {
					return err
				}
				ids[i] = id
			}
			if err := q.SetQueuePosition(ctx, db.SetQueuePositionParams{Position: int64(i + 1), ID: ids[i]}); err != nil {
				return err
			}
		}
		for _, t := range c.Drawn {
			if err := markPlayed(ctx, q, roomID, t, now); err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
		return err
	}
	for i, e := range c.Order {
		e.ID = ids[i]
	}
	return nil
}

func insert(ctx context.Context, q *db.Queries, roomID int64, e *Entry, pos int64) (int64, error) {
	id, err := q.InsertQueueEntry(ctx, db.InsertQueueEntryParams{
		RoomID:      roomID,
		Position:    pos,
		Kind:        string(e.Kind),
		RequestedBy: sql.NullString{String: e.RequestedBy, Valid: e.RequestedBy != ""},
		Dedication:  sql.NullString{String: e.Dedication, Valid: e.Dedication != ""},
		Locked:      boolInt(e.Locked),
		NonAutoplay: boolInt(e.NonAutoplay),
		CreatedAt:   e.CreatedAt.UnixMilli(),
		TrackID:     e.Track.ID,
	})
	if errors.Is(err, sql.ErrNoRows) {
		return 0, ErrGone
	}
	if err != nil {
		return 0, err
	}
	if e.Kind == Filler {
		err = q.ReserveTrack(ctx, db.ReserveTrackParams{
			EntryID: sql.NullInt64{Int64: id, Valid: true}, RoomID: roomID, TrackID: e.Track.ID,
		})
	}
	return id, err
}

// Refresh implements Store.
func (s *SQLStore) Refresh(ctx context.Context, roomID int64) (gone []int64, err error) {
	err = s.tx(ctx, func(q *db.Queries) error {
		cycle, err := q.GetRoomCycle(ctx, roomID)
		if err != nil {
			return err
		}
		if err := q.FillBag(ctx, db.FillBagParams{RoomID: roomID, Cycle: cycle}); err != nil {
			return err
		}
		gone, err = q.ListGoneQueueEntries(ctx, roomID)
		return err
	})
	return gone, err
}

func boolInt(b bool) int64 {
	if b {
		return 1
	}
	return 0
}
