#!/bin/sh
# Usage: scripts/smoke.sh <kookbox-binary>
# Starts the binary and checks it serves the embedded Flutter client.
set -eu

bin=${1:?usage: smoke.sh <kookbox-binary>}
port=${SMOKE_PORT:-18089}
base="http://127.0.0.1:$port"
log=$(mktemp)
headers=$(mktemp)

KOOKBOX_ADDR="127.0.0.1:$port" "$bin" >"$log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; rm -f "$log" "$headers"' EXIT

i=0
until curl -fsS "$base/healthz" >/dev/null 2>&1; do
	i=$((i + 1))
	if [ "$i" -ge 50 ]; then
		echo "server did not start"; cat "$log"; exit 1
	fi
	sleep 0.1
done

fail() { echo "FAIL: $*"; exit 1; }

expect() {
	path=$1 status=$2 type=$3
	got=$(curl -sS -D "$headers" -o /dev/null -w '%{http_code} %{content_type}' "$base$path")
	[ "$got" = "$status $type" ] || fail "$path: got '$got', want '$status $type'"
	echo "ok   $path -> $got"
}

header() {
	grep -i "^$1:" "$headers" | tr -d '\r' | sed 's/^[^:]*: //'
}

expect /healthz 200 application/json
curl -fsS "$base/healthz" | grep -q '"status":"ok"' || fail "/healthz body"

for path in / /display; do
	expect "$path" 200 "text/html; charset=utf-8"
	[ "$(header Cross-Origin-Opener-Policy)" = same-origin ] || fail "$path: COOP"
	[ "$(header Cross-Origin-Embedder-Policy)" = credentialless ] || fail "$path: COEP"
	[ "$(header Cache-Control)" = no-cache ] || fail "$path: Cache-Control"
done
curl -fsS "$base/" | grep -q flutter_bootstrap.js || fail "/ is not the Flutter shell"

bootstrap=$(curl -fsS "$base/flutter_bootstrap.js")
wasm=$(printf '%s' "$bootstrap" | grep -oE 'main\.dart\.[0-9a-f]+\.wasm' | head -1)
mjs=$(printf '%s' "$bootstrap" | grep -oE 'main\.dart\.[0-9a-f]+\.mjs' | head -1)
[ -n "$wasm" ] || fail "no hashed wasm entrypoint in flutter_bootstrap.js"
[ -n "$mjs" ] || fail "no hashed mjs entrypoint in flutter_bootstrap.js"

expect "/flutter_bootstrap.js" 200 "text/javascript; charset=utf-8"
expect "/$wasm" 200 application/wasm
expect "/$mjs" 200 "text/javascript; charset=utf-8"
expect /missing.js 404 "text/plain; charset=utf-8"

echo "smoke test passed"
