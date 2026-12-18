package room

import (
	"context"
	"database/sql"
	"encoding/json"
	"time"

	"github.com/jpmarr/kookbox/internal/store/db"
	"github.com/jpmarr/kookbox/internal/theme"
)

func jsonList(v []string) string {
	b, _ := json.Marshal(append([]string{}, v...))
	return string(b)
}

func jsonIDs(v []int64) string {
	b, _ := json.Marshal(append([]int64{}, v...))
	return string(b)
}

func mdOf(code int64) theme.MonthDay {
	return theme.MonthDay{Month: time.Month(code / 100), Day: int(code % 100)}
}

func window(start, end sql.NullInt64) *theme.Window {
	if !start.Valid || !end.Valid {
		return nil
	}
	return &theme.Window{Start: mdOf(start.Int64), End: mdOf(end.Int64)}
}

func nullMD(w *theme.Window) (start, end sql.NullInt64) {
	if w == nil {
		return
	}
	return sql.NullInt64{Int64: int64(w.Start.Code()), Valid: true}, sql.NullInt64{Int64: int64(w.End.Code()), Valid: true}
}

// Events implements Store.
func (s *SQLStore) Events(ctx context.Context, roomID int64) ([]StoredEvent, error) {
	rows, err := s.st.ListRoomEvents(ctx, roomID)
	if err != nil {
		return nil, err
	}
	out := make([]StoredEvent, 0, len(rows))
	for _, row := range rows {
		e := StoredEvent{
			ID: row.ID, Name: row.Name, Priority: int(row.Priority), Enabled: row.Enabled != 0,
			Patch: []byte(row.Patch), SeasonShare: int(row.SeasonShare), Managed: row.Managed != 0,
		}
		if err := json.Unmarshal([]byte(row.Fx), &e.Fx); err != nil {
			return nil, err
		}
		if err := json.Unmarshal([]byte(row.SeasonTags), &e.SeasonTags); err != nil {
			return nil, err
		}
		if w := window(row.StartMd, row.EndMd); w != nil {
			e.Schedule.Yearly = w
		} else {
			e.Schedule.From, e.Schedule.Until = time.UnixMilli(row.StartsAt.Int64), time.UnixMilli(row.EndsAt.Int64)
		}
		out = append(out, e)
	}
	return out, nil
}

// PutEvent implements Store.
func (s *SQLStore) PutEvent(ctx context.Context, roomID int64, e StoredEvent, by string, now time.Time) error {
	return s.tx(ctx, func(q *db.Queries) error {
		if err := q.UpsertRoomEvent(ctx, eventParams(roomID, e, by, now)); err != nil {
			return err
		}
		return q.SetPackManaged(ctx, db.SetPackManagedParams{Managed: 0, RoomID: roomID, Pack: e.ID})
	})
}

// InstallPack implements Store.
func (s *SQLStore) InstallPack(ctx context.Context, roomID int64, e StoredEvent, now time.Time) error {
	return s.tx(ctx, func(q *db.Queries) error {
		n, err := q.MarkPackInstalled(ctx, db.MarkPackInstalledParams{RoomID: roomID, Pack: e.ID, InstalledAt: now.UnixMilli()})
		if err != nil || n == 0 {
			return err
		}
		n, err = q.InsertRoomEventIfAbsent(ctx, db.InsertRoomEventIfAbsentParams(eventParams(roomID, e, "", now)))
		if err != nil || n == 0 {
			return err
		}
		return q.SetPackManaged(ctx, db.SetPackManagedParams{Managed: 1, RoomID: roomID, Pack: e.ID})
	})
}

// FollowPacks implements Store.
func (s *SQLStore) FollowPacks(ctx context.Context, roomID int64, events []StoredEvent, now time.Time) error {
	return s.tx(ctx, func(q *db.Queries) error { return putPackEvents(ctx, q, roomID, events, now) })
}

