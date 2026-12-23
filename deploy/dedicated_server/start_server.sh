#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "${SCRIPT_DIR}/server.env" ]; then
  set -a
  # shellcheck disable=SC1091
  source "${SCRIPT_DIR}/server.env"
  set +a
fi

PORT="${PORT:-7777}"
MAX_PLAYERS="${MAX_PLAYERS:-8}"
ROOM_ID="${ROOM_ID:-VS-PUBLIC-01}"
SERVER_NAME="${SERVER_NAME:-VECTOR STRIKE ARENA}"
PUBLIC_ADDRESS="${PUBLIC_ADDRESS:-0.0.0.0}"
SERVER_BIN="${SERVER_BIN:-${SCRIPT_DIR}/../../build/server/vector_strike_server.x86_64}"

if [ ! -x "${SERVER_BIN}" ]; then
  echo "ERROR: Dedicated server binary not found or not executable at: ${SERVER_BIN}" >&2
  exit 1
fi

echo "[VECTOR STRIKE] Starting headless dedicated server '${SERVER_NAME}' on UDP ${PORT} (public=${PUBLIC_ADDRESS}, max=${MAX_PLAYERS}, room=${ROOM_ID})..."
exec "${SERVER_BIN}" --headless -- --server --port="${PORT}" --max-players="${MAX_PLAYERS}" --room-id="${ROOM_ID}" --server-name="${SERVER_NAME}" --public-address="${PUBLIC_ADDRESS}"
