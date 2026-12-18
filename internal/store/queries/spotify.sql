-- name: GetSpotifyAccount :one
SELECT * FROM spotify_account WHERE id = 1;

-- name: LinkSpotifyAccount :execrows
UPDATE spotify_account
SET refresh_token = @refresh_token, scope = @scope, linked_by = @linked_by, consented_at = @consented_at,
    linked_client_id = @linked_client_id, relink_needed = 0, quota_until = 0, generation = generation + 1
WHERE id = 1 AND generation = @generation;

-- name: StoreSpotifyRefresh :execrows
UPDATE spotify_account SET refresh_token = @refresh_token, scope = @scope, linked_client_id = @linked_client_id
WHERE id = 1 AND generation = @generation AND refresh_token IS NOT NULL;

-- name: MarkSpotifyRelink :exec
UPDATE spotify_account SET relink_needed = 1 WHERE id = 1 AND generation = @generation;

-- name: SetSpotifyQuotaUntil :execrows
UPDATE spotify_account SET quota_until = @quota_until WHERE id = 1 AND generation = @generation;

-- name: UnlinkSpotifyAccount :one
UPDATE spotify_account
SET generation = generation + 1, refresh_token = NULL, scope = '', linked_by = NULL, consented_at = NULL,
    relink_needed = 0, quota_until = 0
WHERE id = 1
RETURNING generation;

-- name: SetSpotifyClientID :exec
UPDATE spotify_account SET client_id = @client_id WHERE id = 1;

-- name: ClearRoomSpotifyDevices :exec
UPDATE room_spotify SET enabled = 0, device_id = '', device_name = '';

-- name: AckSpotifyTerms :exec
UPDATE spotify_account SET terms_ack = @terms_ack WHERE id = 1;

-- name: InsertSpotifyPending :exec
INSERT INTO spotify_oauth_pending (state, verifier, user_id, device_id, generation, created_at)
VALUES (@state, @verifier, @user_id, @device_id, @generation, @created_at);

-- name: TakeSpotifyPending :one
DELETE FROM spotify_oauth_pending WHERE state = @state RETURNING *;

-- name: PruneSpotifyPending :exec
DELETE FROM spotify_oauth_pending WHERE created_at < @before;

-- name: DeleteSpotifyPending :exec
DELETE FROM spotify_oauth_pending;

-- name: GetRoomSpotify :one
SELECT * FROM room_spotify WHERE room_id = @room_id;

-- name: ListRoomSpotify :many
SELECT * FROM room_spotify ORDER BY room_id;

-- name: UpsertRoomSpotify :exec
INSERT INTO room_spotify (room_id, device_id, device_name, enabled, venue_use)
VALUES (@room_id, @device_id, @device_name, @enabled, @venue_use)
ON CONFLICT (room_id) DO UPDATE SET
    device_id = excluded.device_id, device_name = excluded.device_name,
    enabled = excluded.enabled, venue_use = excluded.venue_use;

-- name: DisableOtherRoomSpotify :exec
UPDATE room_spotify SET enabled = 0 WHERE room_id != @room_id AND enabled = 1;

-- name: DisableTrackAutoplay :exec
UPDATE tracks SET autoplay = 0 WHERE id = @id;
