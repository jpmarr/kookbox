#!/bin/sh
# Usage: scripts/docker-smoke.sh <image>
set -eu

image=${1:?usage: docker-smoke.sh <image>}
port=${SMOKE_PORT:-18090}
base="http://127.0.0.1:$port"
name="kookbox-smoke-$$"

docker run -d --name "$name" -p "127.0.0.1:$port:8080" -e KOOKBOX_NAME_SERVICE=off -e KOOKBOX_PUBLIC_URL="$base" "$image" >/dev/null
trap 'docker rm -fv "$name" >/dev/null 2>&1 || true' EXIT

fail() { echo "FAIL: $*"; docker logs "$name" 2>&1 | tail -50; exit 1; }

i=0
until [ "$(docker inspect -f '{{.State.Health.Status}}' "$name")" = healthy ]; do
	[ "$(docker inspect -f '{{.State.Running}}' "$name")" = true ] || fail "container exited"
	i=$((i + 1))
	[ "$i" -lt 60 ] || fail "container never became healthy"
	sleep 1
done
echo "ok   container healthy"

curl -fsS --max-time 10 "$base/healthz" | grep -q '"status":"ok"' || fail "/healthz"
echo "ok   /healthz"
for path in / /display; do
	curl -fsS --max-time 10 "$base$path" | grep -q flutter_bootstrap.js || fail "$path is not the Flutter shell"
	echo "ok   $path"
done

[ "$(docker exec "$name" id -u)" = 10001 ] || fail "not running as uid 10001"
echo "ok   runs as uid 10001"
docker exec "$name" ffmpeg -hide_banner -version >/dev/null || fail "ffmpeg missing"
echo "ok   ffmpeg present"
dest=$(docker exec "$name" kookbox admin backup) || fail "admin backup"
docker exec "$name" test -s "$dest" || fail "backup $dest is empty"
echo "ok   admin backup -> $dest"

echo "docker smoke test passed"
