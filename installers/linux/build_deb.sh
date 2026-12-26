#!/usr/bin/env bash
# Builds and verifies a native Debian/Ubuntu .deb installer package for LILON (Linux x64)
set -euo pipefail

VERSION="${1:?Usage: build_deb.sh <semver>}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BUNDLE_DIR="$REPO_ROOT/build/linux/x64/release/bundle"
STAGE_DIR="$REPO_ROOT/build/deb_stage/lilon_${VERSION}_amd64"
OUT_DIR="$REPO_ROOT/release_assets"
OUT_DEB="$OUT_DIR/lilon-v${VERSION}-linux-x64.deb"

if [[ ! -x "$BUNDLE_DIR/spanish_lingo_offline" ]]; then
  echo "ERROR: Compiled Linux binary missing at $BUNDLE_DIR/spanish_lingo_offline" >&2
  exit 1
fi

rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/DEBIAN"
mkdir -p "$STAGE_DIR/opt/lilon"
mkdir -p "$STAGE_DIR/usr/local/bin"
mkdir -p "$STAGE_DIR/usr/share/applications"
mkdir -p "$STAGE_DIR/usr/share/icons/hicolor/512x512/apps"
mkdir -p "$OUT_DIR"

# Copy compiled Flutter Linux bundle (binary + bundled lib/*.so + data/) into /opt/lilon
cp -a "$BUNDLE_DIR"/. "$STAGE_DIR/opt/lilon/"
chmod 0755 "$STAGE_DIR/opt/lilon/spanish_lingo_offline"
if [[ -d "$STAGE_DIR/opt/lilon/lib" ]]; then
  find "$STAGE_DIR/opt/lilon/lib" -type f -name '*.so*' -exec chmod 0644 {} +
fi

# Wrapper ensures bundled lib/ (.so for GTK/audioplayers/record/sherpa_onnx/sqlite3)
# always resolves reliably regardless of the caller's working directory.
cat > "$STAGE_DIR/usr/local/bin/lilon" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
export LD_LIBRARY_PATH="/opt/lilon/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
cd /opt/lilon
exec /opt/lilon/spanish_lingo_offline "$@"
EOF
chmod 0755 "$STAGE_DIR/usr/local/bin/lilon"

# Install 512px LILON icon
cp "$REPO_ROOT/assets/branding/lilon_icon_512.png" \
   "$STAGE_DIR/usr/share/icons/hicolor/512x512/apps/lilon.png"
chmod 0644 "$STAGE_DIR/usr/share/icons/hicolor/512x512/apps/lilon.png"

# Install desktop menu launcher
cat > "$STAGE_DIR/usr/share/applications/lilon.desktop" <<EOF
[Desktop Entry]
Name=LILON
GenericName=Language Learning Platform
Comment=Learn Indigenous Languages of Nepal — Speak Your Roots.
Exec=/usr/local/bin/lilon
Icon=lilon
Terminal=false
Type=Application
Categories=Education;Languages;
StartupWMClass=spanish_lingo_offline
EOF
chmod 0644 "$STAGE_DIR/usr/share/applications/lilon.desktop"

# Debian control metadata with complete GTK3, SQLite3 & GStreamer audio runtime deps
INSTALLED_KB=$(du -sk "$STAGE_DIR/opt/lilon" | awk '{print $1}')
cat > "$STAGE_DIR/DEBIAN/control" <<EOF
Package: lilon
Version: ${VERSION}
Section: education
Priority: optional
Architecture: amd64
Installed-Size: ${INSTALLED_KB}
Depends: libgtk-3-0, libsqlite3-0, libgstreamer1.0-0, libgstreamer-plugins-base1.0-0, gstreamer1.0-plugins-base, gstreamer1.0-plugins-good, gstreamer1.0-alsa | gstreamer1.0-pulseaudio, libepoxy0, libblkid1, liblzma5, libstdc++6, xdg-utils
Recommends: pulseaudio-utils | pipewire-pulse, ffmpeg
Maintainer: Utsav Siwakoti <https://github.com/siwakotiutsav/lilon>
Homepage: https://github.com/siwakotiutsav/lilon
Description: LILON — Learn Indigenous Languages of Nepal ("Speak Your Roots.")
 Offline-first, noncommercial, GitHub-only multilingual language-learning
 application preserving Nepal's indigenous and regional languages.
EOF
chmod 0644 "$STAGE_DIR/DEBIAN/control"

cat > "$STAGE_DIR/DEBIAN/postinst" <<'EOF'
#!/usr/bin/env bash
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -f -t /usr/share/icons/hicolor || true
fi
EOF
chmod 0755 "$STAGE_DIR/DEBIAN/postinst"

cat > "$STAGE_DIR/DEBIAN/postrm" <<'EOF'
#!/usr/bin/env bash
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications || true
fi
EOF
chmod 0755 "$STAGE_DIR/DEBIAN/postrm"

dpkg-deb --build --root-owner-group "$STAGE_DIR" "$OUT_DEB"
echo "Built native Linux installer: $OUT_DEB"
dpkg-deb --info "$OUT_DEB"
