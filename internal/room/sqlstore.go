package room

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"slices"
	"time"

	"github.com/jpmarr/kookbox/internal/library"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

// SQLStore is the SQLite Store.
type SQLStore struct {
	st      *store.Store
	sources func() string
}

// NewSQLStore wraps an open store. Tracks from every source are eligible until WithSources narrows them.
func NewSQLStore(st *store.Store) *SQLStore {
	return &SQLStore{st: st, sources: func() string { return "[]" }}
}

// WithSources limits queue restoration and filler to tracks from the given sources.
func (s *SQLStore) WithSources(ids []string) *SQLStore {
	if len(ids) == 0 {
		panic("room: WithSources needs at least one source")
	}
	return s.WithSourcesFunc(func() []string { return ids })
}

// WithSourcesFunc is WithSources for a set of sources that can change while rooms run.
func (s *SQLStore) WithSourcesFunc(ids func() []string) *SQLStore {
	return &SQLStore{st: s.st, sources: func() string {
		cur := ids()
		b, err := json.Marshal(cur)
		if err != nil || len(cur) == 0 {
			panic("room: WithSources needs at least one source")
		}
		return string(b)
	}}
}

var _ Store = (*SQLStore)(nil)

func (s *SQLStore) tx(ctx context.Context, fn func(q *db.Queries) error) error {
	return s.txExec(ctx, func(_ *sql.Tx, q *db.Queries) error { return fn(q) })
}

func (s *SQLStore) txExec(ctx context.Context, fn func(tx *sql.Tx, q *db.Queries) error) (err error) {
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
	if err = fn(tx, s.st.WithTx(tx)); err != nil {
		return err
	}
	committed = true
	return tx.Commit()
}

// Load implements Store.
func (s *SQLStore) Load(ctx context.Context, roomID int64) ([]*Entry, []int64, error) {
	var out []*Entry
	var gone []int64
	err := s.tx(ctx, func(q *db.Queries) error {
		cycle, err := q.GetRoomCycle(ctx, roomID)
		if err != nil {
			return err
		}
		if err := q.FillBag(ctx, db.FillBagParams{RoomID: roomID, Cycle: cycle, Sources: s.sources()}); err != nil {
			return err
		}
		if gone, err = q.ListGoneQueueEntries(ctx, db.ListGoneQueueEntriesParams{RoomID: roomID, Sources: s.sources()}); err != nil {
			return err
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
					ID: r.TrackID, Source: r.Source, SourceRef: canonicalRef(r.Source, r.SourceRef), ISRC: r.Isrc.String, Title: r.Title,
					ArtistID: r.ArtistID.Int64, Artist: r.ArtistName.String, Album: r.AlbumTitle.String,
					Duration: time.Duration(r.DurationMs) * time.Millisecond, Link: store.SourceLink(r.Source, r.SourceRef),
					ArtID: store.TrackArtID(r.Source, r.ArtRef, r.AlbumID, r.AlbumArtPath), ArtRev: store.TrackArtRev(r.Source, r.AlbumArtRev),
				},
				Kind:        Kind(r.Kind),
				RequestedBy: r.RequestedBy.String,
				Dedication:  r.Dedication.String,
				DedicatedTo: r.DedicatedTo.String,
				Locked:      r.Locked != 0,
				NonAutoplay: r.NonAutoplay != 0,
				CreatedAt:   time.UnixMilli(r.CreatedAt),
			})
		}
		return nil
	})
	return out, gone, err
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
		ID: v.ID, Source: v.Source, SourceRef: canonicalRef(v.Source, v.SourceRef), ISRC: v.Isrc.String, Title: v.Title,
		ArtistID: v.ArtistID.Int64, Artist: v.ArtistName.String, Album: v.AlbumTitle.String,
		Duration: time.Duration(v.DurationMs) * time.Millisecond, Link: store.SourceLink(v.Source, v.SourceRef),
		ArtID: store.TrackArtID(v.Source, v.ArtRef, v.AlbumID, v.AlbumArtPath), ArtRev: store.TrackArtRev(v.Source, v.AlbumArtRev),
		Pending: v.Admitted == 0,
	}, nil
}

// TrackID implements Store.
func (s *SQLStore) TrackID(ctx context.Context, source, ref string) (int64, error) {
	id, err := s.st.GetTrackIDBySourceRef(ctx, db.GetTrackIDBySourceRefParams{Source: source, SourceRef: ref})
	if errors.Is(err, sql.ErrNoRows) {
		return 0, ErrGone
	}
	return id, err
}

