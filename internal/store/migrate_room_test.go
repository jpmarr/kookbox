package store

import (
	"database/sql"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"testing/fstest"

	"github.com/jpmarr/kookbox/internal/store/db"
)

func migrationsUpTo(t *testing.T, version int) fs.FS {
	t.Helper()
	sub, err := fs.Sub(embedded, "migrations")
	if err != nil {
		t.Fatal(err)
	}
	ms, err := loadMigrations(sub)
	if err != nil {
		t.Fatal(err)
	}
	out := fstest.MapFS{}
	for _, m := range ms[:version] {
		out[m.name] = &fstest.MapFile{Data: []byte(m.sql)}
	}
	return out
}

func TestRoomActorMigrationKeepsQueueIDsAndCycle(t *testing.T) {
	ctx := t.Context()
	path := filepath.Join(t.TempDir(), "k.db")
	old, err := open(ctx, path, migrationsUpTo(t, 3))
	if err != nil {
		t.Fatal(err)
	}
	res, err := old.DB.ExecContext(ctx, `INSERT INTO rooms (slug, name, created_at) VALUES ('r', 'R', 1)`)
	if err != nil {
		t.Fatal(err)
	}
	roomID, _ := res.LastInsertId()
	track := seedTrack(t, old, "a", "a", "X", "Y")
	for range 2 {
		if _, err := old.DB.ExecContext(ctx,
			`INSERT INTO queue_entries (room_id, position, track_id, kind, requested_by, created_at)
			 SELECT ?, coalesce(max(position), 0) + 1, ?, 'request', 7, 1 FROM queue_entries`, roomID, track); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := old.DB.ExecContext(ctx, `DELETE FROM queue_entries WHERE id = 2`); err != nil {
		t.Fatal(err)
	}
	if _, err := old.DB.ExecContext(ctx, `INSERT INTO shuffle_bag (room_id, track_id, cycle) VALUES (?, ?, 4)`, roomID, track); err != nil {
		t.Fatal(err)
	}
	if err := old.Close(); err != nil {
		t.Fatal(err)
	}

	s, err := Open(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	if c, err := s.GetRoomCycle(ctx, roomID); err != nil || c != 4 {
		t.Fatalf("cycle %d, %v; want 4", c, err)
	}
	q, err := s.ListQueue(ctx, roomID)
	if err != nil || len(q) != 1 || q[0].RequestedBy.String != "7" {
		t.Fatalf("queue %+v, %v", q, err)
	}
	id, err := s.InsertQueueEntry(ctx, db.InsertQueueEntryParams{RoomID: roomID, Position: 5, Kind: "filler", CreatedAt: 1, TrackID: track})
	if err != nil || id != 3 {
		t.Fatalf("new entry id %d, %v; want 3 (ids are never reused)", id, err)
	}
}

func TestPolicyMigrationSeedsDefaults(t *testing.T) {
	ctx := t.Context()
	path := filepath.Join(t.TempDir(), "k.db")
	old, err := open(ctx, path, migrationsUpTo(t, 6))
	if err != nil {
		t.Fatal(err)
	}
	if _, err := old.DB.ExecContext(ctx, `INSERT INTO rooms (slug, name, created_at) VALUES ('a', 'A', 1), ('b', 'B', 1)`); err != nil {
		t.Fatal(err)
	}
	if err := old.Close(); err != nil {
		t.Fatal(err)
	}
	s, err := Open(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = s.Close() }()
	if _, err := s.CreateRoom(ctx, db.CreateRoomParams{Slug: "c", Name: "C", CreatedAt: 1}); err != nil {
		t.Fatal(err)
	}
	rooms, err := s.ListRooms(ctx)
	if err != nil {
		t.Fatal(err)
	}
	for _, r := range rooms {
		ps, err := s.ListRoomPolicies(ctx, r.ID)
		if err != nil {
			t.Fatal(err)
		}
		if len(ps) != 4 || r.TimeZone != "" {
			t.Errorf("room %s: %d policies, zone %q", r.Slug, len(ps), r.TimeZone)
		}
		for _, p := range ps {
			if p.Role != "" || p.Policy != `{"rules":[{"effect":"allow"}]}` {
				t.Errorf("room %s: %+v", r.Slug, p)
			}
		}
	}
}

func TestQRFlowsMigrationRebuildsAuthEvents(t *testing.T) {
	ctx := t.Context()
	path := filepath.Join(t.TempDir(), "k.db")
	old, err := open(ctx, path, migrationsUpTo(t, 7))
	if err != nil {
		t.Fatal(err)
	}
	for _, stmt := range []string{
		`INSERT INTO rooms (slug, name, created_at) VALUES ('main', 'Main', 1)`,
		`INSERT INTO users (id, name, server_owner, created_at) VALUES ('u1', 'Olive', 1, 1)`,
		`INSERT INTO devices (id, user_id, token_hash, label, created_at, last_seen_at, expires_at) VALUES ('d1', 'u1', x'01', 'Phone', 1, 1, 9)`,
		`INSERT INTO invites (id, token_hash, room_id, role, bootstrap, max_uses, expires_at, created_at) VALUES ('i1', x'02', 1, 'owner', 1, 1, 9, 1)`,
		`INSERT INTO auth_events (id, kind, actor_id, room_id, at) VALUES (3, 'bootstrap_issued', NULL, 1, 1)`,
		`INSERT INTO auth_events (id, kind, actor_id, room_id, at, data) VALUES (7, 'invite_redeemed', 'u1', 1, 2, '{"invite":"i1"}')`,
	} {
		if _, err := old.DB.ExecContext(ctx, stmt); err != nil {
			t.Fatalf("%s: %v", stmt, err)
		}
	}
	if err := old.Close(); err != nil {
		t.Fatal(err)
	}

	s, err := Open(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = s.Close() }()
	evs, err := s.ListAuthEvents(ctx)
	if err != nil || len(evs) != 2 || evs[0].ID != 3 || evs[1].ID != 7 || evs[1].Data.String != `{"invite":"i1"}` {
		t.Fatalf("events %+v, %v", evs, err)
	}
	if err := s.AppendAuthEvent(ctx, db.AppendAuthEventParams{Kind: "display_paired", At: 3}); err != nil {
		t.Fatal(err)
	}
	evs, _ = s.ListAuthEvents(ctx)
	if evs[len(evs)-1].ID != 8 {
		t.Errorf("new event id %d, want 8", evs[len(evs)-1].ID)
	}
	for _, stmt := range []string{
		`UPDATE auth_events SET kind = 'invite_created' WHERE id = 3`,
		`DELETE FROM auth_events WHERE id = 3`,
		`INSERT INTO auth_events (kind, at) VALUES ('nonsense', 1)`,
		`INSERT INTO auth_events (kind, at) VALUES (1, 1)`,
		`INSERT INTO invites (id, token_hash, room_id, role, display, expires_at, created_by, created_at) VALUES ('i2', x'03', 1, 'dj', 1, 9, 'u1', 1)`,
		`INSERT INTO invites (id, token_hash, room_id, role, bootstrap, display, expires_at, created_at) VALUES ('i3', x'04', 1, 'listener', 1, 1, 9, 1)`,
		`INSERT INTO join_requests (room_id, user_id, status, created_at) VALUES (1, 'u1', 'maybe', 1)`,
		`INSERT INTO room_join_settings (room_id, mode, approval, updated_at) VALUES (1, 'gone', 0, 1)`,
	} {
		if _, err := s.DB.ExecContext(ctx, stmt); err == nil {
			t.Errorf("%s: want an error", stmt)
		}
	}
	if u, err := s.GetUser(ctx, "u1"); err != nil || u.Avatar.Valid {
		t.Errorf("user %+v, %v", u, err)
	}
	if d, err := s.GetDevice(ctx, "d1"); err != nil || d.DisplayRoomID.Valid || d.PairedBy.Valid {
		t.Errorf("device %+v, %v", d, err)
	}
	if inv, err := s.GetInvite(ctx, "i1"); err != nil || inv.Display != 0 || inv.Bootstrap != 1 {
		t.Errorf("invite %+v, %v", inv, err)
	}
}

func TestOpenExistingRefusesMissingOrStale(t *testing.T) {
	ctx := t.Context()
	dir := t.TempDir()
	missing := filepath.Join(dir, "missing", "k.db")
	if _, err := OpenExisting(ctx, missing); err == nil {
		t.Fatal("opened a missing database")
	}
	if _, err := os.Stat(filepath.Dir(missing)); !os.IsNotExist(err) {
		t.Errorf("created the directory: %v", err)
	}
	stale := filepath.Join(dir, "stale.db")
	old, err := open(ctx, stale, migrationsUpTo(t, 7))
	if err != nil {
		t.Fatal(err)
	}
	_ = old.Close()
	if _, err := OpenExisting(ctx, stale); err == nil {
		t.Fatal("opened a stale schema")
	}
	live, err := Open(ctx, stale)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = live.Close() }()
	s, err := OpenExisting(ctx, stale)
	if err != nil {
		t.Fatal(err)
	}
	_ = s.Close()
}

func TestJoinRequestIDMigration(t *testing.T) {
	ctx := t.Context()
	path := filepath.Join(t.TempDir(), "k.db")
	old, err := open(ctx, path, migrationsUpTo(t, 8))
	if err != nil {
		t.Fatal(err)
	}
	for _, stmt := range []string{
		`INSERT INTO rooms (slug, name, created_at) VALUES ('main', 'Main', 1)`,
		`INSERT INTO users (id, name, created_at) VALUES ('u1', 'Pat', 1)`,
		`INSERT INTO users (id, name, created_at) VALUES ('u2', 'Quinn', 1)`,
		`INSERT INTO join_requests (room_id, user_id, status, created_at) VALUES (1, 'u1', 'pending', 1)`,
		`INSERT INTO join_requests (room_id, user_id, status, created_at) VALUES (1, 'u2', 'pending', 1)`,
	} {
		if _, err := old.DB.ExecContext(ctx, stmt); err != nil {
			t.Fatal(err)
		}
	}
	_ = old.Close()
	s, err := Open(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = s.Close() }()
	rows, err := s.ListPendingJoinRequests(ctx, db.ListPendingJoinRequestsParams{RoomID: 1, Since: 0})
	if err != nil || len(rows) != 2 || !strings.HasPrefix(rows[0].ID, "r_") || len(rows[0].ID) != 22 || rows[0].ID == rows[1].ID {
		t.Fatalf("rows %+v %v", rows, err)
	}
	if n, err := s.DecideJoinRequest(ctx, db.DecideJoinRequestParams{Status: "approved", RoomID: 1, UserID: "u1", ID: "r_x"}); err != nil || n != 0 {
		t.Errorf("decided with a wrong id: %d %v", n, err)
	}
	if n, err := s.DecideJoinRequest(ctx, db.DecideJoinRequestParams{Status: "approved", RoomID: 1, UserID: rows[0].UserID, ID: rows[0].ID}); err != nil || n != 1 {
		t.Errorf("migrated request not decidable: %d %v", n, err)
	}
}

func TestPasskeysMigrationKeepsAuthEvents(t *testing.T) {
	ctx := t.Context()
	path := filepath.Join(t.TempDir(), "k.db")
	old, err := open(ctx, path, migrationsUpTo(t, 9))
	if err != nil {
		t.Fatal(err)
	}
	for _, stmt := range []string{
		`INSERT INTO users (id, name, created_at) VALUES ('u1', 'Pat', 1)`,
		`INSERT INTO devices (id, user_id, token_hash, label, created_at, last_seen_at, expires_at) VALUES ('d1', 'u1', x'01', 'Phone', 1, 1, 9)`,
		`INSERT INTO auth_events (kind, actor_id, at, data) VALUES ('handoff_created', 'u1', 5, '{"x":1}')`,
	} {
		if _, err := old.DB.ExecContext(ctx, stmt); err != nil {
			t.Fatal(err)
		}
	}
	_ = old.Close()
	s, err := Open(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = s.Close() }()
	events, err := s.ListAuthEvents(ctx)
	if err != nil || len(events) != 1 || events[0].Kind != "handoff_created" || events[0].Data.String != `{"x":1}` {
		t.Fatalf("events %+v %v", events, err)
	}
	if err := s.AppendAuthEvent(ctx, db.AppendAuthEventParams{Kind: "passkey_signin", At: 6}); err != nil {
		t.Errorf("new kind refused: %v", err)
	}
	if _, err := s.DB.ExecContext(ctx, `DELETE FROM auth_events`); err == nil {
		t.Error("auth_events lost its append-only trigger")
	}
	if err := s.InsertPasskey(ctx, db.InsertPasskeyParams{
		ID: "pk1", UserID: "u1", CredentialID: []byte{1}, PublicKey: []byte{2}, AttestationType: "none", AttestationFormat: "none", Flags: 0x1d, Name: "Key", CreatedAt: 1,
	}); err != nil {
		t.Fatal(err)
	}
	if err := s.SetDevicePasskey(ctx, db.SetDevicePasskeyParams{PasskeyID: sql.NullString{String: "pk1", Valid: true}, ID: "d1"}); err != nil {
		t.Fatal(err)
	}
	if n, err := s.DeletePasskey(ctx, db.DeletePasskeyParams{ID: "pk1", UserID: "u1"}); err != nil || n != 1 {
		t.Fatalf("delete %d %v", n, err)
	}
	var linked sql.NullString
	if err := s.DB.QueryRowContext(ctx, `SELECT passkey_id FROM devices WHERE id = 'd1'`).Scan(&linked); err != nil || linked.Valid {
		t.Errorf("device kept a deleted passkey: %v %v", linked, err)
	}
}

func TestSpotifyClientIDMigrationKeepsTheLink(t *testing.T) {
	ctx := t.Context()
	path := filepath.Join(t.TempDir(), "k.db")
	old, err := open(ctx, path, migrationsUpTo(t, 14))
	if err != nil {
		t.Fatal(err)
	}
	if _, err := old.DB.ExecContext(ctx, `UPDATE spotify_account SET refresh_token = x'01', generation = 3 WHERE id = 1`); err != nil {
		t.Fatal(err)
	}
	_ = old.Close()
	s, err := Open(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = s.Close() }()
	acct, err := s.GetSpotifyAccount(ctx)
	if err != nil || acct.RefreshToken == nil || acct.Generation != 3 || acct.ClientID != "" || acct.LinkedClientID != "" {
		t.Fatalf("account %+v %v", acct, err)
	}
}

func TestPlayEventsMigrationKeepsRowsAndTextUserIDs(t *testing.T) {
	ctx := t.Context()
	path := filepath.Join(t.TempDir(), "k.db")
	old, err := open(ctx, path, migrationsUpTo(t, 19))
	if err != nil {
		t.Fatal(err)
	}
	if _, err := old.DB.ExecContext(ctx, `INSERT INTO rooms (slug, name, created_at) VALUES ('r', 'R', 1)`); err != nil {
		t.Fatal(err)
	}
	if _, err := old.DB.ExecContext(ctx,
		`INSERT INTO play_events (room_id, user_id, kind, at, data) VALUES (1, 7, 'requested', 5, '{}')`); err != nil {
		t.Fatal(err)
	}
	if err := old.Close(); err != nil {
		t.Fatal(err)
	}

	s, err := Open(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	if _, err := s.AppendPlayEvent(ctx, db.AppendPlayEventParams{
		RoomID: 1, UserID: sql.NullString{String: "u-abc", Valid: true}, SubjectUserID: sql.NullString{String: "u-def", Valid: true},
		EntryID: sql.NullInt64{Int64: 9, Valid: true}, Kind: "skipped", At: 6,
	}); err != nil {
		t.Fatal(err)
	}
	events, err := s.ListPlayEvents(ctx, db.ListPlayEventsParams{RoomID: 1, Lim: 10})
	if err != nil || len(events) != 2 {
		t.Fatalf("events %+v, %v", events, err)
	}
	if e := events[0]; e.ID != 1 || e.UserID.String != "7" || e.SubjectUserID.String != "7" || e.Kind != "requested" || e.Data.String != "{}" {
		t.Errorf("migrated row %+v", e)
	}
	if e := events[1]; e.UserID.String != "u-abc" || e.SubjectUserID.String != "u-def" || e.EntryID.Int64 != 9 {
		t.Errorf("new row %+v", e)
	}
	if _, err := s.DB.ExecContext(ctx, `DELETE FROM play_events`); err == nil || !strings.Contains(err.Error(), "append-only") {
		t.Errorf("delete after migration: %v", err)
	}
}
