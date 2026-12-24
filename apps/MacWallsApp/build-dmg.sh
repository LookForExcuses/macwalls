#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
VERSION="${1:-0.1.0}"
APP_BUNDLE="$REPO_ROOT/dist/MacWalls.app"
DMG_PATH="$REPO_ROOT/dist/MacWalls-${VERSION}-arm64.dmg"
STAGING_DIR="$(mktemp -d)"

cleanup() {
  rm -rf "$STAGING_DIR"
}
trap cleanup EXIT

"$SCRIPT_DIR/build-app.sh"

cp -R "$APP_BUNDLE" "$STAGING_DIR/MacWalls.app"
ln -s /Applications "$STAGING_DIR/Applications"

rm -f "$DMG_PATH"
hdiutil create \
  -volname "MacWalls" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

ls -lh "$DMG_PATH"
echo "Built $DMG_PATH"