// canonicalRef is empty for local files, whose public id is the library id.
func canonicalRef(source, ref string) string {
	if source == library.Source {
		return ""
	}
	return ref
}

// Draw implements Store.
func (s *SQLStore) Draw(ctx context.Context, roomID int64, opts DrawOpts, now time.Time) (t Track, ok bool, err error) {
	d := drawer{
		roomID: roomID, opts: opts, exclude: jsonIDs(slices.Concat(opts.ExcludeTracks, opts.Avoid)), now: now, sources: s.sources(), skip: jsonList(opts.SkipSources),
	}
	narrowed := opts.ExcludeArtist != 0 || len(opts.ExcludeTracks) > 0
	err = s.txExec(ctx, func(tx *sql.Tx, q *db.Queries) error {
		var err error
		if d.tags, err = fillerTagsFor(ctx, q, roomID, opts.Season); err != nil {
			return err
		}
		cycle, err := q.GetRoomCycle(ctx, roomID)
		if err != nil {
			return err
		}
		if err := q.ReleaseCarried(ctx, db.ReleaseCarriedParams{RoomID: roomID, Cycle: cycle}); err != nil {
			return err
		}
		id, found, err := d.choose(ctx, q, cycle)
		if err == nil && !found {
			if err = d.fill(ctx, q, cycle); err == nil {
				id, found, err = d.choose(ctx, q, cycle)
			}
		}
		if err == nil && !found && !narrowed {
			id, found, err = d.roll(ctx, tx, q, cycle)
		}
		if err != nil || !found {
			return err
		}
		t, err = track(ctx, q, id)
		ok = err == nil
		return err
	})
	return t, ok, err
}

type drawer struct {
	roomID  int64
	opts    DrawOpts
	exclude string
	now     time.Time
	sources string
	skip    string
	tags    fillerTags
}

// fillerTags are the JSON tag lists that decide which tracks may be filler.
type fillerTags struct{ season, only, never string }

func fillerTagsFor(ctx context.Context, q *db.Queries, roomID int64, s Season) (fillerTags, error) {
	f, err := tagFilter(ctx, q, roomID)
	if len(s.Filter.Only) > 0 {
		f.Only = s.Filter.Only
	}
	return fillerTags{
		season: jsonList(slices.Concat(s.Tags, s.Filter.Only)), only: jsonList(f.Only), never: jsonList(slices.Concat(f.Never, s.Filter.Never)),
	}, err
}

func (d drawer) fill(ctx context.Context, q *db.Queries, cycle int64) error {
	return q.FillBag(ctx, db.FillBagParams{RoomID: d.roomID, Cycle: cycle, Sources: d.sources})
}

// choose tries the active seasonal tracks first when the draw is boosted.
func (d drawer) choose(ctx context.Context, q *db.Queries, cycle int64) (int64, bool, error) {
	if d.opts.Season.Boost && len(d.opts.Season.Tags) > 0 {
		if id, found, err := d.pick(ctx, q, cycle, jsonList(d.opts.Season.Tags)); err != nil || found {
			return id, found, err
		}
	}
	return d.pick(ctx, q, cycle, "[]")
}

// pick draws from cycle, marking tracks the Eligible hook rejects as played.
func (d drawer) pick(ctx context.Context, q *db.Queries, cycle int64, boost string) (int64, bool, error) {
	for {
		id, err := q.DrawFiller(ctx, db.DrawFillerParams{
			RoomID: d.roomID, Cycle: cycle, ExcludeArtist: d.opts.ExcludeArtist, ExcludeTracks: d.exclude, Now: d.now.UnixMilli(),
			Sources: d.sources, SkipSources: d.skip, SeasonTags: d.tags.season, OnlyTags: d.tags.only, NeverTags: d.tags.never,
			BoostTags: boost,
		})
		switch {
		case errors.Is(err, sql.ErrNoRows):
			return 0, false, nil
		case err != nil:
			return 0, false, err
		case d.opts.Eligible == nil || d.opts.Eligible(id, d.now):
			return id, true, nil
		}
		if err := markPlayed(ctx, q, d.roomID, id, d.now); err != nil {
			return 0, false, err
		}
	}
}

