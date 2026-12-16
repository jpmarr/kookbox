package auth

import (
	"context"
	"crypto/subtle"
	"errors"
	"net/http"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store/db"
)

type streamConn struct {
	roomID   int64
	key      []byte
	deviceID string
	userID   string
	cancel   context.CancelFunc
}

func (s *Service) endStreams(match func(*streamConn) bool) {
	s.streamsMu.Lock()
	defer s.streamsMu.Unlock()
	for c := range s.streams {
		if match(c) {
			c.cancel()
		}
	}
}

// RotateStreamKey replaces a room's stream key, ending listeners that used the old one.
func (s *Service) RotateStreamKey(ctx context.Context, actor Principal, roomID int64) (string, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.authorize(ctx, actor, roomID, rules.ManageRoom); err != nil {
		return "", err
	}
	raw, hash := newToken()
	err := s.st.InTx(ctx, func(q *db.Queries) error {
		if err := q.SetStreamKey(ctx, db.SetStreamKeyParams{RoomID: roomID, KeyHash: hash, RotatedAt: s.now().UnixMilli()}); err != nil {
			return err
		}
		return s.audit(ctx, q, "stream_key_rotated", actor.UserID, "", roomID, nil)
	})
	if err != nil {
		return "", err
	}
	s.keysMu.Lock()
	s.streamKeys[roomID] = hash
	s.keysMu.Unlock()
	s.endStreams(func(c *streamConn) bool { return c.key != nil && c.roomID == roomID })
	return raw, nil
}

func (s *Service) streamKeyValid(roomID int64, hash []byte) bool {
	s.keysMu.RLock()
	want := s.streamKeys[roomID]
	s.keysMu.RUnlock()
	return len(want) > 0 && subtle.ConstantTimeCompare(hash, want) == 1
}

func (s *Service) streamStillValid(c *streamConn) bool {
	if c.key != nil {
		return s.streamKeyValid(c.roomID, c.key)
	}
	return (c.deviceID == "" || s.DeviceActive(c.deviceID)) && s.access.ForRoom(c.roomID).Allows(c.userID, rules.Join)
}

// StreamGate admits a room's stream to a signed-in member or to a holder of the room's stream key (?k=),
// and ends the response when that access is revoked. roomID resolves the {id} path value.
func (s *Service) StreamGate(roomID func(ctx context.Context, slug string) (int64, error)) func(http.Handler) http.Handler {
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			w.Header().Set("Cache-Control", "no-store")
			id, err := roomID(r.Context(), r.PathValue("id"))
			if errors.Is(err, ErrNotFound) {
				http.NotFound(w, r)
				return
			}
			if err != nil {
				http.Error(w, http.StatusText(http.StatusInternalServerError), http.StatusInternalServerError)
				return
			}
			c, status := s.admitStream(w, r, id)
			if status != http.StatusOK {
				http.Error(w, http.StatusText(status), status)
				return
			}
			ctx, cancel := context.WithCancel(r.Context())
			defer cancel()
			c.cancel = cancel
			s.streamsMu.Lock()
			s.streams[c] = struct{}{}
			s.streamsMu.Unlock()
			defer func() {
				s.streamsMu.Lock()
				delete(s.streams, c)
				s.streamsMu.Unlock()
			}()
			if !s.streamStillValid(c) {
				http.Error(w, http.StatusText(http.StatusUnauthorized), http.StatusUnauthorized)
				return
			}
			next.ServeHTTP(w, r.WithContext(ctx))
		})
	}
}

func (s *Service) admitStream(w http.ResponseWriter, r *http.Request, roomID int64) (*streamConn, int) {
	if key := r.URL.Query().Get("k"); key != "" {
		ip := ClientIP(r, s.cfg.TrustedProxies)
		now := s.now()
		if s.failures.blocked(ip, now) {
			return nil, http.StatusTooManyRequests
		}
		hash, ok := hashToken(key)
		if !ok || !s.streamKeyValid(roomID, hash) {
			s.failures.allow(ip, now)
			return nil, http.StatusUnauthorized
		}
		return &streamConn{roomID: roomID, key: hash}, http.StatusOK
	}
	p, err := s.Authenticate(w, r)
	switch {
	case errors.Is(err, ErrRateLimited):
		return nil, http.StatusTooManyRequests
	case err != nil:
		return nil, http.StatusUnauthorized
	case !s.access.ForRoom(roomID).Allows(p.UserID, rules.Join):
		return nil, http.StatusForbidden
	}
	return &streamConn{roomID: roomID, deviceID: p.DeviceID, userID: p.UserID}, http.StatusOK
}
