#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

run_timed() {
  local label="$1"
  shift
  echo "[start] $label"
  /usr/bin/time -p "$@"
}

run_timed "prepare static output" mkdir -p dist
run_timed "copy index.html" cp -f index.html dist/index.html

if [[ -n "${OPENCODE_WEB_DIR:-}" ]]; then
  run_timed "write deployment metadata" bash -c 'mkdir -p "$1"; printf '{"project":"%s","directory":"%s"}' "$2" "$2/dist" > "$1/deployment-output.json"' _ "$OPENCODE_WEB_DIR" "$PWD"
fi

PORT="${PORT:-3000}"
export PORT
run_timed "serve static app on port $PORT" python3 -m http.server "$PORT" --directory dist --bind 0.0.0.0
