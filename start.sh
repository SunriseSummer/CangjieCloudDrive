#!/usr/bin/env bash

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

export CANGJIE_STDX_PATH="${CANGJIE_STDX_PATH:-$SCRIPT_DIR/stdx-1.1.0.1/dynamic/stdx}"
export LD_LIBRARY_PATH="$CANGJIE_STDX_PATH:$SCRIPT_DIR/target/release/s3client:$SCRIPT_DIR/target/release/opengauss@cangjie_tpc:${LD_LIBRARY_PATH:-}"

wait_for_http() {
	local url="$1"
	local name="$2"
	local retries=30

	for _ in $(seq 1 "$retries"); do
		if curl -fsS "$url" >/dev/null 2>&1; then
			echo "$name is ready."
			return 0
		fi
		sleep 1
	done

	echo "Timed out waiting for $name: $url"
	exit 1
}

wait_for_tcp() {
	local host="$1"
	local port="$2"
	local name="$3"
	local retries=30

	for _ in $(seq 1 "$retries"); do
		if python3 - <<PY >/dev/null 2>&1
import socket
s = socket.socket()
s.settimeout(1)
try:
		s.connect(("$host", $port))
finally:
		s.close()
PY
		then
			echo "$name is ready."
			return 0
		fi
		sleep 1
	done

	echo "Timed out waiting for $name on $host:$port"
	exit 1
}

wait_for_opengauss_sql() {
	local retries=60

	for _ in $(seq 1 "$retries"); do
		if sudo docker logs cdrive-db 2>&1 | grep -q "server started"; then
			echo "OpenGauss SQL is ready."
			return 0
		fi
		sleep 1
	done

	echo "Timed out waiting for OpenGauss SQL readiness"
	exit 1
}

# ========== Start Docker Services ==========
echo "Starting Docker services (MinIO + OpenGauss)..."
sudo docker-compose up -d

echo "Waiting for services to be ready..."
wait_for_http "http://127.0.0.1:9000/minio/health/live" "MinIO"
wait_for_tcp "127.0.0.1" "15433" "OpenGauss"
wait_for_opengauss_sql

# ========== Build & Run ==========
BUILD_LOG="$SCRIPT_DIR/target/release/.build-logs/cdrive-start.log"
APP_BIN="$SCRIPT_DIR/target/release/bin/main"

if [ ! -x "$APP_BIN" ] || [ "${CDRIVE_FORCE_BUILD:-false}" = "true" ]; then
	echo "Building CDrive (first build may take a while)..."
	mkdir -p "$(dirname "$BUILD_LOG")"
	if ! cjpm build >"$BUILD_LOG" 2>&1; then
		echo "Build failed. Last 80 lines from $BUILD_LOG:"
		tail -n 80 "$BUILD_LOG"
		exit 1
	fi
	echo "Build completed. Full build log: $BUILD_LOG"
else
	echo "Using existing build: $APP_BIN"
fi

echo ""
echo "Starting CDrive application..."
echo "================================"
echo "CDrive will keep running in the foreground after startup. Press Ctrl+C to stop."
exec "$APP_BIN"
