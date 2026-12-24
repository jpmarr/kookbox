-- name: ListRoomSpeakers :many
SELECT r.slug, s.uuid, s.name, s.addr FROM room_speakers s JOIN rooms r ON r.id = s.room_id;

-- name: SetRoomSpeaker :exec
INSERT INTO room_speakers (room_id, uuid, name, addr) VALUES (@room_id, @uuid, @name, @addr)
ON CONFLICT (room_id) DO UPDATE SET uuid = excluded.uuid, name = excluded.name, addr = excluded.addr;

-- name: ClearRoomSpeaker :exec
DELETE FROM room_speakers WHERE room_id = ?;
