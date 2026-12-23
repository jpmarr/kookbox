package room

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"time"

	"modernc.org/sqlite"
	sqlite3 "modernc.org/sqlite/lib"

	"github.com/jpmarr/kookbox/internal/rules"
	"github.com/jpmarr/kookbox/internal/store/db"
)

// denyAllPolicy stands in for a stored policy that no longer parses.
var denyAllPolicy = rules.Policy{Rules: []rules.Rule{{Days: rules.AllDays, To: 24 * 60, Effect: rules.Deny}}}

func decodePolicy(perm, raw string) (rules.Permission, rules.Policy, error) {
	p, ok := rules.ParsePermission(perm)
	if !ok {
		return 0, rules.Policy{}, fmt.Errorf("unknown permission %q", perm)
	}
	var pol rules.Policy
	if err := json.Unmarshal([]byte(raw), &pol); err != nil {
		return p, denyAllPolicy, fmt.Errorf("policy for %s: %w", perm, err)
	}
	return p, pol, nil
}

// Policies implements Store. A stored policy that no longer parses denies, and is reported with the result.
func (s *SQLStore) Policies(ctx context.Context, roomID int64) (PolicySet, error) {
	set := PolicySet{
		Room:    map[rules.Permission]rules.Policy{},
		Roles:   map[rules.Role]map[rules.Permission]rules.Policy{},
		Members: map[string]map[rules.Permission]rules.Policy{},
	}
	var bad []error
	err := s.tx(ctx, func(q *db.Queries) error {
		var err error
		if set.TimeZone, err = q.GetRoomTimeZone(ctx, roomID); err != nil {
			return err
		}
		rows, err := q.ListRoomPolicies(ctx, roomID)
		if err != nil {
			return err
		}
		for _, row := range rows {
			perm, pol, err := decodePolicy(row.Permission, row.Policy)
			bad = append(bad, err)
			if perm == 0 {
				continue
			}
			if row.Role == "" {
				set.Room[perm] = pol
				continue
			}
			if role, ok := rules.ParseRole(row.Role); ok {
				putPolicy(set.Roles, role, perm, pol)
			}
		}
		members, err := q.ListMemberPolicies(ctx, roomID)
		if err != nil {
			return err
		}
		for _, row := range members {
			perm, pol, err := decodePolicy(row.Permission, row.Policy)
			bad = append(bad, err)
			if perm != 0 {
				putPolicy(set.Members, row.UserID, perm, pol)
			}
		}
		return nil
	})
	if err != nil {
		return PolicySet{}, err
	}
	return set, errors.Join(bad...)
}

func putPolicy[K comparable](m map[K]map[rules.Permission]rules.Policy, k K, perm rules.Permission, pol rules.Policy) {
	if m[k] == nil {
		m[k] = map[rules.Permission]rules.Policy{}
	}
	m[k][perm] = pol
}

// MemberPolicies implements Store.
func (s *SQLStore) MemberPolicies(ctx context.Context, roomID int64, userID string) (map[rules.Permission]rules.Policy, error) {
	rows, err := s.st.ListUserPolicies(ctx, db.ListUserPoliciesParams{RoomID: roomID, UserID: userID})
	if err != nil {
		return nil, err
	}
	out := map[rules.Permission]rules.Policy{}
	var bad []error
	for _, row := range rows {
		perm, pol, err := decodePolicy(row.Permission, row.Policy)
		bad = append(bad, err)
		if perm != 0 {
			out[perm] = pol
		}
	}
	return out, errors.Join(bad...)
}

// SetPolicy implements Store.
func (s *SQLStore) SetPolicy(ctx context.Context, roomID int64, scope PolicyScope, perm rules.Permission, p *rules.Policy) error {
	var raw string
	if p != nil {
		b, err := json.Marshal(*p)
		if err != nil {
			return err
		}
		raw = string(b)
	}
	if scope.UserID != "" {
		if p == nil {
			_, err := s.st.GetMembership(ctx, db.GetMembershipParams{RoomID: roomID, UserID: scope.UserID})
			if errors.Is(err, sql.ErrNoRows) {
				return ErrNotMember
			}
			if err != nil {
				return err
			}
			return s.st.DeleteMemberPolicy(ctx, db.DeleteMemberPolicyParams{RoomID: roomID, UserID: scope.UserID, Permission: perm.String()})
		}
		err := s.st.UpsertMemberPolicy(ctx, db.UpsertMemberPolicyParams{RoomID: roomID, UserID: scope.UserID, Permission: perm.String(), Policy: raw})
		var se *sqlite.Error
		if errors.As(err, &se) && se.Code() == sqlite3.SQLITE_CONSTRAINT_FOREIGNKEY {
			return ErrNotMember
		}
		return err
	}
	role := ""
	if scope.Role != 0 {
		role = scope.Role.String()
	}
	if p == nil {
		return s.st.DeleteRoomPolicy(ctx, db.DeleteRoomPolicyParams{RoomID: roomID, Role: role, Permission: perm.String()})
	}
	return s.st.UpsertRoomPolicy(ctx, db.UpsertRoomPolicyParams{RoomID: roomID, Role: role, Permission: perm.String(), Policy: raw})
}

