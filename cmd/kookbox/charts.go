package main

import (
	"context"
	"database/sql"
	"errors"
	"log/slog"
	"time"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/gateway"
	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type chartStore interface {
	GetRoomBySlug(ctx context.Context, slug string) (db.Room, error)
	Chart(ctx context.Context, roomID int64, chartID, parentID string, loc *time.Location) (store.Chart, string, []store.ChartEntry, error)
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

// room resolves the joined room, refusing callers who can't join it.
func (c *charter) room(ctx context.Context, p auth.Principal, slug string) (db.Room, *kookboxv1.Error) {
	if slug == "" {
		return db.Room{}, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "join a room to see charts")
	}
	room, err := c.st.GetRoomBySlug(ctx, slug)
	if errors.Is(err, sql.ErrNoRows) {
		return room, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown room")
	}
	if err != nil {
		c.log.Error("chart room lookup failed", "room", slug, "err", err)
		return room, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "")
	}
	if c.access != nil && !c.access.ForRoom(room.ID).Allows(p.UserID, rules.Join) {
		return room, searchErr(kookboxv1.ErrorCode_ERROR_CODE_DENIED, "you aren't in this room")
	}
	return room, nil
}

// ListCharts lists every chart; drill-down charts are opened from an entry of a chart that names them.
func (c *charter) ListCharts(ctx context.Context, p auth.Principal, slug string, _ *kookboxv1.ListCharts) (*kookboxv1.ListChartsResult, *kookboxv1.Error) {
	if _, e := c.room(ctx, p, slug); e != nil {
		return nil, e
	}
	out := &kookboxv1.ListChartsResult{}
	for _, ch := range store.Charts() {
		out.Charts = append(out.Charts, chartInfo(ch))
	}
	return out, nil
}

// GetChart ranks the joined room's play log, with days counted in the room's time zone.
func (c *charter) GetChart(ctx context.Context, p auth.Principal, slug string, q *kookboxv1.GetChart) (*kookboxv1.GetChartResult, *kookboxv1.Error) {
	room, e := c.room(ctx, p, slug)
	if e != nil {
		return nil, e
	}
	ch, title, entries, err := c.st.Chart(ctx, room.ID, q.GetChartId(), q.GetParentId(), c.zone(room.TimeZone))
	switch {
	case errors.Is(err, store.ErrNoChart):
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown chart")
	case errors.Is(err, store.ErrBadParent):
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INVALID, "unknown chart parent")
	case err != nil:
		c.log.Error("chart failed", "chart", q.GetChartId(), "err", err)
		return nil, searchErr(kookboxv1.ErrorCode_ERROR_CODE_INTERNAL, "")
	}
	out := &kookboxv1.GetChartResult{Chart: chartInfo(ch), Title: title, Entries: make([]*kookboxv1.ChartEntry, 0, len(entries))}
	for _, en := range entries {
		pe := &kookboxv1.ChartEntry{Rank: uint32(en.Rank), Id: en.ID, Name: en.Name, Detail: en.Detail, Caption: en.Caption, Value: en.Value}
		if ch.Entity == store.EntityTrack {
			pe.Track = &kookboxv1.TrackRef{Source: en.Source, Id: en.Ref}
		}
		out.Entries = append(out.Entries, pe)
	}
	return out, nil
}

func (c *charter) zone(name string) *time.Location {
	if name == "" {
		return time.Local
	}
	loc, err := time.LoadLocation(name)
	if err != nil {
		c.log.Error("room time zone unavailable; using the server's", "zone", name, "err", err)
		return time.Local
	}
	return loc
}
