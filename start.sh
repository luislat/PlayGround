#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"

run_timed() {
  local label="$1"
  shift
  echo "[start] $label"
  /usr/bin/time -p "$@"
}

run_timed "prepare static output" mkdir -p dist
run_timed "build static app" bash -c 'cp -f "$1/index.html" "$1/dist/index.html"' _ "$PROJECT_DIR"

METADATA_DIR="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}"
run_timed "write deployment metadata" bash -c 'mkdir -p "$1"; printf '{"project":"%s","directory":"%s"}\n' "$2" "$2/dist" > "$1/deployment-output.json"' _ "$METADATA_DIR" "$PROJECT_DIR"

PORT="${PORT:-3000}"
export PORT
run_timed "serve static app on port $PORT" python3 -m http.server "$PORT" --directory "$PROJECT_DIR/dist" --bind 0.0.0.0