// SetTimeZone implements Store.
func (s *SQLStore) SetTimeZone(ctx context.Context, roomID int64, zone string) error {
	return s.st.SetRoomTimeZone(ctx, db.SetRoomTimeZoneParams{TimeZone: zone, ID: roomID})
}

// Theme implements Store.
func (s *SQLStore) Theme(ctx context.Context, roomID int64) (string, []byte, bool, error) {
	row, err := s.st.GetRoomTheme(ctx, roomID)
	if errors.Is(err, sql.ErrNoRows) {
		return "", nil, false, nil
	}
	if err != nil {
		return "", nil, false, err
	}
	return row.Skin, []byte(row.Tokens), true, nil
}

// SetTheme implements Store.
func (s *SQLStore) SetTheme(ctx context.Context, roomID int64, skin string, tokens []byte, by string, now time.Time, packs []StoredEvent) error {
	return s.tx(ctx, func(q *db.Queries) error {
		if err := q.UpsertRoomTheme(ctx, db.UpsertRoomThemeParams{
			RoomID: roomID, Skin: skin, Tokens: string(tokens), UpdatedAt: now.UnixMilli(),
			UpdatedBy: sql.NullString{String: by, Valid: by != ""},
		}); err != nil {
			return err
		}
		return putPackEvents(ctx, q, roomID, packs, now)
	})
}

// SavedThemes implements Store.
func (s *SQLStore) SavedThemes(ctx context.Context) ([]SavedTheme, error) {
	rows, err := s.st.ListSavedThemes(ctx)
	if err != nil {
		return nil, err
	}
	out := make([]SavedTheme, len(rows))
	for i, row := range rows {
		out[i] = SavedTheme{Name: row.Name, Skin: row.Skin, Tokens: []byte(row.Tokens)}
	}
	return out, nil
}

// SaveTheme implements Store.
func (s *SQLStore) SaveTheme(ctx context.Context, t SavedTheme) error {
	return s.st.UpsertSavedTheme(ctx, db.UpsertSavedThemeParams{Name: t.Name, Skin: t.Skin, Tokens: string(t.Tokens)})
}

// RenameSavedTheme implements Store.
func (s *SQLStore) RenameSavedTheme(ctx context.Context, from, to string) (bool, error) {
	n, err := s.st.RenameSavedTheme(ctx, db.RenameSavedThemeParams{NewName: to, OldName: from})
	var se *sqlite.Error
	if errors.As(err, &se) && se.Code() == sqlite3.SQLITE_CONSTRAINT_PRIMARYKEY {
		return false, ErrThemeNameTaken
	}
	return n > 0, err
}

// DeleteSavedTheme implements Store.
func (s *SQLStore) DeleteSavedTheme(ctx context.Context, name string) error {
	return s.st.DeleteSavedTheme(ctx, name)
}

// QuotaUses implements Store.
func (s *SQLStore) QuotaUses(ctx context.Context, roomID int64, since time.Time) ([]Charge, error) {
	rows, err := s.st.ListQuotaUses(ctx, db.ListQuotaUsesParams{RoomID: roomID, Since: since.UnixMilli()})
	if err != nil {
		return nil, err
	}
	out := make([]Charge, 0, len(rows))
	for _, row := range rows {
		if perm, ok := rules.ParsePermission(row.Permission); ok {
			out = append(out, Charge{UserID: row.UserID, Permission: perm, At: time.UnixMilli(row.At)})
		}
	}
	return out, nil
}

// Charge implements Store.
func (s *SQLStore) Charge(ctx context.Context, roomID int64, c Charge) error {
	return insertCharge(ctx, s.st.Queries, roomID, c)
}

// PruneQuotaUses implements Store.
func (s *SQLStore) PruneQuotaUses(ctx context.Context, roomID int64, before time.Time) error {
	return s.st.PruneQuotaUses(ctx, db.PruneQuotaUsesParams{RoomID: roomID, Before: before.UnixMilli()})
}

func insertCharge(ctx context.Context, q *db.Queries, roomID int64, c Charge) error {
	return q.InsertQuotaUse(ctx, db.InsertQuotaUseParams{RoomID: roomID, UserID: c.UserID, Permission: c.Permission.String(), At: c.At.UnixMilli()})
}
