package room

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"slices"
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
		if err := json.Unmarshal([]byte(row.OnlyTags), &e.Limit.Filter.Only); err != nil {
			return nil, err
		}
		if err := json.Unmarshal([]byte(row.NeverTags), &e.Limit.Filter.Never); err != nil {
			return nil, err
		}
		e.Limit.Library, e.Limit.SearchOnly = row.LimitLibrary != 0, row.LibrarySearchOnly != 0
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
	return s.txExec(ctx, func(tx *sql.Tx, q *db.Queries) error {
		var unknown string
		err := tx.QueryRowContext(ctx, `SELECT value FROM json_each(?) WHERE value NOT IN (SELECT name FROM tags) LIMIT 1`,
			jsonList(slices.Concat(e.Limit.Filter.Only, e.Limit.Filter.Never))).Scan(&unknown)
		if err == nil {
			return ErrUnknownTag{Tag: unknown}
		}
		if !errors.Is(err, sql.ErrNoRows) {
			return err
		}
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
		OnlyTags: jsonList(e.Limit.Filter.Only), NeverTags: jsonList(e.Limit.Filter.Never),
		LimitLibrary: boolInt(e.Limit.Library), LibrarySearchOnly: boolInt(e.Limit.SearchOnly),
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

// Unfit implements Store.
func (s *SQLStore) Unfit(ctx context.Context, roomID int64, trackIDs []int64, season Season) (outOfSeason, filtered []int64, err error) {
	if len(trackIDs) == 0 {
		return nil, nil, nil
	}
	tags, err := fillerTagsFor(ctx, s.st.Queries, roomID, season)
	if err != nil {
		return nil, nil, err
	}
	rows, err := s.st.Unfit(ctx, db.UnfitParams{Tracks: jsonIDs(trackIDs), SeasonTags: tags.season, OnlyTags: tags.only, NeverTags: tags.never})
	for _, r := range rows {
		if r.OutOfSeason != 0 {
			outOfSeason = append(outOfSeason, r.TrackID)
		}
		if r.Filtered != 0 {
			filtered = append(filtered, r.TrackID)
		}
	}
	return outOfSeason, filtered, err
}

// Outside implements Store.
func (s *SQLStore) Outside(ctx context.Context, trackIDs []int64, f TagFilter) ([]int64, error) {
	rows, err := s.st.Unfit(ctx, db.UnfitParams{
		Tracks: jsonIDs(trackIDs), SeasonTags: "[]", OnlyTags: jsonList(f.Only), NeverTags: jsonList(f.Never),
	})
	var out []int64
	for _, r := range rows {
		if r.Filtered != 0 {
			out = append(out, r.TrackID)
		}
	}
	return out, err
}

// TagFilter implements Store.
func (s *SQLStore) TagFilter(ctx context.Context, roomID int64) (TagFilter, error) {
	return tagFilter(ctx, s.st.Queries, roomID)
}

func tagFilter(ctx context.Context, q *db.Queries, roomID int64) (TagFilter, error) {
	rows, err := q.ListRoomTagFilter(ctx, roomID)
	f := TagFilter{Only: []string{}, Never: []string{}}
	for _, r := range rows {
		if r.Exclude != 0 {
			f.Never = append(f.Never, r.Name)
		} else {
			f.Only = append(f.Only, r.Name)
		}
	}
	return f, err
}

// SetTagFilter implements Store.
func (s *SQLStore) SetTagFilter(ctx context.Context, roomID int64, f TagFilter, season Season, skipSources []string, now time.Time) (old TagFilter, matching int, err error) {
	err = s.tx(ctx, func(q *db.Queries) error {
		var err error
		if old, err = tagFilter(ctx, q, roomID); err != nil {
			return err
		}
		if err := q.ClearRoomTagFilter(ctx, roomID); err != nil {
			return err
		}
		for exclude, tags := range [][]string{f.Only, f.Never} {
			for _, tag := range tags {
				n, err := q.AddRoomTagFilter(ctx, db.AddRoomTagFilterParams{RoomID: roomID, Exclude: int64(exclude), Name: tag})
				if err != nil {
					return err
				}
				if n == 0 {
					return ErrUnknownTag{Tag: tag}
				}
			}
		}
		matching, err = s.filterMatches(ctx, q, roomID, season, skipSources, now)
		return err
	})
	return old, matching, err
}

// FilterMatches implements Store.
func (s *SQLStore) FilterMatches(ctx context.Context, roomID int64, season Season, skipSources []string, now time.Time) (int, error) {
	return s.filterMatches(ctx, s.st.Queries, roomID, season, skipSources, now)
}

func (s *SQLStore) filterMatches(ctx context.Context, q *db.Queries, roomID int64, season Season, skipSources []string, now time.Time) (int, error) {
	tags, err := fillerTagsFor(ctx, q, roomID, season)
	if err != nil {
		return 0, err
	}
	n, err := q.CountRoomFilterMatches(ctx, db.CountRoomFilterMatchesParams{
		RoomID: roomID, Now: now.UnixMilli(), Sources: s.sources(), SkipSources: jsonList(skipSources),
		SeasonTags: tags.season, OnlyTags: tags.only, NeverTags: tags.never,
	})
	return int(n), err
}
