#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

APP_BIN="$SCRIPT_DIR/target/release/bin/main"
PATTERNS=(
  "$APP_BIN"
  "$SCRIPT_DIR/start.sh"
  "./start.sh"
  "cjpm run"
)

stop_matching_processes() {
  local pattern="$1"
  local pids=""

  pids="$(pgrep -f "$pattern" || true)"
  if [[ -z "$pids" ]]; then
    return 0
  fi

  echo "Stopping processes matching: $pattern"
  while read -r pid; do
    [[ -z "$pid" ]] && continue
    kill "$pid" >/dev/null 2>&1 || true
  done <<< "$pids"

  sleep 1

  pids="$(pgrep -f "$pattern" || true)"
  if [[ -n "$pids" ]]; then
    echo "Force stopping remaining processes matching: $pattern"
    while read -r pid; do
      [[ -z "$pid" ]] && continue
      kill -9 "$pid" >/dev/null 2>&1 || true
    done <<< "$pids"
  fi
}

for pattern in "${PATTERNS[@]}"; do
  stop_matching_processes "$pattern"
done

echo "Stopping Docker services (MinIO + OpenGauss)..."
sudo docker-compose down --remove-orphans || true

echo
if pgrep -f "$APP_BIN" >/dev/null 2>&1; then
  echo "Warning: application process is still running."
else
  echo "Application processes stopped."
fi

if sudo docker ps --format '{{.Names}}' | grep -E '^cdrive-(db|minio)$' >/dev/null 2>&1; then
  echo "Warning: some Docker services are still running."
else
  echo "Docker services stopped."
fi

echo "CDrive shutdown complete."
