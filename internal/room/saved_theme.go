package room

import (
	"context"
	"errors"
	"strings"
	"unicode/utf8"

	kookboxv1 "github.com/jpmarr/kookbox/gen/go/kookbox/v1"
	"github.com/jpmarr/kookbox/internal/auth"
	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/theme"
)

const (
	savedThemesDenied = "you can't manage saved themes"
	maxThemeName      = 40
)

// ErrThemeNameTaken is returned when another saved theme has the name.
var ErrThemeNameTaken = errors.New("room: saved theme name taken")

// SavedTheme is a named look shared by every room.
type SavedTheme struct {
	Name, Skin string
	Tokens     []byte
}

type msgMaySaveThemes struct {
	by    string
	reply chan *kookboxv1.Error
}

func (m msgMaySaveThemes) errReply() chan *kookboxv1.Error { return m.reply }

func (r *Room) maySaveThemes(ctx context.Context, p auth.Principal) *kookboxv1.Error {
	if e := r.allowed(p, rules.ManageRoom, savedThemesDenied); e != nil {
		return e
	}
	return r.ask(ctx, msgMaySaveThemes{by: p.UserID, reply: make(chan *kookboxv1.Error, 1)})
}

func themeName(raw string) (string, *kookboxv1.Error) {
	name := strings.TrimSpace(raw)
	if n := utf8.RuneCountInString(name); n == 0 || n > maxThemeName {
		return "", invalidErr("a theme name is 1-40 characters")
	}
	return name, nil
}

func (r *Room) savedThemeFailed(doing string, err error) *kookboxv1.Error {
	r.log.Error(doing, "err", err)
	return rpcError(kookboxv1.ErrorCode_ERROR_CODE_UNAVAILABLE, "saved themes are not available")
}

// ListSavedThemes leaves out themes for unknown skins and drops tokens their skin no longer accepts.
func (r *Room) ListSavedThemes(ctx context.Context, p auth.Principal, _ *kookboxv1.ListSavedThemes) (*kookboxv1.ListSavedThemesResult, *kookboxv1.Error) {
	if e := r.maySaveThemes(ctx, p); e != nil {
		return nil, e
	}
	saved, err := r.cfg.Store.SavedThemes(ctx)
	if err != nil {
		return nil, r.savedThemeFailed("listing saved themes", err)
	}
	out := &kookboxv1.ListSavedThemesResult{}
	for _, t := range saved {
		skin, ok := r.cfg.Themes.Skin(t.Skin)
		if !ok {
			continue
		}
		tokens, _ := skin.Validate(t.Tokens)
		out.Themes = append(out.Themes, &kookboxv1.SavedTheme{Name: t.Name, SkinId: skin.ID, TokensJson: string(theme.MarshalTokens(tokens))})
	}
	return out, nil
}

// SaveTheme creates the named theme or replaces the one with that name.
func (r *Room) SaveTheme(ctx context.Context, p auth.Principal, req *kookboxv1.SaveTheme) (*kookboxv1.SaveThemeResult, *kookboxv1.Error) {
	if e := r.maySaveThemes(ctx, p); e != nil {
		return nil, e
	}
	name, e := themeName(req.GetTheme().GetName())
	if e != nil {
		return nil, e
	}
	skin, tokens, e := r.validTheme(req.GetTheme().GetSkinId(), req.GetTheme().GetTokensJson())
	if e != nil {
		return nil, e
	}
	if err := r.cfg.Store.SaveTheme(ctx, SavedTheme{Name: name, Skin: skin.ID, Tokens: theme.MarshalTokens(tokens)}); err != nil {
		return nil, r.savedThemeFailed("saving a named theme", err)
	}
	return &kookboxv1.SaveThemeResult{}, nil
}

// RenameSavedTheme fails with CONFLICT when another theme has the new name.
func (r *Room) RenameSavedTheme(ctx context.Context, p auth.Principal, req *kookboxv1.RenameSavedTheme) (*kookboxv1.RenameSavedThemeResult, *kookboxv1.Error) {
	if e := r.maySaveThemes(ctx, p); e != nil {
		return nil, e
	}
	to, e := themeName(req.GetTo())
	if e != nil {
		return nil, e
	}
	found, err := r.cfg.Store.RenameSavedTheme(ctx, req.GetFrom(), to)
	switch {
	case errors.Is(err, ErrThemeNameTaken):
		return nil, rpcError(kookboxv1.ErrorCode_ERROR_CODE_CONFLICT, "there is already a theme called "+to)
	case err != nil:
		return nil, r.savedThemeFailed("renaming a saved theme", err)
	case !found:
		return nil, invalidErr("there is no saved theme called " + req.GetFrom())
	}
	return &kookboxv1.RenameSavedThemeResult{}, nil
}

// DeleteSavedTheme succeeds when the theme is already gone.
func (r *Room) DeleteSavedTheme(ctx context.Context, p auth.Principal, req *kookboxv1.DeleteSavedTheme) (*kookboxv1.DeleteSavedThemeResult, *kookboxv1.Error) {
	if e := r.maySaveThemes(ctx, p); e != nil {
		return nil, e
	}
	if err := r.cfg.Store.DeleteSavedTheme(ctx, req.GetName()); err != nil {
		return nil, r.savedThemeFailed("deleting a saved theme", err)
	}
	return &kookboxv1.DeleteSavedThemeResult{}, nil
}
