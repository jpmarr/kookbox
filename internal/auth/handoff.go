package auth

import (
	"context"
	"database/sql"
	"errors"
	"time"

	"github.com/jpmarr/kookbox/internal/store/db"
)

// Handoff is a one-time link that signs another device in as the same user.
type Handoff struct {
	URL       string    `json:"url"`
	ExpiresAt time.Time `json:"expiresAt"`
	ServerNow time.Time `json:"serverNow"`
}

// HandoffPreview names the user a live handoff signs in as.
type HandoffPreview struct {
	UserID string  `json:"userId"`
	Name   string  `json:"name"`
	Avatar *string `json:"avatar"`
}

// CreateHandoff issues a handoff from the actor's device, retiring its earlier unused one.
// Display, dev and dev_name sessions may not hand off.
func (s *Service) CreateHandoff(ctx context.Context, actor Principal) (Handoff, error) {
	if actor.Display != 0 || actor.DeviceID == "" {
		return Handoff{}, ErrForbidden
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	d, err := s.st.GetDevice(ctx, actor.DeviceID)
	if err != nil {
		return Handoff{}, err
	}
	if d.Dev == 1 || d.DisplayRoomID.Valid || d.UserID != actor.UserID {
		return Handoff{}, ErrForbidden
	}
	raw, hash := newToken()
	now := s.now()
	h := Handoff{URL: s.absURL("/handoff#t=" + raw), ExpiresAt: now.Add(handoffTTL).Truncate(time.Millisecond), ServerNow: now.Truncate(time.Millisecond)}
	err = s.st.InTx(ctx, func(q *db.Queries) error {
		if err := q.RetireDeviceHandoffs(ctx, db.RetireDeviceHandoffsParams{Now: s.nowNull(), DeviceID: d.ID}); err != nil {
			return err
		}
		id := newID("h_")
		if err := q.InsertHandoff(ctx, db.InsertHandoffParams{
			ID: id, TokenHash: hash, UserID: actor.UserID, DeviceID: d.ID, CreatedAt: now.UnixMilli(), ExpiresAt: h.ExpiresAt.UnixMilli(),
		}); err != nil {
			return err
		}
		return s.audit(ctx, q, "handoff_created", actor.UserID, "", 0, map[string]any{"handoff": id, "device": d.ID})
	})
	if err != nil {
		return Handoff{}, err
	}
	return h, nil
}

// PreviewHandoff returns who a live handoff signs in as, without using it.
func (s *Service) PreviewHandoff(ctx context.Context, raw string) (HandoffPreview, error) {
	hash, ok := hashToken(raw)
	if !ok {
		return HandoffPreview{}, ErrInviteInvalid
	}
	row, err := s.st.LiveHandoff(ctx, db.LiveHandoffParams{TokenHash: hash, Now: s.now().UnixMilli()})
	if errors.Is(err, sql.ErrNoRows) {
		return HandoffPreview{}, ErrInviteInvalid
	}
	if err != nil {
		return HandoffPreview{}, err
	}
	return HandoffPreview{UserID: row.ID, Name: row.Name, Avatar: avatarJSON(row.Avatar)}, nil
}

// RedeemHandoff uses a handoff, signing this device in as its user. Any claim attempt uses the handoff up.
// A caller signed in as that user gets a no-op; one signed in as someone else gets ErrConflict unless
// replace is set, and replacing signs their session out.
func (s *Service) RedeemHandoff(ctx context.Context, raw, label string, replace bool, existing *Principal) (Joined, error) {
	hash, ok := hashToken(raw)
	if !ok {
		return Joined{}, ErrInviteInvalid
	}
	if existing != nil && existing.Display != 0 {
		return Joined{}, ErrForbidden
	}
	if label, ok = validName(label); !ok {
		label = "Browser"
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	var (
		out      Joined
		invalid  bool
		replaced string
	)
	err := s.st.InTx(ctx, func(q *db.Queries) error {
		owner, err := q.HandoffOwner(ctx, hash)
		if errors.Is(err, sql.ErrNoRows) {
			return ErrInviteInvalid
		}
		if err != nil {
			return err
		}
		if existing != nil && existing.UserID != owner && !replace {
			return ErrConflict
		}
		u, valid, err := s.claimHandoff(ctx, q, hash)
		if err != nil || !valid {
			invalid = !valid
			return err
		}
		out.Principal = Principal{UserID: u.ID, Name: u.Name, ServerOwner: u.ServerOwner == 1}
		if existing != nil && existing.UserID == u.ID {
			out.Principal.DeviceID = existing.DeviceID
			return nil
		}
		if existing != nil && existing.DeviceID != "" {
			if _, err := q.RevokeDevice(ctx, db.RevokeDeviceParams{Now: s.nowNull(), ID: existing.DeviceID}); err != nil {
				return err
			}
			replaced = existing.DeviceID
		}
		if out.Principal.DeviceID, out.Token, err = s.newDevice(ctx, q, u.ID, label, false); err != nil {
			return err
		}
		return s.audit(ctx, q, "handoff_redeemed", u.ID, "", 0, map[string]any{"device": out.Principal.DeviceID, "replaced": replaced != ""})
	})
	if err != nil {
		return Joined{}, err
	}
	if invalid {
		return Joined{}, ErrInviteInvalid
	}
	if replaced != "" {
		s.publish(Revocation{DeviceID: replaced, UserID: existing.UserID})
	}
	return out, nil
}

func (s *Service) claimHandoff(ctx context.Context, q *db.Queries, hash []byte) (db.User, bool, error) {
	h, err := q.ClaimHandoff(ctx, db.ClaimHandoffParams{Now: s.nowNull(), TokenHash: hash})
	if errors.Is(err, sql.ErrNoRows) {
		return db.User{}, false, nil
	}
	if err != nil {
		return db.User{}, false, err
	}
	now := s.now().UnixMilli()
	d, err := q.GetDevice(ctx, h.DeviceID)
	if err != nil {
		return db.User{}, false, err
	}
	if h.ExpiresAt <= now || d.RevokedAt.Valid || d.ExpiresAt <= now || d.UserID != h.UserID || d.Dev == 1 || d.DisplayRoomID.Valid {
		return db.User{}, false, nil
	}
	u, err := q.GetUser(ctx, h.UserID)
	return u, err == nil, err
}
