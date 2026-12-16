-- name: GetRoomByID :one
SELECT * FROM rooms WHERE id = ?;

-- name: ListDisplayUsers :many
SELECT DISTINCT user_id, display_room_id, paired_by FROM devices WHERE display_room_id IS NOT NULL;

-- name: ListDisplayDevicesPairedBy :many
SELECT id FROM devices
WHERE display_room_id = @room_id AND paired_by = @user_id AND revoked_at IS NULL AND expires_at > @now;

-- name: InsertPairing :exec
INSERT INTO display_pairings (id, code_hash, poll_hash, created_at, expires_at)
VALUES (@id, @code_hash, @poll_hash, @created_at, @expires_at);

-- name: LivePairingByCode :one
SELECT id, expires_at FROM display_pairings
WHERE code_hash = @code_hash AND approved_by IS NULL AND claimed_at IS NULL AND expires_at > @now;

-- name: ApprovePairing :execrows
UPDATE display_pairings SET room_id = @room_id, approved_by = @approved_by, expires_at = max(expires_at, CAST(@min_expires_at AS INTEGER))
WHERE code_hash = @code_hash AND approved_by IS NULL AND claimed_at IS NULL AND expires_at > @now;

-- name: PairingByPoll :one
SELECT id, room_id, approved_by, expires_at, claimed_at FROM display_pairings WHERE poll_hash = @poll_hash;

-- name: ClaimPairing :execrows
UPDATE display_pairings SET claimed_at = @now
WHERE id = @id AND approved_by IS NOT NULL AND claimed_at IS NULL AND expires_at > @now;

-- name: DeleteStalePairings :exec
DELETE FROM display_pairings WHERE expires_at <= @before;

-- name: GetJoinSettings :one
SELECT mode, approval FROM room_join_settings WHERE room_id = ?;

-- name: UpsertJoinSettings :exec
INSERT INTO room_join_settings (room_id, mode, approval, updated_by, updated_at)
VALUES (@room_id, @mode, @approval, @updated_by, @updated_at)
ON CONFLICT (room_id) DO UPDATE SET mode = excluded.mode, approval = excluded.approval,
    updated_by = excluded.updated_by, updated_at = excluded.updated_at;

-- name: RevokeDisplayInvites :exec
UPDATE invites SET revoked_at = @now WHERE room_id = @room_id AND display = 1 AND revoked_at IS NULL;

-- name: RevokeInviteByID :exec
UPDATE invites SET revoked_at = @now WHERE id = @id AND revoked_at IS NULL;

-- name: SlideLiveInvite :execrows
UPDATE invites SET expires_at = @expires_at
WHERE id = @id AND revoked_at IS NULL AND expires_at > @now AND (max_uses IS NULL OR uses < max_uses);

-- name: LiveInviteExpiry :one
SELECT expires_at FROM invites
WHERE id = @id AND revoked_at IS NULL AND expires_at > @now AND (max_uses IS NULL OR uses < max_uses);

-- name: DeleteStaleDisplayInvites :exec
DELETE FROM invites WHERE display = 1 AND expires_at <= @before;

-- name: UpsertJoinRequest :exec
INSERT INTO join_requests (room_id, user_id, id, status, created_at) VALUES (@room_id, @user_id, @id, 'pending', @created_at)
ON CONFLICT (room_id, user_id) DO UPDATE SET id = excluded.id, status = 'pending', created_at = excluded.created_at,
    decided_at = NULL, decided_by = NULL;

-- name: ListPendingJoinRequests :many
SELECT j.id, j.user_id, j.created_at, u.name, u.avatar
FROM join_requests j JOIN users u ON u.id = j.user_id
WHERE j.room_id = @room_id AND j.status = 'pending' AND j.created_at > @since
ORDER BY j.created_at, j.user_id;

-- name: DecideJoinRequest :execrows
UPDATE join_requests SET status = @status, decided_at = @now, decided_by = @decided_by
WHERE room_id = @room_id AND user_id = @user_id AND id = @id AND status = 'pending' AND created_at > @since;

-- name: PendingRoomsForUser :many
SELECT r.slug FROM join_requests j JOIN rooms r ON r.id = j.room_id
WHERE j.user_id = @user_id AND j.status = 'pending' AND j.created_at > @since
ORDER BY r.slug;

-- name: ExpireJoinRequests :exec
UPDATE join_requests SET status = 'expired', decided_at = @now WHERE status = 'pending' AND created_at <= @since;

-- name: CountUserMemberships :one
SELECT count(*) FROM memberships WHERE user_id = ?;

-- name: RevokeUserDevices :many
UPDATE devices SET revoked_at = @now WHERE user_id = @user_id AND revoked_at IS NULL RETURNING id;

-- name: RetireDeviceHandoffs :exec
UPDATE handoffs SET used_at = @now WHERE device_id = @device_id AND used_at IS NULL;

-- name: InsertHandoff :exec
INSERT INTO handoffs (id, token_hash, user_id, device_id, created_at, expires_at)
VALUES (@id, @token_hash, @user_id, @device_id, @created_at, @expires_at);

-- name: LiveHandoff :one
SELECT u.id, u.name, u.avatar
FROM handoffs h JOIN devices d ON d.id = h.device_id JOIN users u ON u.id = h.user_id
WHERE h.token_hash = @token_hash AND h.used_at IS NULL AND h.expires_at > @now
  AND d.user_id = h.user_id AND d.revoked_at IS NULL AND d.expires_at > @now AND d.dev = 0 AND d.display_room_id IS NULL;

-- name: HandoffOwner :one
SELECT user_id FROM handoffs WHERE token_hash = @token_hash AND used_at IS NULL;

-- name: ClaimHandoff :one
UPDATE handoffs SET used_at = @now WHERE token_hash = @token_hash AND used_at IS NULL
RETURNING id, user_id, device_id, expires_at;

-- name: DeleteStaleHandoffs :exec
DELETE FROM handoffs WHERE expires_at <= @before;

-- name: ResolveJoinRequest :exec
UPDATE join_requests SET status = 'approved', decided_at = @now, decided_by = @decided_by
WHERE room_id = @room_id AND user_id = @user_id AND status = 'pending';

-- name: CountPendingJoinRequests :one
SELECT count(*) FROM join_requests WHERE user_id = @user_id AND status = 'pending' AND created_at > @since;

-- name: CancelJoinRequest :exec
UPDATE join_requests SET status = 'denied', decided_at = @now, decided_by = @decided_by
WHERE room_id = @room_id AND user_id = @user_id AND status = 'pending';
