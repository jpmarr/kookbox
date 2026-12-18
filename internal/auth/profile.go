package auth

import (
	"context"
	"database/sql"
	"errors"
	"net/http"
	"strings"
	"unicode"
	"unicode/utf8"

	"github.com/jpmarr/kookbox/internal/store/db"
)

const maxDescriptionRunes = 280

// ProfileChange updates the caller's own profile; nil fields are left alone and an empty Avatar clears it.
type ProfileChange struct {
	Name          *string
	Avatar        *string
	Description   *string
	PublicRatings *bool
}

// Profile is a user's public profile.
type Profile struct {
	Name          string  `json:"name"`
	Avatar        *string `json:"avatar"`
	Description   string  `json:"description"`
	PublicRatings bool    `json:"publicRatings"`
}

func validDescription(s string) (string, bool) {
	s = strings.TrimSpace(s)
	if !utf8.ValidString(s) || utf8.RuneCountInString(s) > maxDescriptionRunes {
		return "", false
	}
	for _, r := range s {
		if unicode.IsControl(r) && r != '\n' {
			return "", false
		}
	}
	return s, true
}

// UpdateProfile changes the caller's name, avatar or description.
func (s *Service) UpdateProfile(ctx context.Context, p Principal, ch ProfileChange) (Profile, error) {
	if p.Display != 0 {
		return Profile{}, ErrForbidden
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	u, err := s.st.GetUser(ctx, p.UserID)
	if errors.Is(err, sql.ErrNoRows) {
		return Profile{}, ErrNotFound
	} else if err != nil {
		return Profile{}, err
	}
	name, avatar, desc, public := u.Name, u.Avatar, u.Description, u.PublicRatings == 1
	if ch.Name != nil {
		var ok bool
		if name, ok = validName(*ch.Name); !ok {
			return Profile{}, ErrInvalid
		}
	}
	if ch.Avatar != nil {
		if *ch.Avatar != "" && !validAvatar(*ch.Avatar) {
			return Profile{}, ErrInvalid
		}
		next := *ch.Avatar
		if hash, _, ok := splitPicture(u.Avatar.String); ok {
			next = pictureAvatar(hash, next)
		}
		avatar = nullString(next)
	}
	if ch.Description != nil {
		var ok bool
		if desc, ok = validDescription(*ch.Description); !ok {
			return Profile{}, ErrInvalid
		}
	}
	if ch.PublicRatings != nil {
		public = *ch.PublicRatings
	}
	err = s.st.InTx(ctx, func(q *db.Queries) error {
		if err := q.UpdateProfile(ctx, db.UpdateProfileParams{ID: p.UserID, Name: name, Avatar: avatar, Description: desc}); err != nil {
			return err
		}
		if err := q.SetPublicRatings(ctx, db.SetPublicRatingsParams{ID: p.UserID, PublicRatings: boolInt(public)}); err != nil {
			return err
		}
		return s.audit(ctx, q, "profile_changed", p.UserID, p.UserID, 0, map[string]any{"name": name, "avatar": avatar.String, "publicRatings": public})
	})
	if err != nil {
		return Profile{}, err
	}
	s.access.setUser(p.UserID, name, false)
	s.access.setAvatar(p.UserID, avatar.String)
	s.profileChanged(p.UserID)
	return Profile{Name: name, Avatar: avatarJSON(avatar), Description: desc, PublicRatings: public}, nil
}

// OnProfileChange calls fn after every committed profile change, until cancel is called.
func (s *Service) OnProfileChange(fn func(userID string)) (cancel func()) {
	s.subsMu.Lock()
	defer s.subsMu.Unlock()
	id := s.nextID
	s.nextID++
	s.profileSubs[id] = fn
	return func() {
		s.subsMu.Lock()
		delete(s.profileSubs, id)
		s.subsMu.Unlock()
	}
}

func (s *Service) profileChanged(userID string) {
	s.subsMu.Lock()
	fns := make([]func(string), 0, len(s.profileSubs))
	for _, fn := range s.profileSubs {
		fns = append(fns, fn)
	}
	s.subsMu.Unlock()
	for _, fn := range fns {
		fn(userID)
	}
}

func (s *Service) serveUpdateProfile(w http.ResponseWriter, r *http.Request, p Principal) {
	var body struct {
		Name          *string `json:"name"`
		Avatar        *string `json:"avatar"`
		Description   *string `json:"description"`
		PublicRatings *bool   `json:"publicRatings"`
	}
	if err := decode(w, r, &body); err != nil {
		s.fail(w, err)
		return
	}
	out, err := s.UpdateProfile(r.Context(), p, ProfileChange(body))
	if err != nil {
		s.fail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, out)
}

func boolInt(b bool) int64 {
	if b {
		return 1
	}
	return 0
}