// roll starts the next cycle once the current one is used up, undoing it when nothing in the new cycle is eligible.
func (d drawer) roll(ctx context.Context, tx *sql.Tx, q *db.Queries, cycle int64) (int64, bool, error) {
	undrawn, err := q.CountUndrawn(ctx, db.CountUndrawnParams{
		RoomID: d.roomID, Cycle: cycle, Now: d.now.UnixMilli(), Sources: d.sources, SkipSources: d.skip, SeasonTags: d.tags.season,
		OnlyTags: d.tags.only, NeverTags: d.tags.never,
	})
	if err != nil || undrawn > 0 {
		return 0, false, err
	}
	if live, err := q.CountBag(ctx, db.CountBagParams{
		RoomID: d.roomID, Cycle: cycle, Now: d.now.UnixMilli(), Sources: d.sources, SkipSources: d.skip, SeasonTags: d.tags.season,
		OnlyTags: d.tags.only, NeverTags: d.tags.never,
	}); err != nil || live == 0 {
		return 0, false, err
	}
	if _, err := tx.ExecContext(ctx, "SAVEPOINT roll"); err != nil {
		return 0, false, err
	}
	next := cycle + 1
	err = q.SetRoomCycle(ctx, db.SetRoomCycleParams{Cycle: next, ID: d.roomID})
	if err == nil {
		err = d.fill(ctx, q, next)
	}
	var (
		id    int64
		found bool
	)
	if err == nil {
		id, found, err = d.choose(ctx, q, next)
	}
	if err != nil {
		return 0, false, err
	}
	if !found {
		if _, err := tx.ExecContext(ctx, "ROLLBACK TO roll"); err != nil {
			return 0, false, err
		}
	}
	_, err = tx.ExecContext(ctx, "RELEASE roll")
	return id, found && err == nil, err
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
			ID: r.ID, Source: r.Source, SourceRef: canonicalRef(r.Source, r.SourceRef), ISRC: r.Isrc.String, Title: r.Title,
			ArtistID: r.ArtistID.Int64, Artist: r.ArtistName.String, Album: r.AlbumTitle.String,
			Duration: time.Duration(r.DurationMs) * time.Millisecond, Link: store.SourceLink(r.Source, r.SourceRef),
			ArtID: store.TrackArtID(r.Source, r.ArtRef, r.AlbumID, r.AlbumArtPath), ArtRev: store.TrackArtRev(r.Source, r.AlbumArtRev),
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
		if err := s.admit(ctx, q, roomID, c.Admitted, now); err != nil {
			return err
		}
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
				DedicatedTo: sql.NullString{String: e.DedicatedTo, Valid: e.DedicatedTo != ""},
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
		for _, ch := range c.Charges {
			if err := insertCharge(ctx, q, roomID, ch); err != nil {
				return err
			}
		}
		if err := saveBans(ctx, q, roomID, c, now); err != nil {
			return err
		}
		return appendEvents(ctx, q, roomID, c, ids, now)
	})
	if err != nil {
		return err
	}
	for i, e := range c.Order {
		e.ID = ids[i]
	}
	return nil
}

// appendEvents logs c's play events; entries inserted by this commit take their new ids from ids.
func appendEvents(ctx context.Context, q *db.Queries, roomID int64, c Change, ids []int64, now time.Time) error {
	for _, ev := range c.Events {
		track, entry := ev.TrackID, int64(0)
		if ev.Entry != nil {
			track, entry = ev.Entry.Track.ID, ev.Entry.ID
			if i := slices.Index(c.Order, ev.Entry); entry == 0 && i >= 0 {
				entry = ids[i]
			}
		}
		var data sql.NullString
		if len(ev.Data) > 0 {
			b, err := json.Marshal(ev.Data)
			if err != nil {
				return err
			}
			data = sql.NullString{String: string(b), Valid: true}
		}
		if _, err := q.AppendPlayEvent(ctx, db.AppendPlayEventParams{
			RoomID:        roomID,
			TrackID:       sql.NullInt64{Int64: track, Valid: track != 0},
			UserID:        sql.NullString{String: ev.UserID, Valid: ev.UserID != ""},
			SubjectUserID: sql.NullString{String: ev.Subject, Valid: ev.Subject != ""},
			EntryID:       sql.NullInt64{Int64: entry, Valid: entry != 0},
			Kind:          string(ev.Kind),
			At:            now.UnixMilli(),
			Data:          data,
		}); err != nil {
			return err
		}
	}
	return nil
}

