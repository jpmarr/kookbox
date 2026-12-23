package room

import (
	"context"
	"time"

	"google.golang.org/protobuf/proto"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/theme"
)

const themeDenied = "you can't change this room's theme"

type msgSetTheme struct {
	ctx    context.Context
	by     string
	skin   *theme.Schema
	tokens theme.Tokens
	reply  chan *kookboxv1.Error
}

func (m msgSetTheme) errReply() chan *kookboxv1.Error { return m.reply }

type roomTheme struct {
	skin   *theme.Schema
	tokens theme.Tokens
	events []theme.Event
	out    *kookboxv1.ResolvedTheme
}

func (t *roomTheme) resolve() {
	t.out = theme.Resolve(t.skin, t.tokens, t.events)
	t.out.RoomTokensJson = string(theme.MarshalTokens(t.tokens))
}

// UpdateRoomTheme replaces the room's skin and token overrides; any invalid token rejects the whole update.
func (r *Room) UpdateRoomTheme(ctx context.Context, p auth.Principal, req *kookboxv1.UpdateRoomTheme) (*kookboxv1.UpdateRoomThemeResult, *kookboxv1.Error) {
	if e := r.allowed(p, rules.ManageRoom, themeDenied); e != nil {
		return nil, e
	}
	skin, tokens, e := r.validTheme(req.GetSkinId(), req.GetTokensJson())
	if e != nil {
		return nil, e
	}
	m := msgSetTheme{ctx: ctx, by: p.UserID, skin: skin, tokens: tokens, reply: make(chan *kookboxv1.Error, 1)}
	if e := r.ask(ctx, m); e != nil {
		return nil, e
	}
	return &kookboxv1.UpdateRoomThemeResult{}, nil
}

func (r *Room) validTheme(id, tokensJSON string) (*theme.Schema, theme.Tokens, *kookboxv1.Error) {
	if id == "" {
		id = theme.DefaultSkin
	}
	skin, ok := r.cfg.Themes.Skin(id)
	if !ok {
		return nil, nil, invalidErr("unknown skin " + id)
	}
	tokens, errs := skin.Validate([]byte(tokensJSON))
	if len(errs) > 0 {
		return nil, nil, invalidErr(theme.Errors(errs))
	}
	return skin, tokens, nil
}

func (r *Room) setTheme(m msgSetTheme) *kookboxv1.Error {
	if m.ctx.Err() != nil {
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
	}
	if e := r.still(m.by, rules.ManageRoom, themeDenied); e != nil {
		return e
	}
	follow := r.packFollow(m.skin)
	stored := replaced(r.ov.stored, follow)
	if e := r.unreadable(m.skin, m.tokens, r.compile(m.skin, stored, false)); e != nil {
		return e
	}
	if err := r.cfg.Store.SetTheme(m.ctx, r.cfg.ID, m.skin.ID, theme.MarshalTokens(m.tokens), m.by, time.Now(), follow); err != nil {
		r.log.Error("saving the theme", "err", err)
		return rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "room did not answer")
	}
	r.theme.skin, r.theme.tokens = m.skin, m.tokens
	r.ov.stored = stored
	return nil
}

func (r *Room) publishTheme() {
	prev := r.theme.out
	r.theme.resolve()
	if proto.Equal(prev, r.theme.out) {
		return
	}
	t := r.theme.out
	r.publish(func(ev *kookboxv1.Event) {
		ev.Body = &kookboxv1.Event_ThemeChanged{ThemeChanged: &kookboxv1.ThemeChanged{Theme: t}}
	})
}

// loadTheme is lenient: an unknown skin falls back to the default and invalid tokens are dropped.
func (r *Room) loadTheme(ctx context.Context) error {
	id, raw, ok, err := r.cfg.Store.Theme(ctx, r.cfg.ID)
	if err != nil {
		return err
	}
	skin := r.cfg.Themes.Default()
	if ok {
		if s, found := r.cfg.Themes.Skin(id); found {
			skin = s
		} else {
			r.log.Warn("stored theme names an unknown skin; using the default", "skin", id)
		}
	}
	tokens, errs := skin.Validate(raw)
	if len(errs) > 0 {
		r.log.Warn("dropped invalid stored theme tokens", "skin", skin.ID, "errors", theme.Errors(errs))
	}
	r.theme.skin, r.theme.tokens = skin, tokens
	r.theme.resolve()
	return nil
}
