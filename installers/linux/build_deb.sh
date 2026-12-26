#!/usr/bin/env bash
# Builds a native Debian/Ubuntu .deb installer package for LILON (Linux x64)
set -euo pipefail

VERSION="${1:?Usage: build_deb.sh <semver>}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BUNDLE_DIR="$REPO_ROOT/build/linux/x64/release/bundle"
STAGE_DIR="$REPO_ROOT/build/deb_stage/lilon_${VERSION}_amd64"
OUT_DIR="$REPO_ROOT/release_assets"
OUT_DEB="$OUT_DIR/lilon-v${VERSION}-linux-x64.deb"

rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/DEBIAN"
mkdir -p "$STAGE_DIR/opt/lilon"
mkdir -p "$STAGE_DIR/usr/local/bin"
mkdir -p "$STAGE_DIR/usr/share/applications"
mkdir -p "$STAGE_DIR/usr/share/icons/hicolor/512x512/apps"
mkdir -p "$OUT_DIR"

# Copy compiled Flutter Linux bundle into /opt/lilon
cp -r "$BUNDLE_DIR"/* "$STAGE_DIR/opt/lilon/"
chmod 755 "$STAGE_DIR/opt/lilon/spanish_lingo_offline"

# Create system launcher command /usr/local/bin/lilon
cat > "$STAGE_DIR/usr/local/bin/lilon" <<'EOF'
#!/usr/bin/env bash
exec /opt/lilon/spanish_lingo_offline "$@"
EOF
chmod 755 "$STAGE_DIR/usr/local/bin/lilon"

# Install app icon
cp "$REPO_ROOT/assets/branding/lilon_icon_512.png" \
   "$STAGE_DIR/usr/share/icons/hicolor/512x512/apps/lilon.png"

# Install desktop menu entry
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

# Debian control metadata
INSTALLED_KB=$(du -sk "$STAGE_DIR/opt/lilon" | awk '{print $1}')
cat > "$STAGE_DIR/DEBIAN/control" <<EOF
Package: lilon
Version: ${VERSION}
Section: education
Priority: optional
Architecture: amd64
Installed-Size: ${INSTALLED_KB}
Depends: libgtk-3-0, libsqlite3-0, libgstreamer1.0-0, libgstreamer-plugins-base1.0-0
Maintainer: Utsav Siwakoti <https://github.com/siwakotiutsav/lilon>
Homepage: https://github.com/siwakotiutsav/lilon
Description: LILON — Learn Indigenous Languages of Nepal ("Speak Your Roots.")
 Offline-first, noncommercial, GitHub-only multilingual language-learning
 application preserving Nepal's indigenous and regional languages.
EOF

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
chmod 755 "$STAGE_DIR/DEBIAN/postinst"

cat > "$STAGE_DIR/DEBIAN/postrm" <<'EOF'
#!/usr/bin/env bash
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications || true
fi
EOF
chmod 755 "$STAGE_DIR/DEBIAN/postrm"

dpkg-deb --build --root-owner-group "$STAGE_DIR" "$OUT_DEB"
echo "Built native Linux installer: $OUT_DEB"
