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

APP="dist/Tevorix VNC.app"
DMG="dist/Tevorix-VNC-macOS.dmg"

if [ ! -d "$APP" ]; then
    echo "Application not found. Run build-app.sh first."
    exit 1
fi

STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT

echo "Preparing DMG..."

ditto "$APP" "$STAGING/Tevorix VNC.app"

ln -s /Applications "$STAGING/Applications"

hdiutil create \
    -volname "Tevorix VNC" \
    -srcfolder "$STAGING" \
    -ov \
    -format UDZO \
    "$DMG"

hdiutil verify "$DMG"

echo "DMG generated successfully:"
echo "$PWD/$DMG"

shasum -a 256 "$DMG"

open dist
