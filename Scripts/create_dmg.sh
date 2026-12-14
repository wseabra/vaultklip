#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/VaultKlip.app"
VERSION="1.0.0"
DMG_PATH="$DIST_DIR/VaultKlip-${VERSION}.dmg"
STAGE_DIR="/tmp/vaultklip-dmg-stage-$$"

if [ ! -d "$APP_BUNDLE" ]; then
    bash "$ROOT_DIR/Scripts/bundle_app.sh"
fi

rm -rf "$STAGE_DIR" "$DMG_PATH"
mkdir -p "$STAGE_DIR"

cp -R "$APP_BUNDLE" "$STAGE_DIR/"
ln -s /Applications "$STAGE_DIR/Applications"

echo "Creating $DMG_PATH..."
hdiutil create -volname "VaultKlip" -srcfolder "$STAGE_DIR" -ov -format UDZO "$DMG_PATH"

rm -rf "$STAGE_DIR"

ls -lh "$DMG_PATH"
shasum -a 256 "$DMG_PATH"
