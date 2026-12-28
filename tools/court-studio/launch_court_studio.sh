#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

PORT=8765
URL="http://localhost:${PORT}"
echo "Starting MBBL4K Court Studio at ${URL} (Ctrl+C to stop)..."

if command -v open >/dev/null 2>&1; then
  (sleep 0.6 && open "${URL}") &
elif command -v xdg-open >/dev/null 2>&1; then
  (sleep 0.6 && xdg-open "${URL}") &
fi

if command -v python3 >/dev/null 2>&1; then
  exec python3 -m http.server "${PORT}"
elif command -v npx >/dev/null 2>&1; then
  exec npx --yes serve -l "${PORT}" .
else
  echo "Please install python3 or Node.js to serve Court Studio."
  exit 1
fi
