#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 /absolute/path/to/Restore.ipsw [idevicerestore args...]"
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
IMAGE_NAME="${IMAGE_NAME:-idevicerestoremacfix:latest}"
SOCKET_DIR="${USBMUXD_SOCKET_DIR:-/var/run/usbmuxd}"
LOG_DIR="${LOG_DIR:-$REPO_ROOT/restore-logs}"
DEFAULT_TIMEOUT_MS="${IDEVICERESTORE_DFU_RECONNECT_TIMEOUT_MS:-60000}"

INPUT_PATH="$1"
shift

IPSW_DIR="$(cd "$(dirname "$INPUT_PATH")" && pwd)"
IPSW_PATH="$IPSW_DIR/$(basename "$INPUT_PATH")"

if [[ ! -f "$IPSW_PATH" ]]; then
  echo "IPSW not found: $IPSW_PATH"
  exit 1
fi

if [[ ! -d "$SOCKET_DIR" ]]; then
  echo "usbmuxd socket directory not found: $SOCKET_DIR"
  exit 1
fi

mkdir -p "$LOG_DIR"

podman run --rm -it --privileged \
  -v /dev/bus/usb:/dev/bus/usb \
  -v "$SOCKET_DIR":"$SOCKET_DIR":z \
  -v "$IPSW_DIR":"$IPSW_DIR":ro,z \
  -v "$LOG_DIR":/work/logs:Z \
  -e IDEVICERESTORE_DFU_RECONNECT_TIMEOUT_MS="$DEFAULT_TIMEOUT_MS" \
  "$IMAGE_NAME" \
  idevicerestore -d --logfile=/work/logs/idevicerestore.log "$@" "$IPSW_PATH"