func putPackEvents(ctx context.Context, q *db.Queries, roomID int64, events []StoredEvent, now time.Time) error {
	for _, e := range events {
		if err := q.UpsertRoomEvent(ctx, eventParams(roomID, e, "", now)); err != nil {
			return err
		}
	}
	return nil
}

func eventParams(roomID int64, e StoredEvent, by string, now time.Time) db.UpsertRoomEventParams {
	p := db.UpsertRoomEventParams{
		RoomID: roomID, ID: e.ID, Name: e.Name, Priority: int64(e.Priority), Enabled: boolInt(e.Enabled),
		Patch: string(e.Patch), Fx: jsonList(e.Fx), SeasonTags: jsonList(e.SeasonTags), SeasonShare: int64(e.SeasonShare),
		UpdatedAt: now.UnixMilli(), UpdatedBy: sql.NullString{String: by, Valid: by != ""},
	}
	if e.Schedule.Yearly != nil {
		p.StartMd, p.EndMd = nullMD(e.Schedule.Yearly)
	} else {
		p.StartsAt = sql.NullInt64{Int64: e.Schedule.From.UnixMilli(), Valid: true}
		p.EndsAt = sql.NullInt64{Int64: e.Schedule.Until.UnixMilli(), Valid: true}
	}
	return p
}

// DeleteEvent implements Store.
func (s *SQLStore) DeleteEvent(ctx context.Context, roomID int64, id string) (found bool, err error) {
	err = s.tx(ctx, func(q *db.Queries) error {
		n, err := q.DeleteRoomEvent(ctx, db.DeleteRoomEventParams{RoomID: roomID, ID: id})
		found = n > 0
		if err != nil {
			return err
		}
		return q.SetPackManaged(ctx, db.SetPackManagedParams{Managed: 0, RoomID: roomID, Pack: id})
	})
	return found, err
}

// SetTrackSeasons implements Store.
func (s *SQLStore) SetTrackSeasons(ctx context.Context, roomID, trackID int64, seasons []TrackSeason) error {
	return s.txExec(ctx, func(_ *sql.Tx, q *db.Queries) error {
		if err := q.ClearTrackSeasons(ctx, db.ClearTrackSeasonsParams{RoomID: roomID, TrackID: trackID}); err != nil {
			return err
		}
		for _, ts := range seasons {
			start, end := nullMD(ts.Window)
			if err := q.InsertTrackSeason(ctx, db.InsertTrackSeasonParams{
				RoomID: roomID, TrackID: trackID, Tag: sql.NullString{String: ts.Tag, Valid: ts.Tag != ""}, StartMd: start, EndMd: end,
			}); err != nil {
				return err
			}
		}
		return nil
	})
}

// TrackSeasons implements Store.
func (s *SQLStore) TrackSeasons(ctx context.Context, roomID, trackID int64) ([]TrackSeason, error) {
	rows, err := s.st.ListTrackSeasons(ctx, db.ListTrackSeasonsParams{RoomID: roomID, TrackID: trackID})
	if err != nil {
		return nil, err
	}
	out := make([]TrackSeason, 0, len(rows))
	for _, row := range rows {
		out = append(out, TrackSeason{Tag: row.Tag.String, Window: window(row.StartMd, row.EndMd)})
	}
	return out, nil
}

// HasSeasonWindows implements Store.
func (s *SQLStore) HasSeasonWindows(ctx context.Context, roomID int64) (bool, error) {
	return s.st.HasSeasonWindows(ctx, roomID)
}

// OutOfSeason implements Store.
func (s *SQLStore) OutOfSeason(ctx context.Context, roomID int64, trackIDs []int64, season Season) ([]int64, error) {
	if len(trackIDs) == 0 {
		return nil, nil
	}
	return s.st.OutOfSeason(ctx, db.OutOfSeasonParams{
		RoomID: roomID, Tracks: jsonIDs(trackIDs), SeasonTags: jsonList(season.Tags), Today: int64(season.Today.Code()),
	})
}
