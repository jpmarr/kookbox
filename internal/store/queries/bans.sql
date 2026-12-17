-- name: ListBans :many
SELECT b.user_id, b.track_id, t.source AS track_source, t.source_ref AS track_source_ref, b.until, b.by_user_id
FROM bans b
LEFT JOIN tracks t ON t.id = b.track_id
WHERE b.room_id = @room_id
ORDER BY b.id;

-- name: UpsertUserBan :exec
INSERT INTO bans (room_id, user_id, until, by_user_id, created_at)
VALUES (@room_id, @user_id, @until, @by_user_id, @created_at)
ON CONFLICT (room_id, user_id) WHERE user_id IS NOT NULL
DO UPDATE SET until = excluded.until, by_user_id = excluded.by_user_id, created_at = excluded.created_at;

-- name: UpsertTrackBan :exec
INSERT INTO bans (room_id, track_id, until, by_user_id, created_at)
VALUES (@room_id, @track_id, @until, @by_user_id, @created_at)
ON CONFLICT (room_id, track_id) WHERE track_id IS NOT NULL
DO UPDATE SET until = excluded.until, by_user_id = excluded.by_user_id, created_at = excluded.created_at;

-- name: DeleteUserBan :execrows
DELETE FROM bans WHERE room_id = @room_id AND user_id = @user_id;

-- name: DeleteTrackBan :execrows
DELETE FROM bans WHERE room_id = @room_id AND track_id = @track_id;
