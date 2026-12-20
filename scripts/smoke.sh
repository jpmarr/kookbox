#!/bin/sh
# Usage: scripts/smoke.sh <kookbox-binary>
set -eu

bin=${1:?usage: smoke.sh <kookbox-binary>}
port=${SMOKE_PORT:-18089}
base="http://127.0.0.1:$port"
log=$(mktemp)
headers=$(mktemp)
data=$(mktemp -d)

KOOKBOX_ADDR="127.0.0.1:$port" KOOKBOX_NAME_SERVICE=off KOOKBOX_PUBLIC_URL="$base" KOOKBOX_DATA="$data" "$bin" >"$log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; rm -rf "$log" "$headers" "$data"' EXIT

fail() { echo "FAIL: $*"; cat "$log"; exit 1; }
alive() { kill -0 "$pid" 2>/dev/null || fail "kookbox exited"; }

i=0
until curl -fsS --max-time 2 "$base/healthz" >/dev/null 2>&1; do
	alive
	i=$((i + 1))
	[ "$i" -lt 50 ] || fail "server did not start"
	sleep 0.1
done
alive

expect() {
	path=$1 status=$2 type=$3
	got=$(curl -sS --max-time 10 -D "$headers" -o /dev/null -w '%{http_code} %{content_type}' "$base$path")
	[ "$got" = "$status $type" ] || fail "$path: got '$got', want '$status $type'"
	echo "ok   $path -> $got"
}

header() {
	grep -i "^$1:" "$headers" | tr -d '\r' | sed 's/^[^:]*: //'
}

expect /healthz 200 application/json
curl -fsS --max-time 10 "$base/healthz" | grep -q '"status":"ok"' || fail "/healthz body"

for path in / /display; do
	expect "$path" 200 "text/html; charset=utf-8"
	[ "$(header Cross-Origin-Opener-Policy)" = same-origin ] || fail "$path: COOP"
	[ "$(header Cross-Origin-Embedder-Policy)" = require-corp ] || fail "$path: COEP"
	[ "$(header Cross-Origin-Resource-Policy)" = same-origin ] || fail "$path: CORP"
	[ "$(header Cache-Control)" = no-cache ] || fail "$path: Cache-Control"
done
curl -fsS --max-time 10 "$base/" | grep -q flutter_bootstrap.js || fail "/ is not the Flutter shell"

bootstrap=$(curl -fsS --max-time 10 "$base/flutter_bootstrap.js")
wasm=$(printf '%s' "$bootstrap" | grep -oE 'main\.dart\.[0-9a-f]+\.wasm' | head -1)
mjs=$(printf '%s' "$bootstrap" | grep -oE 'main\.dart\.[0-9a-f]+\.mjs' | head -1)
[ -n "$wasm" ] || fail "no hashed wasm entrypoint in flutter_bootstrap.js"
[ -n "$mjs" ] || fail "no hashed mjs entrypoint in flutter_bootstrap.js"

expect "/flutter_bootstrap.js" 200 "text/javascript; charset=utf-8"
expect "/$wasm" 200 application/wasm
[ "$(header Cache-Control)" = "public, max-age=31536000, immutable" ] || fail "/$wasm: Cache-Control"
expect "/$mjs" 200 "text/javascript; charset=utf-8"

got=$(curl -sS --max-time 10 -H 'Accept-Encoding: br' -D "$headers" -o /dev/null -w '%{http_code} %{content_type}' "$base/$wasm")
[ "$got" = "200 application/wasm" ] || fail "/$wasm (br): got '$got'"
[ "$(header Content-Encoding)" = br ] || fail "/$wasm: not served brotli-compressed"
[ "$(header Vary)" = Accept-Encoding ] || fail "/$wasm: Vary"
etag=$(header ETag)
[ -n "$etag" ] || fail "/$wasm: no ETag"
echo "ok   /$wasm (br) -> $got"
got=$(curl -sS --max-time 10 -H 'Accept-Encoding: br' -H "If-None-Match: $etag" -o /dev/null -w '%{http_code}' "$base/$wasm")
[ "$got" = 304 ] || fail "/$wasm: If-None-Match got $got"
echo "ok   /$wasm (If-None-Match) -> $got"

got=$(curl -sS --max-time 10 -o /dev/null -w '%{http_code}' -H 'Connection: Upgrade' -H 'Upgrade: websocket' \
	-H 'Sec-WebSocket-Version: 13' -H 'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==' "$base/ws")
[ "$got" = 401 ] || fail "/ws without auth: got $got"
echo "ok   /ws (no auth) -> $got"
expect /missing.js 404 "text/plain; charset=utf-8"

[ -f "$data/kookbox.db" ] || fail "database not created in KOOKBOX_DATA"

alive
echo "smoke test passed"
