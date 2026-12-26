#!/usr/bin/env bash
# Builds and verifies a native macOS .dmg installer disk image for LILON.
# - If Apple Developer signing/notarization secrets are present, signs with
#   Developer ID + hardened runtime, notarizes via notarytool, and staples.
# - Otherwise applies honest ad-hoc signing (`codesign --force --deep --sign -`)
#   so Apple Silicon (M1-M4) Macs never reject the app as "damaged", and
#   verifies that the .dmg mounts cleanly.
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

cp -R "$APP_SRC" "$STAGE_DIR/LILON.app"
ln -s /Applications "$STAGE_DIR/Applications"

SIGNED_WITH_APPLE_ID="false"
if [[ -n "${MACOS_CERT_P12_BASE64:-}" && -n "${MACOS_CERT_PASSWORD:-}" ]]; then
  echo "Apple Developer certificate detected — signing LILON.app with Developer ID..."
  KEYCHAIN_PATH="$RUNNER_TEMP/lilon-signing.keychain-db"
  CERT_PATH="$RUNNER_TEMP/lilon-cert.p12"
  echo "$MACOS_CERT_P12_BASE64" | base64 --decode > "$CERT_PATH"
  security create-keychain -p "lilon-temp-pw" "$KEYCHAIN_PATH"
  security set-keychain-settings -lut 21600 "$KEYCHAIN_PATH"
  security unlock-keychain -p "lilon-temp-pw" "$KEYCHAIN_PATH"
  security import "$CERT_PATH" -P "$MACOS_CERT_PASSWORD" -A -t cert -f pkcs12 -k "$KEYCHAIN_PATH"
  security list-keychain -d user -s "$KEYCHAIN_PATH"
  IDENTITY=$(security find-identity -v -p codesigning "$KEYCHAIN_PATH" | awk -F'"' '/Developer ID Application/{print $2; exit}')
  if [[ -n "$IDENTITY" ]]; then
    codesign --force --deep --options runtime --timestamp --sign "$IDENTITY" "$STAGE_DIR/LILON.app"
    SIGNED_WITH_APPLE_ID="true"
  else
    echo "Warning: No Developer ID Application identity found; falling back to ad-hoc signing."
  fi
  rm -f "$CERT_PATH"
fi

if [[ "$SIGNED_WITH_APPLE_ID" != "true" ]]; then
  echo "No paid Apple Developer cert configured — applying ad-hoc signing for Apple Silicon compatibility..."
  codesign --force --deep --sign - "$STAGE_DIR/LILON.app"
fi

codesign --verify --deep --strict --verbose=2 "$STAGE_DIR/LILON.app"

rm -f "$OUT_DMG"
hdiutil create \
  -volname "LILON v${VERSION} Installer" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  "$OUT_DMG"

# Optional Apple Notarization + Stapling when all Apple ID secrets are configured
if [[ "$SIGNED_WITH_APPLE_ID" == "true" && -n "${APPLE_ID:-}" && -n "${APPLE_APP_SPECIFIC_PASSWORD:-}" && -n "${APPLE_TEAM_ID:-}" ]]; then
  echo "Submitting $OUT_DMG for Apple notarization..."
  xcrun notarytool submit "$OUT_DMG" \
    --apple-id "$APPLE_ID" \
    --password "$APPLE_APP_SPECIFIC_PASSWORD" \
    --team-id "$APPLE_TEAM_ID" \
    --wait
  xcrun stapler staple "$OUT_DMG"
fi

# Verify the .dmg mounts cleanly and exposes both LILON.app & Applications link
MOUNT_POINT="$(mktemp -d)"
hdiutil attach "$OUT_DMG" -nobrowse -readonly -mountpoint "$MOUNT_POINT"
trap 'hdiutil detach "$MOUNT_POINT" -quiet || true; rmdir "$MOUNT_POINT" 2>/dev/null || true' EXIT
test -d "$MOUNT_POINT/LILON.app"
test -L "$MOUNT_POINT/Applications"
echo "Verified macOS installer mounts cleanly: $OUT_DMG"
