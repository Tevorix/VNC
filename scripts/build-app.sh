#!/bin/bash
#
# Tevorix VNC
# Copyright (c) 2026 Tevorix Labs
# SPDX-License-Identifier: GPL-2.0-or-later
#
# See LICENSE for licensing details.
#

set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]]; then
  echo "Build on macOS (requires Xcode Command Line Tools)." >&2; exit 1
fi
if ! command -v brew >/dev/null; then
  echo "Install Homebrew from https://brew.sh, then run: brew install libvncserver pkgconf" >&2; exit 1
fi
if ! brew --prefix libvncserver >/dev/null 2>&1 || ! command -v pkg-config >/dev/null; then
  echo "Run: brew install libvncserver pkgconf" >&2; exit 1
fi
BREW_PREFIX="$(brew --prefix)"
VNC_PREFIX="$(brew --prefix libvncserver)"
export HOMEBREW_PREFIX="$BREW_PREFIX"
if [[ -z "${TEVORIX_SSL:-}" ]]; then
  for formula in $(brew deps libvncserver | grep '^openssl' || true) openssl@3 openssl; do
    prefix="$(brew --prefix "$formula" 2>/dev/null || true)"
    if [[ -f "$prefix/include/openssl/ssl.h" && -f "$prefix/lib/libssl.dylib" ]]; then
      export TEVORIX_SSL="$prefix"
      break
    fi
  done
fi
[[ -f "${TEVORIX_SSL:-}/include/openssl/ssl.h" ]] || { echo "Install OpenSSL with brew install openssl@3"; exit 1; }
export PKG_CONFIG_PATH="$VNC_PREFIX/lib/pkgconfig:$BREW_PREFIX/lib/pkgconfig:${PKG_CONFIG_PATH:-}"
pkg-config --exists libvncclient || { echo "libvncclient.pc not found"; exit 1; }
# Local build matches this Mac and its Homebrew libraries.
TARGET="$(sw_vers -productVersion | cut -d. -f1,2)"
export MACOSX_DEPLOYMENT_TARGET="$TARGET"
TRIPLE="$(uname -m)-apple-macosx$TARGET"
swift build --triple "$TRIPLE" -c release -Xlinker -headerpad_max_install_names
BIN="$(swift build --triple "$TRIPLE" -c release --show-bin-path)"
OUT="$PWD/dist"
APP="$OUT/Tevorix VNC.app"
mkdir -p "$OUT"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN/TevorixRemote" "$APP/Contents/MacOS/TevorixRemote"
chmod +x "$APP/Contents/MacOS/TevorixRemote"
cp -R Sources/TevorixRemote/Resources/Brand "$APP/Contents/Resources/Brand"
# SwiftPM's generated resource bundle is retained for normal resource lookup.
find "$BIN" -maxdepth 1 -type d -name '*.bundle' -exec cp -R {} "$APP/Contents/Resources/" \;
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Tevorix VNC</string>
<key>CFBundleDisplayName</key><string>Tevorix VNC</string>
<key>CFBundleExecutable</key><string>TevorixRemote</string>
<key>CFBundleIdentifier</key><string>com.tevorixlabs.remote</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>3</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSLocalNetworkUsageDescription</key><string>Connect to your saved VNC devices on the local network.</string>
</dict></plist>
PLIST
/usr/libexec/PlistBuddy -c "Set :LSMinimumSystemVersion $TARGET" "$APP/Contents/Info.plist"
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" Sources/TevorixRemote/Resources/Brand/RemoteIcon.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z "$double" "$double" Sources/TevorixRemote/Resources/Brand/RemoteIcon.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$(dirname "$ICONSET")"
codesign --remove-signature "$APP/Contents/MacOS/TevorixRemote" >/dev/null 2>&1 || true
python3 scripts/bundle-dylibs.py "$APP" "$BREW_PREFIX"
# Keep dependency license notices with the personal-use build.
mkdir -p "$APP/Contents/Resources/Licenses"
find "$VNC_PREFIX" -maxdepth 2 -type f \( -iname '*copying*' -o -iname '*license*' \) -exec cp {} "$APP/Contents/Resources/Licenses/" \;
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"
echo "Built: $APP"
echo "Drag Tevorix VNC.app into Applications or ~/Applications, then open it normally."
open "$OUT"
