#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
IMAGE_NAME="${IMAGE_NAME:-idevicerestoremacfix:latest}"
BASE_IMAGE="${BASE_IMAGE:-docker.io/debian:testing}"

BUILD_CONTAINER=""
RUNTIME_CONTAINER=""
TRANSFER_DIR=""

REPOS=(
  libplist
  libimobiledevice-glue
  libusbmuxd
  libirecovery
  libtatsu
  libimobiledevice
  usbmuxd
)

cleanup() {
  if [[ -n "$BUILD_CONTAINER" ]]; then
    buildah rm "$BUILD_CONTAINER" >/dev/null 2>&1 || true
  fi
  if [[ -n "$RUNTIME_CONTAINER" ]]; then
    buildah rm "$RUNTIME_CONTAINER" >/dev/null 2>&1 || true
  fi
  if [[ -n "$TRANSFER_DIR" && -d "$TRANSFER_DIR" ]]; then
    rm -rf "$TRANSFER_DIR"
  fi
}

trap cleanup EXIT

echo "=== Stage 1: Build container ==="
BUILD_CONTAINER="$(buildah from "$BASE_IMAGE")"

buildah run "$BUILD_CONTAINER" -- apt-get update
buildah run "$BUILD_CONTAINER" -- apt-get install -y --no-install-recommends \
  build-essential \
  git \
  autoconf \
  automake \
  libtool \
  pkg-config \
  ca-certificates \
  curl \
  libusb-1.0-0-dev \
  libssl-dev \
  libcurl4-openssl-dev \
  libzip-dev \
  libreadline-dev \
  zlib1g-dev

for repo in "${REPOS[@]}"; do
  echo "=== Building $repo ==="
  buildah run "$BUILD_CONTAINER" -- git clone --depth 1 \
    "https://github.com/libimobiledevice/${repo}.git" "/src/${repo}"
  buildah run "$BUILD_CONTAINER" -- /bin/sh -c \
    "cd /src/${repo} && ./autogen.sh --prefix=/usr/local && make -j\$(nproc) && make install && ldconfig"
done

TRANSFER_DIR="$(mktemp -d)"
LOCAL_TAR="$TRANSFER_DIR/idevicerestoremacfix.tar"
tar --exclude=.git -C "$REPO_ROOT" -cf "$LOCAL_TAR" .

buildah copy "$BUILD_CONTAINER" "$LOCAL_TAR" /tmp/idevicerestoremacfix.tar
buildah run "$BUILD_CONTAINER" -- mkdir -p /src/idevicerestoremacfix
buildah run "$BUILD_CONTAINER" -- tar -xf /tmp/idevicerestoremacfix.tar -C /src/idevicerestoremacfix
buildah run "$BUILD_CONTAINER" -- /bin/sh -c \
  "cd /src/idevicerestoremacfix && ./autogen.sh --prefix=/usr/local && make -j\$(nproc) && make install && ldconfig"

echo "=== Stage 2: Runtime container ==="
RUNTIME_CONTAINER="$(buildah from "$BASE_IMAGE")"

buildah run "$RUNTIME_CONTAINER" -- apt-get update
buildah run "$RUNTIME_CONTAINER" -- apt-get install -y --no-install-recommends \
  libusb-1.0-0 \
  libssl3 \
  libcurl4t64 \
  libzip5 \
  libreadline8t64
buildah run "$RUNTIME_CONTAINER" -- apt-get clean
buildah run "$RUNTIME_CONTAINER" -- rm -rf /var/lib/apt/lists/*

LOCAL_RUNTIME_TAR="$TRANSFER_DIR/usr-local.tar"
buildah run "$BUILD_CONTAINER" -- tar -cf - -C /usr/local lib bin > "$LOCAL_RUNTIME_TAR"
buildah copy "$RUNTIME_CONTAINER" "$LOCAL_RUNTIME_TAR" /tmp/usr-local.tar
buildah run "$RUNTIME_CONTAINER" -- tar -xf /tmp/usr-local.tar -C /usr/local
buildah run "$RUNTIME_CONTAINER" -- rm -f /tmp/usr-local.tar
buildah run "$RUNTIME_CONTAINER" -- ldconfig

buildah config --env LD_LIBRARY_PATH=/usr/local/lib "$RUNTIME_CONTAINER"
buildah config --env PATH=/usr/local/bin:/usr/bin:/bin "$RUNTIME_CONTAINER"
buildah config --author "Abubakar-Waheed" "$RUNTIME_CONTAINER"
buildah config --label "description=idevicerestoremacfix container image with patched Apple Silicon restore handoff logic" "$RUNTIME_CONTAINER"

buildah commit "$RUNTIME_CONTAINER" "$IMAGE_NAME" >/dev/null
RUNTIME_CONTAINER=""

echo ""
echo "Built image: $IMAGE_NAME"
