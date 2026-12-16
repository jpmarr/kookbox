package auth

import (
	"context"
	"time"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store/db"
)

// JoinRequest is a pending request to join a room through its display join code.
type JoinRequest struct {
	ID        string    `json:"id"`
	UserID    string    `json:"userId"`
	Name      string    `json:"name"`
	Avatar    *string   `json:"avatar"`
	CreatedAt time.Time `json:"createdAt"`
}

// ListJoinRequests lists a room's pending join requests, oldest first.
func (s *Service) ListJoinRequests(ctx context.Context, actor Principal, roomID int64) ([]JoinRequest, error) {
	if err := s.authorize(ctx, actor, roomID, rules.Invite); err != nil {
		return nil, err
	}
	rows, err := s.st.ListPendingJoinRequests(ctx, db.ListPendingJoinRequestsParams{RoomID: roomID, Since: s.now().Add(-joinRequestTTL).UnixMilli()})
	if err != nil {
		return nil, err
	}
	out := make([]JoinRequest, 0, len(rows))
	for _, r := range rows {
		out = append(out, JoinRequest{ID: r.ID, UserID: r.UserID, Name: r.Name, Avatar: avatarJSON(r.Avatar), CreatedAt: time.UnixMilli(r.CreatedAt)})
	}
	return out, nil
}

// DecideJoinRequest approves or denies the pending join request id; it returns ErrConflict once that request
// is no longer pending. A denied user with no membership and no other pending request loses every device.
func (s *Service) DecideJoinRequest(ctx context.Context, actor Principal, roomID int64, userID, id string, approve bool) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.authorize(ctx, actor, roomID, rules.Invite); err != nil {
		return err
	}
	if id == "" {
		return ErrInvalid
	}
	if capRole, _ := s.access.grantCap(roomID, actor.UserID); capRole < rules.RoleListener {
		return ErrForbidden
	}
	var (
		mem     member
		revoked []string
	)
	err := s.st.InTx(ctx, func(q *db.Queries) error {
		if approve {
			if n, err := q.ActiveUserBan(ctx, db.ActiveUserBanParams{RoomID: roomID, UserID: nullString(userID), Now: s.nowNull()}); err != nil || n > 0 {
				return orForbidden(err)
			}
		}
		status := "denied"
		if approve {
			status = "approved"
		}
		n, err := q.DecideJoinRequest(ctx, db.DecideJoinRequestParams{
			Status: status, Now: s.nowNull(), DecidedBy: nullString(actor.UserID), RoomID: roomID, UserID: userID, ID: id,
			Since: s.now().Add(-joinRequestTTL).UnixMilli(),
		})
		if err != nil {
			return err
		}
		if n == 0 {
			return ErrConflict
		}
		if approve {
			if mem, err = s.joinedMember(ctx, q, roomID, userID, rules.RoleListener); err != nil {
				return err
			}
			if err := q.UpsertMembership(ctx, db.UpsertMembershipParams{RoomID: roomID, UserID: userID, Role: mem.role.String(), CreatedAt: s.now().UnixMilli()}); err != nil {
				return err
			}
			return s.audit(ctx, q, "join_approved", actor.UserID, userID, roomID, nil)
		}
		if revoked, err = s.revokeIfHomeless(ctx, q, userID); err != nil {
			return err
		}
		return s.audit(ctx, q, "join_denied", actor.UserID, userID, roomID, map[string]any{"devicesRevoked": len(revoked)})
	})
	if err != nil {
		return err
	}
	if approve {
		s.access.setMember(roomID, userID, mem)
		s.memberChanged(roomID, userID)
	}
	for _, id := range revoked {
		s.publish(Revocation{DeviceID: id, UserID: userID})
	}
	return nil
}

func (s *Service) revokeIfHomeless(ctx context.Context, q *db.Queries, userID string) ([]string, error) {
	n, err := q.CountUserMemberships(ctx, userID)
	if err != nil || n > 0 || s.access.serverOwner(userID) {
		return nil, err
	}
	pending, err := q.CountPendingJoinRequests(ctx, db.CountPendingJoinRequestsParams{UserID: userID, Since: s.now().Add(-joinRequestTTL).UnixMilli()})
	if err != nil || pending > 0 {
		return nil, err
	}
	return q.RevokeUserDevices(ctx, db.RevokeUserDevicesParams{Now: s.nowNull(), UserID: userID})
}

func orForbidden(err error) error {
	if err != nil {
		return err
	}
	return ErrForbidden
}
