package main

import (
	"context"
	"database/sql"
	"errors"
	"log/slog"
	"strconv"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/library"
	"github.com/jpmarr/kookbox/internal/room"
	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/source"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type chartStore interface {
	GetRoomBySlug(ctx context.Context, slug string) (db.Room, error)
	Chart(ctx context.Context, roomID int64, chartID, parentID string, loc *time.Location) (store.Chart, string, []store.ChartEntry, error)
	GetTrackIDBySourceRef(ctx context.Context, arg db.GetTrackIDBySourceRefParams) (int64, error)
	GetTrack(ctx context.Context, id int64) (db.Track, error)
	TrackStats(ctx context.Context, roomID, trackID int64) (store.Stats, error)
	AlbumStats(ctx context.Context, roomID, albumID int64) (store.Stats, error)
	ArtistStats(ctx context.Context, roomID, artistID int64) (store.Stats, error)
	UserStats(ctx context.Context, roomID int64, userID string) (store.Stats, error)
}

type charter struct {
	st     chartStore
	access *auth.Access
	log    *slog.Logger
}

var _ gateway.Charter = (*charter)(nil)

var chartEntities = map[store.Entity]kookboxv1.ChartEntity{
	store.EntityTrack:  kookboxv1.ChartEntity_CHART_ENTITY_TRACK,
	store.EntityUser:   kookboxv1.ChartEntity_CHART_ENTITY_USER,
	store.EntityAlbum:  kookboxv1.ChartEntity_CHART_ENTITY_ALBUM,
	store.EntityArtist: kookboxv1.ChartEntity_CHART_ENTITY_ARTIST,
}

func chartInfo(c store.Chart) *kookboxv1.ChartInfo {
	return &kookboxv1.ChartInfo{Id: c.ID, Name: c.Name, Entity: chartEntities[c.Entity], Parent: chartEntities[c.Parent], DrillTo: c.DrillTo}
}

func (c *charter) joined(ctx context.Context, p auth.Principal, slug string) (db.Room, *kookboxv1.Error) {
	if slug == "" {
		return db.Room{}, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "join a room first")
	}
	r, err := c.st.GetRoomBySlug(ctx, slug)
	if errors.Is(err, sql.ErrNoRows) {
		return r, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown room")
	}
	if err != nil {
		c.log.Error("chart room lookup failed", "room", slug, "err", err)
		return r, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "")
	}
	if c.access != nil && !c.access.ForRoom(r.ID).Allows(p.UserID, rules.Join) {
		return r, searchErr(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "you aren't in this room")
	}
	return r, nil
}

// ListCharts lists every chart.
func (c *charter) ListCharts(ctx context.Context, p auth.Principal, slug string, _ *kookboxv1.ListCharts) (*kookboxv1.ListChartsResult, *kookboxv1.Error) {
	if _, e := c.joined(ctx, p, slug); e != nil {
		return nil, e
	}
	out := &kookboxv1.ListChartsResult{}
	for _, ch := range store.Charts() {
		out.Charts = append(out.Charts, chartInfo(ch))
	}
	return out, nil
}

// GetChart ranks the joined room's play log.
func (c *charter) GetChart(ctx context.Context, p auth.Principal, slug string, q *kookboxv1.GetChart) (*kookboxv1.GetChartResult, *kookboxv1.Error) {
	r, e := c.joined(ctx, p, slug)
	if e != nil {
		return nil, e
	}
	parent := q.GetParentId()
	if ref := q.GetParentTrack(); ref != nil {
		if !takesTrackParent(q.GetChartId()) {
			return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown chart parent")
		}
		if parent, e = c.trackParent(ctx, ref); e != nil {
			return nil, e
		}
	}
	ch, title, entries, err := c.st.Chart(ctx, r.ID, q.GetChartId(), parent, room.Zone(r.TimeZone, c.log))
	switch {
	case errors.Is(err, store.ErrNoChart):
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown chart")
	case errors.Is(err, store.ErrBadParent):
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown chart parent")
	case err != nil:
		c.log.Error("chart failed", "chart", q.GetChartId(), "err", err)
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "")
	}
	out := &kookboxv1.GetChartResult{Chart: chartInfo(ch), Title: validUTF8(title), Entries: make([]*kookboxv1.ChartEntry, 0, len(entries))}
	if ch.Parent == store.EntityUser {
		out.ParentAvatar = c.access.Avatar(parent)
	}
	for _, en := range entries {
		pe := &kookboxv1.ChartEntry{Rank: uint32(en.Rank), Id: validUTF8(en.ID), Name: validUTF8(en.Name), Detail: validUTF8(en.Detail),
			Caption: validUTF8(en.Caption), Value: en.Value}
		if ch.Entity == store.EntityUser {
			pe.Avatar = c.access.Avatar(en.ID)
		}
		if ch.Entity == store.EntityTrack {
			pe.Track = &kookboxv1.TrackRef{Source: en.Source, Id: validUTF8(en.Ref)}
			pe.TrackInfo = &kookboxv1.Track{Ref: pe.Track, Title: pe.Name, Artist: validUTF8(en.Artist), Album: validUTF8(en.Album),
				ArtUrl: (&source.ArtRef{Source: en.Source, ID: en.ArtID, Rev: en.ArtRev}).Path(), Link: en.Link}
		}
		out.Entries = append(out.Entries, pe)
	}
	return out, nil
}

