-- name: GetRoomTimeZone :one
SELECT time_zone FROM rooms WHERE id = ?;

-- name: SetRoomTimeZone :exec
UPDATE rooms SET time_zone = @time_zone WHERE id = @id;

-- name: ListRoomPolicies :many
SELECT role, permission, policy FROM room_policies WHERE room_id = ? ORDER BY role, permission;

-- name: UpsertRoomPolicy :exec
INSERT INTO room_policies (room_id, role, permission, policy) VALUES (@room_id, @role, @permission, @policy)
ON CONFLICT (room_id, role, permission) DO UPDATE SET policy = excluded.policy;

-- name: DeleteRoomPolicy :exec
DELETE FROM room_policies WHERE room_id = @room_id AND role = @role AND permission = @permission;

-- name: ListMemberPolicies :many
SELECT user_id, permission, policy FROM member_policies WHERE room_id = ? ORDER BY user_id, permission;

-- name: ListUserPolicies :many
SELECT permission, policy FROM member_policies WHERE room_id = @room_id AND user_id = @user_id ORDER BY permission;

-- name: UpsertMemberPolicy :exec
INSERT INTO member_policies (room_id, user_id, permission, policy) VALUES (@room_id, @user_id, @permission, @policy)
ON CONFLICT (room_id, user_id, permission) DO UPDATE SET policy = excluded.policy;

-- name: DeleteMemberPolicy :exec
DELETE FROM member_policies WHERE room_id = @room_id AND user_id = @user_id AND permission = @permission;

-- name: ListQuotaUses :many
SELECT user_id, permission, at FROM quota_uses WHERE room_id = @room_id AND at > @since ORDER BY at;

-- name: InsertQuotaUse :exec
INSERT INTO quota_uses (room_id, user_id, permission, at) VALUES (@room_id, @user_id, @permission, @at);

-- name: PruneQuotaUses :exec
DELETE FROM quota_uses WHERE room_id = @room_id AND at <= @before;
