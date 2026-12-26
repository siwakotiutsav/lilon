#!/usr/bin/env bash
# Builds a native macOS .dmg installer disk image with LILON.app + /Applications shortcut
set -euo pipefail

VERSION="${1:?Usage: build_dmg.sh <semver>}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PRODUCTS_DIR="$REPO_ROOT/build/macos/Build/Products/Release"
STAGE_DIR="$REPO_ROOT/build/dmg_stage"
OUT_DIR="$REPO_ROOT/release_assets"
OUT_DMG="$OUT_DIR/lilon-v${VERSION}-macos.dmg"

APP_SRC="$(find "$PRODUCTS_DIR" -maxdepth 1 -name '*.app' -print -quit)"
if [[ -z "$APP_SRC" ]]; then
  echo "ERROR: No .app bundle found in $PRODUCTS_DIR" >&2
  exit 1
fi

rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR" "$OUT_DIR"

# Copy built app bundle as LILON.app and add /Applications symlink for drag-to-install
cp -R "$APP_SRC" "$STAGE_DIR/LILON.app"
ln -s /Applications "$STAGE_DIR/Applications"

rm -f "$OUT_DMG"
hdiutil create \
  -volname "LILON v${VERSION} Installer" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  "$OUT_DMG"

echo "Built native macOS installer: $OUT_DMG"