func takesTrackParent(chartID string) bool {
	for _, ch := range store.Charts() {
		if ch.ID == chartID {
			return ch.Parent == store.EntityTrack
		}
	}
	return false
}

func (c *charter) trackID(ctx context.Context, ref *kookboxv1.TrackRef) (int64, error) {
	if ref.GetSource() != library.Source {
		return c.st.GetTrackIDBySourceRef(ctx, db.GetTrackIDBySourceRefParams{Source: ref.GetSource(), SourceRef: ref.GetId()})
	}
	id, err := strconv.ParseInt(ref.GetId(), 10, 64)
	if err != nil {
		return 0, sql.ErrNoRows
	}
	t, err := c.st.GetTrack(ctx, id)
	if err == nil && t.Source != library.Source {
		return 0, sql.ErrNoRows
	}
	return id, err
}

func (c *charter) trackParent(ctx context.Context, ref *kookboxv1.TrackRef) (string, *kookboxv1.Error) {
	id, err := c.trackID(ctx, ref)
	switch {
	case errors.Is(err, sql.ErrNoRows):
		return "", searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown chart parent")
	case err != nil:
		c.log.Error("chart parent lookup failed", "err", err)
		return "", searchErr(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "")
	}
	return strconv.FormatInt(id, 10), nil
}

// GetStats counts what happened in the joined room to a track, album, artist or user's requests.
func (c *charter) GetStats(ctx context.Context, p auth.Principal, slug string, q *kookboxv1.GetStats) (*kookboxv1.GetStatsResult, *kookboxv1.Error) {
	r, e := c.joined(ctx, p, slug)
	if e != nil {
		return nil, e
	}
	var (
		st  store.Stats
		err error
	)
	switch t := q.GetTarget().(type) {
	case *kookboxv1.GetStats_Track:
		if _, ok := trackTarget(t.Track); !ok {
			return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown track")
		}
		var id int64
		id, err = c.trackID(ctx, t.Track)
		switch {
		case errors.Is(err, sql.ErrNoRows) && t.Track.GetSource() == library.Source:
			return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown track")
		case errors.Is(err, sql.ErrNoRows):
			return &kookboxv1.GetStatsResult{}, nil
		case err == nil:
			st, err = c.st.TrackStats(ctx, r.ID, id)
		}
	case *kookboxv1.GetStats_Node:
		id, perr := strconv.ParseInt(t.Node.GetId(), 10, 64)
		switch kind := t.Node.GetKind(); {
		case perr != nil || id <= 0:
			return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown library node")
		case kind == kookboxv1.BrowseKind_BROWSE_KIND_ALBUM:
			st, err = c.st.AlbumStats(ctx, r.ID, id)
		case kind == kookboxv1.BrowseKind_BROWSE_KIND_ARTIST:
			st, err = c.st.ArtistStats(ctx, r.ID, id)
		default:
			return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown library node")
		}
	case *kookboxv1.GetStats_UserId:
		if t.UserId == "" {
			return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown user")
		}
		st, err = c.st.UserStats(ctx, r.ID, t.UserId)
	default:
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "nothing to count")
	}
	if err != nil {
		c.log.Error("stats failed", "err", err)
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "")
	}
	return &kookboxv1.GetStatsResult{Played: uint32(st.Played), Requested: uint32(st.Requested), Skipped: uint32(st.Skipped),
		VotedOff: uint32(st.VotedOff)}, nil
}
