#!/bin/bash
# Build a local installer in dist. Use UNIVERSAL=0 for this Mac's
# architecture only, or DIST=/path/to/output to choose the output directory.
# For distribution with Apple notarization, use ./Scripts/release.sh.
set -euo pipefail
cd "$(dirname "$0")/.."

NOTARIZE=0 ./Scripts/package_app.sh

APP=QuotaBar.app
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
DIST="${DIST:-dist}"
DMG_NAME="QuotaBar-${VERSION}.dmg"
mkdir -p "$DIST"
WORK="$(mktemp -d "$DIST/.quotabar-dmg.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

STAGE="$WORK/stage"
mkdir "$STAGE"
# Moved, not copied: the bundle goes into the installer and none is left
# behind in the repository.
mv "$APP" "$STAGE/$APP"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname QuotaBar -srcfolder "$STAGE" -format UDZO -quiet "$WORK/$DMG_NAME"
hdiutil verify -quiet "$WORK/$DMG_NAME"
mv -f "$WORK/$DMG_NAME" "$DIST/$DMG_NAME"

echo "Built $DIST/$DMG_NAME"
