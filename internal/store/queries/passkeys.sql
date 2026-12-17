-- name: InsertPasskey :exec
INSERT INTO passkeys (id, user_id, credential_id, public_key, attestation_type, attestation_format, aaguid, sign_count, flags, transports, name, created_at)
VALUES (@id, @user_id, @credential_id, @public_key, @attestation_type, @attestation_format, @aaguid, @sign_count, @flags, @transports, @name, @created_at);

-- name: ListUserPasskeys :many
SELECT * FROM passkeys WHERE user_id = @user_id ORDER BY created_at;

-- name: CountUserPasskeys :one
SELECT count(*) FROM passkeys WHERE user_id = @user_id;

-- name: UsePasskey :one
UPDATE passkeys SET sign_count = @sign_count, flags = @flags, last_used_at = @now
WHERE credential_id = @credential_id AND user_id = @user_id
RETURNING id;

-- name: RenamePasskey :execrows
UPDATE passkeys SET name = @name WHERE id = @id AND user_id = @user_id;

-- name: DeletePasskey :execrows
DELETE FROM passkeys WHERE id = @id AND user_id = @user_id;

-- name: SetDevicePasskey :exec
UPDATE devices SET passkey_id = @passkey_id WHERE id = @id;