// admit makes pending tracks visible, adding autoplay ones to the room's current cycle so their playback counts.
func (s *SQLStore) admit(ctx context.Context, q *db.Queries, roomID int64, admitted []Admission, now time.Time) error {
	cycle := int64(-1)
	for _, a := range admitted {
		if err := q.AdmitTrack(ctx, db.AdmitTrackParams{
			AddedBy: sql.NullString{String: a.By, Valid: a.By != ""}, Autoplay: boolInt(a.Autoplay), Now: now.UnixMilli(), ID: a.TrackID,
		}); err != nil {
			return err
		}
		if !a.Autoplay {
			continue
		}
		if cycle < 0 {
			var err error
			if cycle, err = q.GetRoomCycle(ctx, roomID); err != nil {
				return err
			}
		}
		if err := q.AddToBag(ctx, db.AddToBagParams{RoomID: roomID, TrackID: a.TrackID, Cycle: cycle}); err != nil {
			return err
		}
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
		DedicatedTo: sql.NullString{String: e.DedicatedTo, Valid: e.DedicatedTo != ""},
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
		if err := q.FillBag(ctx, db.FillBagParams{RoomID: roomID, Cycle: cycle, Sources: s.sources()}); err != nil {
			return err
		}
		gone, err = q.ListGoneQueueEntries(ctx, db.ListGoneQueueEntriesParams{RoomID: roomID, Sources: s.sources()})
		return err
	})
	return gone, err
}

func saveBans(ctx context.Context, q *db.Queries, roomID int64, c Change, now time.Time) error {
	for _, t := range c.Unbans {
		var err error
		if t.UserID != "" {
			_, err = q.DeleteUserBan(ctx, db.DeleteUserBanParams{RoomID: roomID, UserID: sql.NullString{String: t.UserID, Valid: true}})
		} else {
			_, err = q.DeleteTrackBan(ctx, db.DeleteTrackBanParams{RoomID: roomID, TrackID: sql.NullInt64{Int64: t.TrackID, Valid: true}})
		}
		if err != nil {
			return err
		}
	}
	for _, b := range c.Bans {
		until := sql.NullInt64{Int64: b.Until.UnixMilli(), Valid: !b.Until.IsZero()}
		var err error
		if b.Target.UserID != "" {
			err = q.UpsertUserBan(ctx, db.UpsertUserBanParams{
				RoomID: roomID, UserID: sql.NullString{String: b.Target.UserID, Valid: true}, Until: until, ByUserID: b.By, CreatedAt: now.UnixMilli(),
			})
		} else {
			err = q.UpsertTrackBan(ctx, db.UpsertTrackBanParams{
				RoomID: roomID, TrackID: sql.NullInt64{Int64: b.Target.TrackID, Valid: true}, Until: until, ByUserID: b.By, CreatedAt: now.UnixMilli(),
			})
		}
		if err != nil {
			return err
		}
	}
	return nil
}

// Bans implements Store.
func (s *SQLStore) Bans(ctx context.Context, roomID int64) ([]Ban, error) {
	rows, err := s.st.ListBans(ctx, roomID)
	if err != nil {
		return nil, err
	}
	out := make([]Ban, len(rows))
	for i, r := range rows {
		out[i] = Ban{
			Target:      BanTarget{UserID: r.UserID.String, TrackID: r.TrackID.Int64},
			TrackSource: r.TrackSource.String, TrackRef: canonicalRef(r.TrackSource.String, r.TrackSourceRef.String), By: r.ByUserID,
		}
		if r.Until.Valid {
			out[i].Until = time.UnixMilli(r.Until.Int64)
		}
	}
	return out, nil
}

// Volume implements Store.
func (s *SQLStore) Volume(ctx context.Context, roomID int64) (int, error) {
	v, err := s.st.GetRoomVolume(ctx, roomID)
	return int(v), err
}

// SetVolume implements Store.
func (s *SQLStore) SetVolume(ctx context.Context, roomID int64, volume int) error {
	return s.st.SetRoomVolume(ctx, db.SetRoomVolumeParams{Volume: int64(volume), ID: roomID})
}

// ClearDedication implements Store.
func (s *SQLStore) ClearDedication(ctx context.Context, roomID, entryID int64) (bool, error) {
	n, err := s.st.ClearDedication(ctx, db.ClearDedicationParams{RoomID: roomID, ID: entryID})
	return n > 0, err
}

func boolInt(b bool) int64 {
	if b {
		return 1
	}
	return 0
}
