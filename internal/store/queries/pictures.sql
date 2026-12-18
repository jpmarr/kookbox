-- name: UpsertUserPicture :exec
INSERT INTO user_pictures (user_id, hash, mime, data, updated_at)
VALUES (@user_id, @hash, @mime, @data, @updated_at)
ON CONFLICT (user_id) DO UPDATE SET hash = excluded.hash, mime = excluded.mime, data = excluded.data,
    updated_at = excluded.updated_at;

-- name: DeleteUserPicture :execrows
DELETE FROM user_pictures WHERE user_id = ?;

-- name: GetPictureByHash :one
SELECT mime, data FROM user_pictures WHERE hash = ? LIMIT 1;

-- name: SetUserAvatar :exec
UPDATE users SET avatar = @avatar WHERE id = @id;
