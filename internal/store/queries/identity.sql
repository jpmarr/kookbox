-- name: UpsertUser :exec
INSERT INTO users (id, name, server_owner, avatar, created_at) VALUES (@id, @name, @server_owner, @avatar, @created_at)
ON CONFLICT (id) DO UPDATE SET name = excluded.name, server_owner = max(users.server_owner, excluded.server_owner),
    avatar = coalesce(excluded.avatar, users.avatar);

-- name: GetUser :one
SELECT * FROM users WHERE id = ?;

-- name: ListUsers :many
SELECT * FROM users ORDER BY id;

-- name: CountServerOwners :one
SELECT count(*) FROM users WHERE server_owner = 1;

-- name: FirstServerOwner :one
SELECT id, name FROM users WHERE server_owner = 1 ORDER BY created_at, id LIMIT 1;

-- name: InsertDevice :exec
INSERT INTO devices (id, user_id, token_hash, label, dev, display_room_id, paired_by, created_at, last_seen_at, expires_at)
VALUES (@id, @user_id, @token_hash, @label, @dev, @display_room_id, @paired_by, @created_at, @created_at, @expires_at);

-- name: DeviceByToken :one
SELECT d.id, d.user_id, d.dev, d.display_room_id, d.paired_by, d.expires_at, d.last_seen_at, u.name, u.server_owner
FROM devices d JOIN users u ON u.id = d.user_id
WHERE d.token_hash = @token_hash AND d.revoked_at IS NULL AND d.expires_at > @now;

-- name: DeviceActive :one
SELECT count(*) FROM devices WHERE id = @id AND revoked_at IS NULL AND expires_at > @now;

-- name: TouchDevice :execrows
UPDATE devices SET last_seen_at = @now, expires_at = @expires_at
WHERE id = @id AND revoked_at IS NULL AND expires_at > @now;

-- name: GetDevice :one
SELECT id, user_id, label, dev, display_room_id, paired_by, created_at, last_seen_at, expires_at, revoked_at FROM devices WHERE id = ?;

-- name: ListUserDevices :many
SELECT id, user_id, label, dev, created_at, last_seen_at, expires_at
FROM devices WHERE user_id = @user_id AND revoked_at IS NULL AND expires_at > @now
ORDER BY last_seen_at DESC;

-- name: RevokeDevice :execrows
UPDATE devices SET revoked_at = @now WHERE id = @id AND revoked_at IS NULL;

-- name: RevokeDevDevices :many
UPDATE devices SET revoked_at = @now WHERE dev = 1 AND revoked_at IS NULL RETURNING id;

-- name: ExpiredDevices :many
SELECT id FROM devices WHERE revoked_at IS NULL AND expires_at <= @now AND expires_at > @since;

-- name: ListMemberships :many
SELECT * FROM memberships ORDER BY room_id, user_id;

-- name: GetMembership :one
SELECT * FROM memberships WHERE room_id = @room_id AND user_id = @user_id;

-- name: UpsertMembership :exec
INSERT INTO memberships (room_id, user_id, role, created_at) VALUES (@room_id, @user_id, @role, @created_at)
ON CONFLICT (room_id, user_id) DO UPDATE SET role = excluded.role;

-- name: DeleteMembership :execrows
DELETE FROM memberships WHERE room_id = @room_id AND user_id = @user_id;

-- name: ListOverrides :many
SELECT * FROM permission_overrides ORDER BY room_id, user_id, permission;

-- name: SetOverride :exec
INSERT INTO permission_overrides (room_id, user_id, permission, allow) VALUES (@room_id, @user_id, @permission, @allow)
ON CONFLICT (room_id, user_id, permission) DO UPDATE SET allow = excluded.allow;

-- name: ClearOverride :exec
DELETE FROM permission_overrides WHERE room_id = @room_id AND user_id = @user_id AND permission = @permission;

-- name: ClearOverrides :exec
DELETE FROM permission_overrides WHERE room_id = @room_id AND user_id = @user_id;

-- name: InsertInvite :exec
INSERT INTO invites (id, token_hash, room_id, role, bootstrap, forced, display, max_uses, expires_at, created_by, created_at)
VALUES (@id, @token_hash, @room_id, @role, @bootstrap, @forced, @display, @max_uses, @expires_at, @created_by, @created_at);

-- name: ClaimInvite :one
UPDATE invites SET uses = uses + 1
WHERE token_hash = @token_hash AND revoked_at IS NULL AND expires_at > @now AND (max_uses IS NULL OR uses < max_uses)
RETURNING id, room_id, role, bootstrap, forced, display, created_by;

-- name: LiveForcedInvite :one
SELECT count(*) FROM invites
WHERE token_hash = @token_hash AND forced = 1 AND revoked_at IS NULL AND expires_at > @now AND (max_uses IS NULL OR uses < max_uses);

-- name: ListInvites :many
SELECT id, room_id, role, max_uses, uses, expires_at, created_by, created_at
FROM invites
WHERE room_id = @room_id AND bootstrap = 0 AND display = 0 AND revoked_at IS NULL AND expires_at > @now
  AND (max_uses IS NULL OR uses < max_uses)
ORDER BY created_at;

-- name: GetInvite :one
SELECT id, room_id, role, bootstrap, display, created_by FROM invites WHERE id = ?;

-- name: RevokeInvite :execrows
UPDATE invites SET revoked_at = @now WHERE id = @id AND room_id = @room_id AND revoked_at IS NULL;

-- name: RevokeBootstrapInvites :exec
UPDATE invites SET revoked_at = @now WHERE bootstrap = 1 AND revoked_at IS NULL;

-- name: RevokeIssuedInvitesAbove :exec
UPDATE invites SET revoked_at = @now
WHERE room_id = @room_id AND created_by = @user_id AND revoked_at IS NULL AND role IN (sqlc.slice('roles'));

-- name: RevokeAllIssuedInvites :exec
UPDATE invites SET revoked_at = @now WHERE room_id = @room_id AND created_by = @user_id AND revoked_at IS NULL;

-- name: ListStreamKeys :many
SELECT room_id, key_hash FROM room_stream_keys;

-- name: SetStreamKey :exec
INSERT INTO room_stream_keys (room_id, key_hash, rotated_at) VALUES (@room_id, @key_hash, @rotated_at)
ON CONFLICT (room_id) DO UPDATE SET key_hash = excluded.key_hash, rotated_at = excluded.rotated_at;

-- name: ActiveUserBan :one
SELECT count(*) FROM bans WHERE room_id = @room_id AND user_id = @user_id AND (until IS NULL OR until > @now);

-- name: AppendAuthEvent :exec
INSERT INTO auth_events (kind, actor_id, target_id, room_id, at, data) VALUES (@kind, @actor_id, @target_id, @room_id, @at, @data);

-- name: ListAuthEvents :many
SELECT * FROM auth_events ORDER BY id;

-- name: UpdateProfile :exec
UPDATE users SET name = @name, avatar = @avatar, description = @description WHERE id = @id;

-- name: SetPublicRatings :exec
UPDATE users SET public_ratings = @public_ratings WHERE id = @id;
