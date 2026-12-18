#!/bin/sh
# Runs the Chromium half in the pinned Playwright image so its goldens match CI.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
version=$(sed -n 's/.*"@playwright\/test": "\([0-9.]*\)".*/\1/p' "$here/package.json")
image="mcr.microsoft.com/playwright:v${version}-noble"
exec docker run --rm --platform linux/arm64 --ipc=host \
  --user "$(id -u):$(id -g)" -e HOME=/tmp --tmpfs /tmp:exec,size=2g \
  -e UPDATE_GOLDENS="${UPDATE_GOLDENS:-0}" -e CI="${CI:-}" \
  -v "$here/..:/client" \
  -w /client/visual "$image" \
  sh -c 'npm ci --no-audit --no-fund --loglevel=error && npx playwright test --project=chromium'
