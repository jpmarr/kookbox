package auth

import (
	"bytes"
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"encoding/json"
	"errors"
	"image"
	_ "image/gif" // decoder registration
	"image/jpeg"
	"image/png"
	"net/http"
	"time"

	"golang.org/x/image/draw"
	_ "golang.org/x/image/webp" // decoder registration

	"github.com/jpmarr/kookbox/internal/store/db"
)

const (
	maxPictureBytes  = 10 << 20
	maxPictureSide   = 4096
	maxPicturePixels = 16_000_000
	pictureSize      = 256
)

var pictureTypes = map[string]bool{"image/jpeg": true, "image/png": true, "image/gif": true, "image/webp": true}

func processPicture(data []byte) ([]byte, string, error) {
	if len(data) == 0 || len(data) > maxPictureBytes || !pictureTypes[http.DetectContentType(data)] {
		return nil, "", ErrInvalid
	}
	cfg, _, err := image.DecodeConfig(bytes.NewReader(data))
	if err != nil || cfg.Width < 1 || cfg.Height < 1 || cfg.Width > maxPictureSide || cfg.Height > maxPictureSide ||
		cfg.Width*cfg.Height > maxPicturePixels {
		return nil, "", ErrInvalid
	}
	src, _, err := image.Decode(bytes.NewReader(data))
	if err != nil {
		return nil, "", ErrInvalid
	}
	b := src.Bounds()
	side := min(b.Dx(), b.Dy())
	crop := image.Rect(0, 0, side, side).Add(b.Min).Add(image.Pt((b.Dx()-side)/2, (b.Dy()-side)/2))
	dst := image.NewRGBA(image.Rect(0, 0, pictureSize, pictureSize))
	draw.CatmullRom.Scale(dst, dst.Bounds(), src, crop, draw.Src, nil)
	var out bytes.Buffer
	if dst.Opaque() {
		err = jpeg.Encode(&out, dst, &jpeg.Options{Quality: 85})
		return out.Bytes(), "image/jpeg", err
	}
	err = png.Encode(&out, dst)
	return out.Bytes(), "image/png", err
}

// SetPicture makes an uploaded image the caller's avatar; their icon stays as its fallback.
func (s *Service) SetPicture(ctx context.Context, p Principal, data []byte) (string, error) {
	if p.Display != 0 {
		return "", ErrForbidden
	}
	select {
	case s.pictureSlot <- struct{}{}:
		defer func() { <-s.pictureSlot }()
	case <-ctx.Done():
		return "", ctx.Err()
	}
	img, mime, err := processPicture(data)
	if err != nil {
		return "", err
	}
	sum := sha256.Sum256(img)
	hash := hex.EncodeToString(sum[:8])
	s.mu.Lock()
	defer s.mu.Unlock()
	u, err := s.st.GetUser(ctx, p.UserID)
	if errors.Is(err, sql.ErrNoRows) {
		return "", ErrNotFound
	} else if err != nil {
		return "", err
	}
	avatar := pictureAvatar(hash, iconAvatar(u.Avatar.String))
	err = s.st.InTx(ctx, func(q *db.Queries) error {
		if err := q.UpsertUserPicture(ctx, db.UpsertUserPictureParams{UserID: p.UserID, Hash: hash, Mime: mime, Data: img, UpdatedAt: s.now().UnixMilli()}); err != nil {
			return err
		}
		if err := q.SetUserAvatar(ctx, db.SetUserAvatarParams{ID: p.UserID, Avatar: nullString(avatar)}); err != nil {
			return err
		}
		return s.audit(ctx, q, "picture_changed", p.UserID, p.UserID, 0, map[string]any{"hash": hash})
	})
	if err != nil {
		return "", err
	}
	s.avatarChanged(p.UserID, avatar)
	return avatar, nil
}

// RemovePicture drops a user's picture, leaving their icon. Others need ManageMembers in roomID and must outrank them.
func (s *Service) RemovePicture(ctx context.Context, actor Principal, roomID int64, userID string) (string, error) {
	if actor.Display != 0 {
		return "", ErrForbidden
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if userID != actor.UserID {
		if err := s.manage(ctx, actor, roomID, userID); err != nil {
			return "", err
		}
		if _, err := s.st.GetMembership(ctx, db.GetMembershipParams{RoomID: roomID, UserID: userID}); errors.Is(err, sql.ErrNoRows) {
			return "", ErrNotFound
		} else if err != nil {
			return "", err
		}
	}
	u, err := s.st.GetUser(ctx, userID)
	if errors.Is(err, sql.ErrNoRows) {
		return "", ErrNotFound
	} else if err != nil {
		return "", err
	}
	if _, _, ok := splitPicture(u.Avatar.String); !ok {
		return "", ErrNotFound
	}
	avatar := iconAvatar(u.Avatar.String)
	err = s.st.InTx(ctx, func(q *db.Queries) error {
		if _, err := q.DeleteUserPicture(ctx, userID); err != nil {
			return err
		}
		if err := q.SetUserAvatar(ctx, db.SetUserAvatarParams{ID: userID, Avatar: nullString(avatar)}); err != nil {
			return err
		}
		return s.audit(ctx, q, "picture_removed", actor.UserID, userID, roomID, nil)
	})
	if err != nil {
		return "", err
	}
	s.avatarChanged(userID, avatar)
	return avatar, nil
}

func (s *Service) avatarChanged(userID, avatar string) {
	s.access.setAvatar(userID, avatar)
	s.profileChanged(userID)
}

// PictureHandler serves pictures by content hash, revalidated so access is rechecked.
func (s *Service) PictureHandler() http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		hash := r.PathValue("hash")
		if len(hash) != 16 {
			http.NotFound(w, r)
			return
		}
		row, err := s.st.GetPictureByHash(r.Context(), hash)
		if errors.Is(err, sql.ErrNoRows) {
			http.NotFound(w, r)
			return
		} else if err != nil {
			s.fail(w, err)
			return
		}
		h := w.Header()
		h.Set("Content-Type", row.Mime)
		h.Set("Cache-Control", "private, no-cache")
		h.Set("ETag", `"`+hash+`"`)
		h.Set("X-Content-Type-Options", "nosniff")
		h.Set("Cross-Origin-Resource-Policy", "same-origin")
		http.ServeContent(w, r, "", time.Time{}, bytes.NewReader(row.Data))
	})
}

func (s *Service) serveSetPicture(w http.ResponseWriter, r *http.Request, p Principal) {
	var body struct {
		Data []byte `json:"data"`
	}
	r.Body = http.MaxBytesReader(w, r.Body, maxPictureBytes*4/3+1024)
	if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
		s.fail(w, ErrInvalid)
		return
	}
	s.writeAvatar(w)(s.SetPicture(r.Context(), p, body.Data))
}

func (s *Service) serveRemoveMyPicture(w http.ResponseWriter, r *http.Request, p Principal) {
	s.writeAvatar(w)(s.RemovePicture(r.Context(), p, 0, p.UserID))
}

func (s *Service) serveRemoveMemberPicture(w http.ResponseWriter, r *http.Request, p Principal, room int64) {
	s.writeAvatar(w)(s.RemovePicture(r.Context(), p, room, r.PathValue("user")))
}

func (s *Service) writeAvatar(w http.ResponseWriter) func(string, error) {
	return func(avatar string, err error) {
		if err != nil {
			s.fail(w, err)
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"avatar": avatar})
	}
}
