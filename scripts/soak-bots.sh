#!/usr/bin/env bash
# Usage: scripts/soak-bots.sh <kookbox-binary> <kookbot-binary> [kookbot flags...]
# Runs kookbot against a throwaway server with dev auth and a generated library. Output goes to $SOAK_OUT.
set -euo pipefail

server=${1:?usage: soak-bots.sh <kookbox-binary> <kookbot-binary> [kookbot flags...]}
bot=${2:?usage: soak-bots.sh <kookbox-binary> <kookbot-binary> [kookbot flags...]}
shift 2
port=${SOAK_PORT:-18090}
pprof_port=${SOAK_PPROF_PORT:-18091}
tracks=${SOAK_TRACKS:-60}
out=${SOAK_OUT:-soak-out}
FFMPEG=${KOOKBOX_FFMPEG:-ffmpeg}
while IFS= read -r var; do unset "$var"; done < <(compgen -e | grep '^KOOKBOX_' || true)

command -v "$FFMPEG" >/dev/null || { echo "soak-bots: $FFMPEG is required" >&2; exit 2; }
mkdir -p "$out"
out=$(cd "$out" && pwd)
work=$(mktemp -d)
pid=
cleanup() {
	if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
		kill "$pid" 2>/dev/null || true
		wait "$pid" 2>/dev/null || true
	fi
	rm -rf "$work"
}
trap cleanup EXIT

words=(amber brass cedar delta ember fable grove harbor indigo juniper kestrel lumen)
echo "soak-bots: generating $tracks tracks"
for i in $(seq 1 "$tracks"); do
	album=$(( (i - 1) % 8 ))
	word=${words[$(( i % ${#words[@]} ))]}
	dir="$work/music/Kookbot Band $album/Kookbot Album $album"
	mkdir -p "$dir"
	"$FFMPEG" -nostdin -hide_banner -loglevel error -y \
		-f lavfi -i "sine=frequency=$((200 + i * 7)):sample_rate=44100:duration=$((20 + i % 26))" \
		-c:a libmp3lame -b:a 32k -ac 1 -id3v2_version 3 \
		-metadata title="Kookbot $word $i" -metadata artist="Kookbot Band $album" \
		-metadata album_artist="Kookbot Band $album" -metadata album="Kookbot Album $album" -metadata track="$i" \
		"$dir/$(printf '%03d' "$i").mp3"
done

KOOKBOX_ADDR="127.0.0.1:$port" KOOKBOX_NAME_SERVICE=off KOOKBOX_PUBLIC_URL="http://127.0.0.1:$port" KOOKBOX_DATA="$work/data" \
	KOOKBOX_MUSIC="$work/music" KOOKBOX_DEV_AUTH=1 KOOKBOX_PPROF_ADDR="127.0.0.1:$pprof_port" \
	KOOKBOX_FFMPEG="$FFMPEG" GORACE="halt_on_error=1 exitcode=66" \
	"$server" >"$out/server.log" 2>&1 &
pid=$!

status=0
"$bot" -url "http://127.0.0.1:$port" -profile-url "http://127.0.0.1:$pprof_port" -out "$out" "$@" || status=$?

if ! kill -0 "$pid" 2>/dev/null; then
	server_status=0
	wait "$pid" || server_status=$?
	pid=
	echo "soak-bots: FAIL: kookbox exited during the run (status $server_status)"
	status=1
else
	kill "$pid"
	server_status=0
	wait "$pid" || server_status=$?
	pid=
	if [ "$server_status" -ne 0 ]; then
		echo "soak-bots: FAIL: kookbox exited with status $server_status on shutdown"
		status=1
	fi
fi
if grep -nE 'WARNING: DATA RACE|^panic:|room handler panicked|room handler failed' "$out/server.log"; then
	echo "soak-bots: FAIL: server log shows a race, panic or room handler failure"
	status=1
fi
if [ "$status" -ne 0 ]; then
	grep -n 'level=ERROR' "$out/server.log" | tail -n 20 || true
	tail -n 50 "$out/server.log"
fi
exit "$status"
