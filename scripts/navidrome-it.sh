#!/usr/bin/env bash
# Runs the Subsonic integration tests against a throwaway Navidrome 0.65 container.
set -euo pipefail

IMAGE="navidrome/navidrome:0.65.0@sha256:9e53a54af883627d7c4ca54a7a11c804e4b89844544eb715656fa93badce0ce4"
FFMPEG="${KOOKBOX_FFMPEG:-ffmpeg}"

for bin in docker curl jq "$FFMPEG"; do
	command -v "$bin" >/dev/null || { echo "navidrome-it: $bin is required" >&2; exit 1; }
done

work="$(mktemp -d)"
name="kookbox-navidrome-it-$$"
cleanup() {
	docker rm -f "$name" >/dev/null 2>&1 || true
	rm -rf "$work"
}
trap cleanup EXIT

music="$work/music"
mkdir -p "$music/Kookbox Tone/Sines" "$music/Kookbox Noise/Hiss"
ff() { "$FFMPEG" -nostdin -hide_banner -loglevel error -y "$@"; }

ff -f lavfi -i color=c=orange:s=320x320:d=1 -frames:v 1 "$work/cover.png"
for n in 1 2 3; do
	isrc=()
	[ "$n" = 1 ] && isrc=(-metadata TSRC=GBKBX2600001)
	ff -f lavfi -i "sine=frequency=$((300 + n * 100)):sample_rate=44100:duration=$((3 + n))" -i "$work/cover.png" \
		-map 0:a -map 1:v -c:a libmp3lame -b:a 192k -c:v png -disposition:v attached_pic -id3v2_version 3 -ac 2 \
		-metadata title="Sine $n" -metadata artist="Kookbox Tone" -metadata album_artist="Kookbox Tone" \
		-metadata album="Sines" -metadata track="$n" -metadata disc=1 -metadata date=2026 ${isrc[@]+"${isrc[@]}"} \
		"$music/Kookbox Tone/Sines/0$n Sine $n.mp3"
done
for n in 1 2; do
	ff -f lavfi -i "anoisesrc=color=pink:sample_rate=48000:duration=5:amplitude=0.2" -ac 2 \
		-metadata title="Hiss $n" -metadata artist="Kookbox Noise" -metadata album_artist="Kookbox Noise" \
		-metadata album="Hiss" -metadata tracknumber="$n" -metadata date=2025 \
		"$music/Kookbox Noise/Hiss/0$n Hiss $n.flac"
done
ff -f lavfi -i "sine=frequency=660:sample_rate=44100:duration=4" -c:a aac -ac 2 \
	-metadata title="Hiss M4A" -metadata artist="Kookbox Noise" -metadata album_artist="Kookbox Noise" \
	-metadata album="Hiss" -metadata track=3 -metadata date=2025 "$music/Kookbox Noise/Hiss/03 Hiss M4A.m4a"
chmod -R a+rX "$music"

docker run -d --name "$name" -p 127.0.0.1::4533 -v "$music:/music:ro" \
	-e ND_SCANNER_SCANONSTARTUP=true -e ND_LOGLEVEL=warn "$IMAGE" >/dev/null
port="$(docker port "$name" 4533/tcp | head -1 | sed 's/.*://')"
base="http://127.0.0.1:$port"

for _ in $(seq 120); do
	curl -fsS "$base/ping" >/dev/null 2>&1 && break
	sleep 0.5
done
curl -fsS "$base/ping" >/dev/null

alnum() { (LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom || true) | head -c "$1"; }
password="$(alnum 24)"
key="nds_$(alnum 22)"
json() { curl -fsS -H 'Content-Type: application/json' "$@"; }

json -X POST "$base/auth/createAdmin" -d "{\"username\":\"admin\",\"password\":\"$password\"}" >/dev/null
jwt="$(json -X POST "$base/auth/login" -d "{\"username\":\"admin\",\"password\":\"$password\"}" | jq -r .token)"
curl -fsS "$base/rest/ping.view?u=admin&p=$password&v=1.16.1&c=kookbox-it&f=json" >/dev/null
player="$(curl -fsS -H "x-nd-authorization: Bearer $jwt" "$base/api/player" | jq -c '.[0]')"
id="$(jq -r .id <<<"$player")"
jq --arg k "$key" '.apiKey = $k' <<<"$player" |
	json -X PUT -H "x-nd-authorization: Bearer $jwt" "$base/api/player/$id" -d @- >/dev/null

status() { curl -fsS "$base/rest/getScanStatus.view?apiKey=$key&v=1.16.1&c=kookbox-it&f=json"; }
[ "$(status | jq -r '."subsonic-response".status')" = ok ] || { echo "navidrome-it: API key rejected" >&2; exit 1; }
for _ in $(seq 120); do
	s="$(status | jq -r '."subsonic-response".scanStatus | "\(.scanning) \(.count)"')"
	[ "$s" = "false 6" ] && break
	sleep 0.5
done
[ "$s" = "false 6" ] || { echo "navidrome-it: scan did not finish (scanning count: $s)" >&2; exit 1; }

export KOOKBOX_NAVIDROME_URL="$base" KOOKBOX_NAVIDROME_API_KEY="$key" KOOKBOX_REQUIRE_NAVIDROME=1
go test -race -count=1 -v -run Navidrome ./internal/source/subsonic/ ./cmd/kookbox/
