#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
PREFIX="${PREFIX:-$HOME/.local/idevicerestoremacfix}"
BUILD_DIR="${BUILD_DIR:-$REPO_ROOT/.build-stack}"
SRC_DIR="$BUILD_DIR/src"
WORK_DIR="$BUILD_DIR/work"
JOBS="${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)}"

REPOS=(
  libplist
  libimobiledevice-glue
  libusbmuxd
  libirecovery
  libtatsu
  libimobiledevice
  usbmuxd
)

clone_or_update() {
  local repo="$1"
  local repo_dir="$SRC_DIR/$repo"

  if [[ -d "$repo_dir/.git" ]]; then
    git -C "$repo_dir" fetch --depth 1 origin HEAD
    git -C "$repo_dir" reset --hard FETCH_HEAD
  else
    git clone --depth 1 "https://github.com/libimobiledevice/${repo}.git" "$repo_dir"
  fi
}

build_repo_copy() {
  local name="$1"
  local source_dir="$2"
  local work_dir="$WORK_DIR/$name"

  rm -rf "$work_dir"
  mkdir -p "$work_dir"
  tar --exclude=.git -C "$source_dir" -cf - . | tar -C "$work_dir" -xf -

  (
    cd "$work_dir"
    ./autogen.sh --prefix="$PREFIX"
    make -j"$JOBS"
    make install
  )
}

mkdir -p "$PREFIX" "$SRC_DIR" "$WORK_DIR"

export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig:$PREFIX/lib64/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
export LD_LIBRARY_PATH="$PREFIX/lib:$PREFIX/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export PATH="$PREFIX/bin${PATH:+:$PATH}"

echo "Building dependency stack into $PREFIX"
echo "Temporary sources/builds live under $BUILD_DIR"

for repo in "${REPOS[@]}"; do
  echo ""
  echo "=== Syncing $repo ==="
  clone_or_update "$repo"
  echo "=== Building $repo ==="
  build_repo_copy "$repo" "$SRC_DIR/$repo"
done

echo ""
echo "=== Building local idevicerestore fork ==="
build_repo_copy "idevicerestoremacfix" "$REPO_ROOT"

cat <<EOF

Build complete.

To use the installed stack in your current shell:
  source "$REPO_ROOT/scripts/use-prefix.sh" "$PREFIX"

Installed binaries:
  $PREFIX/bin
EOF
